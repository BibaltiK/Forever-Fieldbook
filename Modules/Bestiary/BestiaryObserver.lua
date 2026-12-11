local _,ns=...

-- Records observed casts for the Bestiary. The bootstrap attaches getters so
-- every call reads the current journal, saved store and wipe hold rather than a
-- copy captured at load time. Diagnostics and probes are shared tables.
local O={}
ns.BestiaryObserver=O
O.diagnostics={events=0,learned=0,tooltips=0,last="No cast checked yet."}
O.probes={}
local diagnostics,probes=O.diagnostics,O.probes
local publicString, positiveID, valueState = ns.Secrets.String, ns.Secrets.PositiveID, ns.Secrets.ValueState
local skipped=0
local env

function O.Attach(getters)
    env=getters
end

function O.Skipped() return skipped end

function O.NoteProbe(source, status, problem)
    local probe = probes[source] or { samples = 0 }
    probes[source] = probe
    probe.samples = probe.samples + 1
    probe.latest = status
    if problem then probe.problem = status end
end
local noteProbe=O.NoteProbe

local function spellName(spellID)
    if not C_Spell or type(C_Spell.GetSpellName) ~= "function" then
        noteProbe("C_Spell.GetSpellName", "API MISSING", true)
        return
    end
    local ok, name = pcall(C_Spell.GetSpellName, spellID)
    noteProbe("C_Spell.GetSpellName", ok and ns.Secrets.ValueState(name) or "API ERROR", not ok or not ns.Secrets.String(name))
    if ok and ns.Secrets.String(name) then return name end
end

function O.StoreObserved(id, spellID, observedName, creatureName, kind)
    local db, trackingDB, journal = env.db(), env.trackingDB(), env.journal()
    if env.paused() then return false end
    if not db or not positiveID(id) then return end
    local hasID = positiveID(spellID)
    local hasName = publicString(observedName)
    if not hasID then
        skipped = skipped + 1
        if not hasName then
            diagnostics.last = "Cannot record: spell ID " .. valueState(spellID, "id")
                .. ", observed name " .. valueState(observedName) .. "."
            return
        end
    end
    -- Called only with direct cast evidence or attributed encounter records.
    local name = hasName and observedName or spellName(spellID)
    if not name then
        if not hasID then diagnostics.last = "Observed spell name unavailable."; return end
        name = "Spell ID " .. spellID
    end
    if name:match("^%s*(.-)%s*$"):lower() == "attack" then
        diagnostics.last = "Basic Attack ignored."
        return
    end
    local origin = kind == "encounter" and "Encounter summary" or kind == "recap" and "Death recap damage" or "Automatic observation"
    if journal and not journal:Offer(id, name, origin, spellID, creatureName) then
        local entry = journal.entries[id]
        diagnostics.last = entry and entry.confirmed and "Creature locked; observation not recorded."
            or "Creature identity unavailable or observation excluded; nothing recorded."
        return
    end
    local creature = trackingDB.bestiary.creatures[id]
    if not creature then
        creature = { spells = {} }
        trackingDB.bestiary.creatures[id] = creature
    end
    -- A directly observed, public cast name is sufficient evidence. Never guess
    -- a hidden ID by searching spell data. No secret values enter SavedVariables.
    creature.names = creature.names or {}
    if hasID then
        local existing = creature.spells[spellID]
        if type(existing) == "table" then
            if existing.name == "Spell ID " .. spellID then existing.name = name end
        else
            creature.spells[spellID] = { name = name }
        end
        if journal and journal.WatchMissingSpellName then journal:WatchMissingSpellName(id, spellID, hasName and observedName or nil) end
        local knownByName = creature.names[name]
        creature.names[name] = nil
        if existing then diagnostics.last = "Cast already recorded."; return end
        if knownByName then diagnostics.last = "Observed name now has a readable ID."; return end
    else
        for _, record in pairs(creature.spells) do
            if type(record) == "table" and record.name == name then
                diagnostics.last = "Cast already recorded."
                return
            end
        end
        if creature.names[name] then diagnostics.last = "Cast already recorded."; return end
        creature.names[name] = true
    end
    diagnostics.learned = diagnostics.learned + 1
    diagnostics.last = "Cast recorded."
    if journal then
        local message, template = ns.EventText("Observed: %s", name)
        journal:RecordEvent(message,{kind=kind or "cast",creatureID=id},template)
    end
    if db.spellFeedback == true then env.say(string.format(ns.Tr("Observed: %s"), name)) end
    return true
end

function O.Remember(unit, spellID, observedName, castBarID)
    local journal = env.journal()
    if env.afterWipeHold() then return end
    local id, reason, _, _, guid = env.watchedEnemy(unit)
    if not id then diagnostics.last = reason; return end
    -- Instant cast events may arrive before target/mouseover discovery. Resolve
    -- the watched unit's identity before either observation store is written.
    if journal then journal:Observe(unit) end
    if ns.BestiaryCombatLog and journal and journal.entries[id] and not journal.entries[id].confirmed then
        ns.BestiaryCombatLog:Cast(journal:GetCreatureName(id), spellID, observedName, guid,
            ns.BestiaryCombatLog:CastToken(guid, castBarID))
    end
    if journal and journal.DetectAbility then journal:DetectAbility(id,spellID,observedName,castBarID) end
    -- Only fresh, directly attributed casts qualify for automatic confirmation.
    -- Historical encounter imports and readable names without an ID stay pending.
    -- Public spell IDs may be usable in combat. The storage path never looks
    -- up a secret ID; the separate hint above only relays it for display.
    if journal and journal.RecordVerifiedCast and journal:GetAutoRecordAbilities() and positiveID(spellID) then
        local added, reason = journal:RecordVerifiedCast(id, spellID, observedName)
        diagnostics.last = "Automatic cast: " .. reason
        if added then diagnostics.learned = diagnostics.learned + 1 end
        return added
    end
    return O.StoreObserved(id, spellID, observedName)
end

function O.ObserveCurrent(unit, explicit)
    local journal, db = env.journal(), env.db()
    if env.paused() then return end
    if env.afterWipeHold() then return end
    if not db then return end
    if journal then journal:RecordKill(unit) end
    if not env.watchedEnemy(unit, explicit) then return end
    if journal then journal:Observe(unit, explicit) end
    local castPresent=false
    local function inspect(label, fn, channel)
        local source = unit .. " " .. label
        if type(fn) ~= "function" then
            noteProbe(source, "API MISSING", true)
            diagnostics.last = source .. ": API MISSING."
            return
        end
        local ok, name, _, _, _, _, _, _, eighth, ninth, tenth, eleventh = pcall(fn, unit)
        if not ok then
            noteProbe(source, "API ERROR (pcall failed)", true)
            diagnostics.last = source .. ": API ERROR; this does not establish a secret value."
            return
        end
        local spellID
        if channel then spellID = eighth else spellID = ninth end
        local nameState, idState = valueState(name), valueState(spellID, "id")
        if nameState == "MISSING" and idState == "MISSING" then
            noteProbe(source, "IDLE (no active cast returned)", false)
            return
        end
        castPresent=true
        local status = "name " .. nameState .. "; ID " .. idState
        noteProbe(source, status, nameState ~= "READABLE" or idState ~= "READABLE")
        local castBarID=tenth
        if channel then castBarID=eleventh end
        O.Remember(unit, spellID, name, castBarID)
        if not publicString(name) and not positiveID(spellID) then
            diagnostics.last = source .. ": " .. status .. "; neither field identifies the spell."
        end
    end
    inspect("UnitCastingInfo", UnitCastingInfo, false)
    inspect("UnitChannelInfo", UnitChannelInfo, true)
    if not castPresent and journal and journal.FinishDetectedCast then
        local id, _, _, _, guid=env.watchedEnemy(unit)
        if id then journal:FinishDetectedCast(id) end
        if id and ns.BestiaryCombatLog then ns.BestiaryCombatLog:Idle(guid) end
    end
end
