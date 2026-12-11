local _, ns = ...
local Tr = ns.Tr
local function paused()
    return ns.InitializationBlocked or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("bestiary")
end

-- Shared ability storage, plus the outside-combat buff scanner.
-- Cast callers provide direct evidence from a watched NPC, including in combat.
-- The ID window can display secrets; its text is never recording evidence.
function ns.InstallBestiaryBuffs(journal, identify, trackingDB)
    local elapsed = 0
    local status = {target="not scanned", mouseover="not scanned"}
    local function public(value) return not (issecretvalue and issecretvalue(value)) end
    local function read(fn, ...)
        if type(fn) ~= "function" then return end
        local ok, value = pcall(fn, ...)
        if ok and public(value) then return value end
    end
    local function number(value)
        return public(value) and type(value) == "number" and value > 0
            and value <= 2147483647 and value == math.floor(value)
    end
    local function slotNumber(value)
        return public(value) and type(value) == "number" and value >= 0
            and value < math.huge and value == math.floor(value)
    end
    local function spellName(value)
        if not public(value) or type(value) ~= "string" then return end
        value = value:gsub("[|%c]", ""):match("^%s*(.-)%s*$")
        if value ~= "" and #value <= 100 and value:lower() ~= "attack" then return value end
    end
    local function basicAttack(value)
        return public(value) and type(value) == "string" and value:match("^%s*(.-)%s*$"):lower() == "attack"
    end
    local function auraFields(aura)
        if not public(aura) or type(aura) ~= "table" then return nil, nil, nil, "aura unavailable" end
        if type(canaccesstable) == "function" then
            if read(canaccesstable, aura) ~= true then return nil, nil, nil, "aura access denied" end
        elseif issecrettable and issecrettable(aura) then return nil, nil, nil, "aura access unavailable" end
        local spellID = read(function() return aura.spellId end)
        if not number(spellID) then return nil, nil, nil, "spell ID unreadable or invalid" end
        -- The observed public ID is sufficient to resolve the spell. Optional
        -- aura name/caster fields must not discard that independent evidence.
        local name = spellName(C_Spell and read(C_Spell.GetSpellName, spellID))
            or spellName(read(function() return aura.name end))
        if not name then return nil, nil, nil, "name unavailable for spell ID " .. spellID end
        local source = read(function() return aura.sourceUnit end)
        if source == "" then source = nil end
        return spellID, name, source
    end
    local function record(id, name, spellID, kind, manual)
        local entry = journal.entries[id]
        if not entry then return false, "entry unavailable" end
        local creatureName = journal:GetCreatureName(id)
        if not creatureName then return false, "creature name unavailable" end
        local playerEffect = kind == "player Loss of Control"
        if manual and entry.confirmed then return false, Tr("Unlock this creature before changing its abilities.") end
        -- A fresh observation can establish the trait even when the ability was already saved.
        if spellID == 8599 and (kind == "cast" or kind == "buff") then
            journal:RecordAutomaticBehaviour(id, "Enrages", "observedSpell", kind, spellID)
        end
        local ability = entry.abilities[name]
        -- Spell IDs deduplicate an existing record even if its name was edited.
        for knownName, known in pairs(entry.abilities) do
            if known.spellID == spellID then
                if known.state == "confirmed" and not playerEffect then return false, "already confirmed: spell ID " .. spellID, manual end
                name, ability = knownName, known
                if known.state == "confirmed" then break end
            end
        end
        if ability and ability.spellID and ability.spellID ~= spellID then
            name = ns.ObservedAbilityKey(entry.abilities, name, spellID)
            ability = entry.abilities[name]
        end
        if playerEffect and ability and ability.state == "confirmed" and ability.playerLossOfControl then
            return false, "already confirmed: spell ID " .. spellID, true
        end
        if not ability then
            ability = {}
            entry.abilities[name] = ability
        end
        -- Keep a manually confirmed record's provenance, notes and tooltip choice.
        if ability.state ~= "confirmed" then
            ability.state = "confirmed"
            if manual then ability.origin = "Your note"
            elseif not playerEffect or not ability.origin then ability.origin = "Automatic " .. kind .. " observation" end
        end
        if playerEffect then ability.playerLossOfControl = true end
        ability.spellID = spellID
        -- Fresh verified evidence or explicit assignment restores removed/rejected
        -- abilities, including legacy name dismissals.
        if entry.ignoredAbilities then entry.ignoredAbilities[name] = nil end
        if journal.ResolveRumours then journal:ResolveRumours(id, {kind="ability", value=name, spellID=spellID}) end
        journal:Touch()
        journal:TrackStableContent(id)
        local message, template
        if manual then message, template = ns.EventText("Ability assigned: %s (Spell ID: %s) — %s", name, spellID, creatureName)
        else message, template = ns.EventText("Automatically recorded: %s (Spell ID: %s) — %s", name, spellID, creatureName) end
        local details = {kind=kind, creatureID=id, spellID=spellID}
        if manual then journal:RecordEvent(message, details, template)
        else journal:RecordAutomaticEvent(message, details, template) end
        return true, "recorded spell ID " .. spellID, true
    end
    function journal:SetAutomaticAbilityRecordedCallback(callback)
        self:SetAutomaticRecordCallback(callback)
    end
    local waitingNames = {}
    local function watchName(id, spellID, key)
        local pending = waitingNames[spellID]
        local request = not pending
        if not pending then pending = {}; waitingNames[spellID] = pending end
        if pending[id] then return end
        pending[id] = key
        if request then read(C_Spell and C_Spell.RequestLoadSpellData, spellID) end
    end
    function journal:SpellNameLoaded(spellID, observedName)
        if not number(spellID) or not waitingNames[spellID] or paused() then return end
        local cached = C_Spell and read(C_Spell.GetSpellName, spellID)
        local name, basic = spellName(observedName) or spellName(cached), basicAttack(observedName) or basicAttack(cached)
        if not name and not basic then return end
        for id, key in pairs(waitingNames[spellID]) do
            local entry = self.entries[id]
            local abilities = entry and entry.abilities
            local ability = abilities and abilities[key]
            if ability and ability.spellID == spellID and ability.origin ~= "Your note" then
                local creature = trackingDB and trackingDB.bestiary.creatures[id]
                local saved = creature and creature.spells and creature.spells[spellID]
                if type(saved) == "table" and saved.name == key then
                    if basic then creature.spells[spellID] = nil else saved.name = name end
                end
                local resolved = name and ns.ObservedAbilityKey(abilities, name, spellID, true)
                if basic and not ability.note and not next(ability.effects or {}) then
                    abilities[key] = nil
                    self:Touch()
                    self:TrackStableContent(id)
                elseif resolved and not abilities[resolved] and (observedName or not (entry.ignoredAbilities and entry.ignoredAbilities[resolved])) then
                    abilities[resolved], abilities[key] = ability, nil
                    if entry.ignoredAbilities then entry.ignoredAbilities[resolved] = nil end
                    self:Touch()
                    self:TrackStableContent(id)
                end
            end
        end
        waitingNames[spellID] = nil
    end
    function journal:WatchMissingSpellName(id, spellID, observedName)
        local entry = self.entries[id]
        local key = "Spell ID " .. spellID
        local ability = entry and entry.abilities[key]
        if ability and ability.spellID == spellID and ability.origin ~= "Your note" then
            watchName(id, spellID, key)
            self:SpellNameLoaded(spellID, observedName)
        end
    end
    for id, entry in pairs(journal.entries) do
        for key, ability in pairs(entry.abilities or {}) do
            if number(ability.spellID) and key == "Spell ID "..ability.spellID and ability.origin ~= "Your note" then
                watchName(id, ability.spellID, key)
            end
        end
    end
    for spellID in pairs(waitingNames) do journal:SpellNameLoaded(spellID) end
    function journal:RecordVerifiedCast(id, spellID, observedName)
        if paused() then return false end
        if not self:GetAutoRecordAbilities() then return false, "automatic recording disabled" end
        if not number(id) or not number(spellID) then return false, "cast identity unreadable or invalid" end
        local cached = C_Spell and read(C_Spell.GetSpellName, spellID)
        if basicAttack(cached) or basicAttack(observedName) then return false, "basic attack ignored" end
        local name = spellName(cached) or spellName(observedName)
        if name then
            self:SpellNameLoaded(spellID, name)
            return record(id, name, spellID, "cast")
        end
        local added, reason = record(id, "Spell ID "..spellID, spellID, "cast")
        self:WatchMissingSpellName(id, spellID)
        return added, reason
    end
    function journal:RecordPlayerLossOfControl(id, spellID)
        if paused() then return false end
        if not self:GetAutoRecordAbilities() then return false, "automatic recording disabled" end
        if not number(id) or not number(spellID) then return false, "effect identity unreadable or invalid" end
        local name = spellName(C_Spell and read(C_Spell.GetSpellName, spellID))
        local added, reason, saved = record(id, name or ("Spell ID " .. spellID), spellID, "player Loss of Control")
        if not name then self:WatchMissingSpellName(id, spellID) end
        return added, reason, saved
    end
    -- An explicit portrait click supplies the creature association. The spell ID
    -- was already observed publicly; resolving a link in combat is unnecessary.
    local assignmentKinds = {cast=true, buff=true, debuff=true, ["Loss of Control"]=true}
    function journal:AssignObservedAbility(id, spellID, kind)
        if paused() then return false, Tr("The Bestiary is not available yet.") end
        if not number(id) or not number(spellID) then return false, "effect identity unreadable or invalid" end
        if not public(kind) or not assignmentKinds[kind] then return false, "observation kind unavailable" end
        local name = spellName(C_Spell and read(C_Spell.GetSpellName, spellID)) or ("Spell ID " .. spellID)
        return record(id, name, spellID, "manual " .. kind, true)
    end
    function journal:CaptureSpellAssignment(unit, spellID, kind, say, canAssign)
        if paused() or not public(unit) or type(unit) ~= "string" then return end
        if not public(kind) or not assignmentKinds[kind] then return end
        local guid = read(UnitGUID, unit)
        if type(guid) ~= "string" or guid == "" then return end
        local id = identify(unit, false, guid)
        if not number(id) then return end
        local name = read(UnitName, unit)
        local level = read(type(UnitEffectiveLevel) == "function" and UnitEffectiveLevel or UnitLevel, unit)
        if type(name) ~= "string" or #name > 100 or name:find("[|%c]") then return end
        name = name:match("^%s*(.-)%s*$")
        if name == "" or name == UNKNOWN or name == UNKNOWNOBJECT or read(UnitGUID, unit) ~= guid then return end
        local entries, entry = self.entries, self.entries[id]
        local candidate = {id=id, guid=guid, unit=unit, name=name, level=number(level) and level or nil}
        -- A target/buff recipient is a manual choice, never automatic source
        -- evidence. Retain only the public ID; native display can still relay secrets.
        local observedID = number(spellID) and spellID or nil
        local function available()
            if paused() or canAssign and not canAssign()
                or self.entries ~= entries or entry and self.entries[id] ~= entry then
                say(Tr("This observation is no longer available after the Bestiary changed."))
                return false
            end
            return true
        end
        candidate.open = function(openEntry)
            if not available() then return false end
            if not self.entries[id] then self:Ensure(id, false, name) end
            entry = self.entries[id]
            if not entry then return false end
            return openEntry(id)
        end
        candidate.assign = function()
            if not available() then return false end
            if not observedID then
                say(Tr("This spell ID is restricted. Enter the displayed ID manually in the Bestiary."))
                return false
            end
            local current = self.entries[id]
            if current and current.confirmed then
                say(string.format(Tr("Unlock %s in the Bestiary before assigning this ability."), name))
                return false
            end
            if not current then self:Ensure(id, false, name) end
            entry = self.entries[id]
            local _, result, saved = self:AssignObservedAbility(id, observedID, kind)
            if saved then say(string.format(Tr("Ability assigned: Spell ID %s — %s."), observedID, name))
            else say(string.format(Tr("Ability assignment failed: %s."), result)) end
            return saved == true
        end
        return candidate
    end
    function journal:ReportBuffs(say)
        say("Automatic ability recording: " .. (self:GetAutoRecordAbilities() and "ON" or "OFF"))
        for _, unit in ipairs({"target", "mouseover"}) do say("Automatic buffs " .. unit .. ": " .. status[unit]) end
    end
    function journal:ObserveBuffs(unit)
        if paused() then return false end
        if not public(unit) or (unit ~= "target" and unit ~= "mouseover") then return false end
        local function skip(reason) status[unit] = reason; return false end
        if not self:GetAutoRecordAbilities() then return skip("option disabled") end
        if read(InCombatLockdown) ~= false or read(UnitAffectingCombat, "player") ~= false
            or read(UnitAffectingCombat, unit) ~= false or read(UnitIsDead, unit) ~= false then return skip("combat, dead unit or state unavailable") end
        local id = identify(unit)
        if not number(id) or not C_UnitAuras then return skip("NPC or aura API unavailable") end
        if self:Observe(unit) ~= id then return skip("identity unavailable") end
        local changed = false
        status[unit] = "no readable buffs found"
        local function accept(aura)
            local spellID, name, source, reason = auraFields(aura)
            if not spellID then status[unit] = reason; return end
            -- Some long-lived NPC buffs have no source token. Retain the fact
            -- that the buff was present, without claiming to have seen a cast.
            if source ~= nil and (type(source) ~= "string" or source == ""
                or (source ~= unit and read(UnitIsUnit, source, unit) ~= true)) then status[unit] = "different caster: spell ID " .. spellID; return end
            local added, result = record(id, name, spellID, "buff")
            status[unit] = result
            if added then changed = true end
        end
        local function scanSlots()
            if type(C_UnitAuras.GetAuraSlots) ~= "function" or type(C_UnitAuras.GetAuraDataBySlot) ~= "function" then return false end
            local function pack(...) return {n=select("#", ...), ...} end
            local token
            for page = 1, 16 do
                local result = pack(pcall(C_UnitAuras.GetAuraSlots, unit, "HELPFUL", 32, token))
                if not result[1] then return false end
                for index = 3, result.n do
                    local slot = result[index]
                    if slotNumber(slot) then accept(read(C_UnitAuras.GetAuraDataBySlot, unit, slot)) end
                end
                token = result[2]
                if not public(token) then return false end
                if token == nil then return true end
                if not slotNumber(token) then return false end
            end
            return false
        end
        if not scanSlots() and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
            for index = 1, 255 do
                local aura = read(C_UnitAuras.GetAuraDataByIndex, unit, index, "HELPFUL")
                if aura == nil then break end
                accept(aura)
            end
        end
        return changed
    end
    function journal:PollBuffs(delta)
        if paused() then return end
        elapsed = elapsed + delta
        if elapsed < 1 then return end
        elapsed = 0
        self:ObserveBuffs("target")
        self:ObserveBuffs("mouseover")
    end
end
