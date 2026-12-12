-- Forever Fieldbook Bestiary section for Forever 1.60.1.
-- Original monster-tooltip concept by Urbit @ Benediction.
-- No bundled spell list or creature database. Sharing requires explicit acceptance.
local addonName, ns = ...
local function bestiaryPaused()
    return ns.InitializationBlocked or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("bestiary")
end
ns = ns or {}
local Tr = ns.Tr
local ST = ns.BestiaryState
local applySpellIDTooltipPreference = ns.BestiaryStartup.ApplySpellIDTooltipPreference
local diagnostics, probes = ns.BestiaryObserver.diagnostics, ns.BestiaryObserver.probes
local frame = CreateFrame("Frame")

local public, publicString, positiveID = ns.Secrets.Public, ns.Secrets.String, ns.Secrets.PositiveID
local readTrue, valueState = ns.Secrets.ReadTrue, ns.Secrets.ValueState

local noteProbe = ns.BestiaryObserver.NoteProbe

local T = ns.BestiaryTargets
local booleanCheck, npcID, factionQuestObjective = T.BooleanCheck, T.NpcID, T.FactionQuestObjective

local function watchedEnemy(unit, explicit, sourceGUID, trace)
    if not publicString(unit) then return nil, "Unit token unavailable/restricted." end
    -- Effect sources and manual portrait snapshots supply an exact, public GUID.
    -- Keep ordinary target/mouseover discovery limits unchanged.
    local effectSource = publicString(sourceGUID)
    -- Deliberately exclude focus, bosses, group targets and background nameplates.
    if not effectSource and unit ~= "target" and unit ~= "mouseover" then return nil, "Not target/mouseover." end
    if not effectSource and unit == "mouseover" and not explicit then
        -- Taxi flights do not necessarily report IsFlying. Explicit targets
        -- remain observable from either kind of flight.
        for _, flight in ipairs({{UnitOnTaxi, "player"}, {IsFlying}}) do
            if type(flight[1]) == "function" then
                local ok, value = pcall(flight[1], flight[2])
                if not ok or not public(value) or value ~= false then
                    return nil, "Mouseover discovery excluded while flying or flight state unavailable."
                end
            end
        end
    end
    local ok, reason = booleanCheck("UnitExists", UnitExists, true, unit)
    if not ok then return nil, reason end
    -- An explicitly selected creature can be outside the render/visibility
    -- range while flying. Its readable identity and attackability still count.
    if not explicit then
        ok, reason = booleanCheck("UnitIsVisible", UnitIsVisible, true, unit)
        if not ok then return nil, reason end
    end
    ok, reason = booleanCheck("UnitCanAttack", UnitCanAttack, true, "player", unit)
    if not ok then return nil, reason end
    local id, identityReason, identityGUID = npcID(unit)
    if effectSource and identityGUID ~= sourceGUID then return nil, "Aura source identity changed/unavailable." end
    local affiliation = id and ST.journal and ST.journal:GetFieldEnemyFaction(id)
    if id and type(UnitFactionGroup) == "function" then
        local success, faction = pcall(UnitFactionGroup, unit)
        if success and public(faction) and (faction == "Alliance" or faction == "Horde") then
            affiliation = faction
        end
    end
    local questObjective
    if affiliation then
        local service
        questObjective, service = factionQuestObjective(unit, identityGUID, ST.journal and ST.journal:GetFactionQuestObjective(id), trace)
        local same, guid = pcall(UnitGUID, unit)
        if not same or not publicString(guid) or guid ~= identityGUID then return nil, "Faction NPC identity changed/unavailable." end
        if ST.journal then ST.journal:MarkFactionAffiliation(id, affiliation, questObjective, service) end
        if service then return nil, "Faction civilian/service NPC excluded." end
        if not questObjective and not (ST.journal and ST.journal:IsFactionEnemyException(id)) then
            return nil, "Alliance/Horde-affiliated NPC excluded; no verified kill objective."
        end
    end
    if effectSource then
        local success, guid = pcall(UnitGUID, unit)
        if identityGUID ~= sourceGUID or not success or not publicString(guid) or guid ~= sourceGUID then
            return nil, "Aura source identity changed/unavailable."
        end
    end
    return id, identityReason, affiliation, questObjective, identityGUID
end

local function say(message)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffFFB:|r " .. message)
    end
end

local function announceBestiary(entry, title, amount, observation, categoryOnly, chatEnabled, skipLog)
    local name = ST.journal:GetCreatureName(entry.id)
    if not name then return end
    local basic = ST.journal.GetBasicInfo and ST.journal:GetBasicInfo(entry.id) or entry
    observation = observation or {}
    local category = observation.category or basic.category
    local cleaned = publicString(category) and category:gsub("[|%c]", "") or nil
    local details = { cleaned and ns.Tr(cleaned) or ns.Tr("Unclassified") }
    if not categoryOnly then
        if positiveID(observation.level) then details[#details + 1] = string.format(ns.Tr("Lvl %s"), observation.level) end
        if publicString(observation.location) then details[#details + 1] = observation.location end
    end
    local text, recorded
    if amount then
        text, recorded = ns.EventText("|cffffd100[+%s knowledge: %s]|r |cff80d0ffBestiary:|r |cffffffff%s|r |cff999999(%s)|r",
            amount, {tr=title,text=title}, name, table.concat(details, " • "))
    else
        text, recorded = ns.EventText("|cffffd100[%s]|r |cff80d0ffBestiary:|r |cffffffff%s|r |cff999999(%s)|r",
            {tr=title,text=title}, name, table.concat(details, " • "))
    end
    if not skipLog then ST.journal:RecordEvent(text,{creatureID=entry.id,title=title,points=amount,level=observation.level,location=observation.location},recorded) end
    if chatEnabled then say(text) end
end

--[[ Disabled: Forever marks combat aura payloads as secret. Addons cannot read
-- their spell names or IDs, so this recorder cannot provide reliable output.
local function announceAddedDebuffs(unit, updateInfo)
    -- Forever blocks the addon combat log. UNIT_AURA is the supported player
    -- aura notification; it exposes no reliable caster identity, so none is
    -- inferred or guessed here.
    if unit ~= "player" or not db or db.debuffAnnouncements ~= true or type(updateInfo) ~= "table" then return end
    local added = updateInfo.addedAuras
    -- A secret table advertises itself as a table, but Lua cannot index or
    -- iterate it. Check the capability before touching it.
    if type(added) ~= "table" then return end
    if type(canaccesstable) == "function" then
        local ok, readable = pcall(canaccesstable, added)
        if not ok or readable ~= true then return end
    elseif type(issecrettable) == "function" then
        local ok, secret = pcall(issecrettable, added)
        if not ok or secret == true then return end
    end
    for _, aura in ipairs(added) do
        local readable = type(aura) == "table"
        if readable and type(canaccesstable) == "function" then
            local ok, allowed = pcall(canaccesstable, aura)
            readable = ok and allowed == true
        elseif readable and type(issecrettable) == "function" then
            local ok, secret = pcall(issecrettable, aura)
            readable = ok and secret ~= true
        end
        if readable and aura.isHarmful == true
            and publicString(aura.name) and positiveID(aura.spellId) and #pendingDebuffMessages < 20 then
            pendingDebuffMessages[#pendingDebuffMessages + 1] = "Debuff observed: " .. aura.name
                .. " (Spell ID: " .. aura.spellId .. ")."
        end
    end
end
]]

local observer = ns.BestiaryObserver
observer.Attach({
    db=function() return ST.db end,
    trackingDB=function() return ST.trackingDB end,
    journal=function() return ST.journal end,
    afterWipeHold=function() return ST.afterWipeHold end,
    paused=bestiaryPaused,
    watchedEnemy=watchedEnemy,
    say=say,
})
local storeObserved, remember, observeCurrent = observer.StoreObserved, observer.Remember, observer.ObserveCurrent

-- Tooltip hooks and their status live in Modules/Bestiary/BestiaryTooltips.lua.
local tooltips = ns.BestiaryTooltips
tooltips.Attach({
    db=function() return ST.db end,
    trackingDB=function() return ST.trackingDB end,
    journal=function() return ST.journal end,
    paused=bestiaryPaused,
})
local refreshAbilityTooltip, addTooltip, addSpellIDTooltip = tooltips.RefreshAbility, tooltips.AddTooltip, tooltips.AddSpellIDTooltip

local startup = ns.BestiaryStartup
startup.Configure({say=say, announceBestiary=announceBestiary, watchedEnemy=watchedEnemy,
    bestiaryPaused=bestiaryPaused, storeObserved=storeObserved, addTooltip=addTooltip,
    addSpellIDTooltip=addSpellIDTooltip})
local function initialize() startup.Initialize() end

function ForeverFieldbookToggleBestiary()
    if ST.fieldbook or ST.book then (ST.fieldbook or ST.book):Toggle() end
end

function ForeverFieldbookOpenMouseover()
    if ST.gatheringBook and ST.gatheringBook.OpenAtMouseover and ST.gatheringBook:OpenAtMouseover() then return true end
    if ST.ledgerBook and ST.ledgerBook.OpenAtUnit and ST.ledgerBook:OpenAtUnit("mouseover") then return true end
    if ST.book and ST.book:OpenAtUnit("mouseover") then return true end
    if ST.fieldbook and ST.fieldbook.ShowSection then ST.fieldbook:ShowSection(ST.fieldbook.active or "bestiary") end
    return false
end

-- Keep existing macros and the saved binding action compatible.
function ForeverFieldbookOpenMouseoverBestiary()
    return ForeverFieldbookOpenMouseover()
end

function ForeverFieldbookNextEntry()
    if ST.book then return ST.book:CycleEntry(1) end
end

function ForeverFieldbookPreviousEntry()
    if ST.book then return ST.book:CycleEntry(-1) end
end

function ForeverFieldbookNextPage()
    if ST.fieldbook then return ST.fieldbook:CycleSection(1) end
end

function ForeverFieldbookPreviousPage()
    if ST.fieldbook then return ST.fieldbook:CycleSection(-1) end
end

local E = ns.BestiaryEvents
E.Attach({
    db=function() return ST.db end,
    journal=function() return ST.journal end,
    book=function() return ST.book end,
    lossOfControl=function() return ST.lossOfControl end,
    encounters=function() return ST.encounters end,
    watchedEnemy=watchedEnemy,
    say=say,
    paused=bestiaryPaused,
    afterWipeHold=function() return ST.afterWipeHold end,
    setAfterWipeHold=function(value) ST.afterWipeHold = value end,
})

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local unit = ...
        if unit == addonName then initialize() end
        return
    end
    E.Dispatch(event, ...)
end)

-- Catch readable, ongoing casts even if their start event was not delivered for
-- target/mouseover. Never scan spell lists or inspect completed/hidden casts.
frame:SetScript("OnUpdate", function(_, elapsed)
    E.Update(elapsed)
end)

for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT",
    "UNIT_HEALTH", "UNIT_AURA", "CHAT_MSG_MONSTER_EMOTE",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_EMPOWER_START",
    "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD",
    "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS",
    "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_RESET" }) do
    frame:RegisterEvent(event)
end
-- Standalone GUID events in Forever 69977 (not combat-log subevents). Missing
-- registration can fail; a watched alive-to-dead transition can still count
-- with readable tag eligibility. PARTY_KILL is optional (pets may not emit it).
for _, event in ipairs({ "PARTY_KILL", "UNIT_DIED", "MODIFIER_STATE_CHANGED", "SPELL_TEXT_UPDATE", "LOSS_OF_CONTROL_ADDED", "LOSS_OF_CONTROL_UPDATE", "ADDON_RESTRICTION_STATE_CHANGED",
    "COMBAT_LOG_MESSAGE", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_STOP", "SPELL_DATA_LOAD_RESULT", "PLAYER_DEAD" }) do
    pcall(frame.RegisterEvent, frame, event)
end

SLASH_FOREVERFIELDBOOK1 = "/fieldbook"
SLASH_FOREVERFIELDBOOK2 = "/bestiary"
SlashCmdList.FOREVERFIELDBOOK = function(message)
    local command = message:lower():match("^%s*(.-)%s*$"):gsub("%s+", " ")
    if command=="backups" and ns.OpenFieldbookBackups then ns.OpenFieldbookBackups();return end
    if (command=="lorever" or command=="lorever confirm") and ns.LoreverImport then
        for _,line in ipairs(ns.LoreverImport.Run(command=="lorever confirm")) do say(line) end
        return
    end
    local recipeID = command:match("^items recipe ?(%S*)$")
    if recipeID and ns.ItemsRecipeDebug then
        for _,line in ipairs(ns.ItemsRecipeDebug(tonumber(recipeID))) do say(line) end
        return
    end
    if (command=="items" or command=="items import") and ns.ItemsRunImports then
        local lines,hint=ns.ItemsRunImports()
        for _,line in ipairs(lines) do say(line) end
        if hint then say(hint) end
        return
    end
    if (command=="diary" or command=="diary confirm") and ns.DiaryImport then
        for _,line in ipairs(ns.DiaryImport.RunAll(command=="diary confirm")) do say(line) end
        return
    end
    if not ST.db then return end
    if command == "wipe" or command == "reset" or command == "reset confirm" then
        ST.wipeDeadline = GetTime() + 60
        local scope = ST.trackingDB ~= ST.db and Tr("the account-wide") or Tr("this character's")
        say(string.format(Tr("WARNING: wipe permanently deletes ALL of %s Bestiary entries, abilities, notes, damage records and sharing knowledge/history, plus this character's settings."), scope))
        say(Tr("Command 1/2 accepted. Type /fieldbook wipe confirm within 60 seconds to permanently delete it."))
    elseif command == "wipe confirm" then
        if ST.wipeDeadline == 0 or GetTime() > ST.wipeDeadline then
            ST.wipeDeadline = 0; say(Tr("No active wipe request. Start with /fieldbook wipe.")); return
        end
        ST.wipeDeadline = 0
        if ST.journal then ST.journal:ResetDatabase()
        else
            for key in pairs(ST.db) do ST.db[key] = nil end
            ST.db.version, ST.trackingDB.bestiary, ST.db.announce, ST.db.creatureAnnouncements = 1, { creatures = {}, entries = {} }, false, true
            applySpellIDTooltipPreference(ST.db)
        end
        if ns.CastIDs then ns.CastIDs:Initialize(ST.db) end
        if ns.SpellIDWindow then ns.SpellIDWindow:Initialize(ST.db) end
        -- Prevent retained meter history from silently restoring wiped knowledge
        -- after reload. New sessions after each load can still be learned.
        ST.db.ignoreEncounterHistory = true
        if ST.encounters then ST.encounters:ForgetHistory() end
        if ST.book then ST.book:Refresh() end
        ST.afterWipeHold = true
        say(ST.trackingDB ~= ST.db and Tr("The account-wide Forever Fieldbook Bestiary has been wiped. Retarget an NPC to begin again.") or Tr("This character's Forever Fieldbook Bestiary has been wiped. Retarget an NPC to begin again."))
    elseif command == "wipe cancel" then
        ST.wipeDeadline = 0
        say(Tr("Wipe cancelled. Nothing deleted."))
    elseif command == "" or command == "book" then
        if ST.fieldbook or ST.book then (ST.fieldbook or ST.book):Toggle() else say(Tr("Book module unavailable; reload the UI.")) end
    elseif command == "notes" then
        if ST.book then ST.book:OpenNotes() else say(Tr("Book module unavailable; reload the UI.")) end
    elseif command == "encounters" then
        if ST.encounters then ST.encounters:Report(say) else say(Tr("Encounter module unavailable.")) end
    elseif command == "log all" then
        if ns.BestiaryCombatFeed then ns.BestiaryCombatFeed:SelectAllEvents(say) end
    elseif command == "log" then
        if ns.BestiaryCombatFeed then ns.BestiaryCombatFeed:Report(say) end
        if ns.SpellIDWindow then ns.SpellIDWindow:Report(say) end
    elseif command == "watchbuff" or command:match("^watchbuff ") then
        if ns.SpellIDWindow then ns.SpellIDWindow:WatchBuff(message:match("^%s*%S+%s*(.-)%s*$"), say) end
    elseif command == "scan" then
        if ST.encounters then ST.encounters:Scan(); ST.encounters:Report(say) else say(Tr("Encounter module unavailable.")) end
    elseif command == "debug pickpocket on" or command == "debug pickpocket off" then
        local trace=ns.PickpocketDiagnostics
        if not trace then say("Pickpocket diagnostics unavailable; reload the UI.");return end
        trace.enabled=command=="debug pickpocket on"
        if trace.enabled then trace.rows={} end
        say(trace.enabled and "Pickpocket cash trace on. Perform one coin-only pick, then /fieldbook debug pickpocket to copy the report."
            or "Pickpocket cash trace off.")
    elseif command == "debug pickpocket" then
        if ns.PickpocketDiagnostics and ns.ShowDebugReport then ns.ShowDebugReport(ns.PickpocketDiagnostics:Report()) end
    elseif command == "debug locations on" or command == "debug locations off" then
        local L=ns.CreatureLocations
        if not L then say("Location module unavailable; reload the UI.");return end
        L.SetPrototypeEnabled(command=="debug locations on")
        say(L.prototypeEnabled and "Nearby creature locations on (live-test default): within 40 yards and matching 42-yard zone samples."
            or "Nearby creature locations paused until /reload. Saved locations are retained.")
        say("/fieldbook debug locations opens the current range and border checks.")
    elseif command == "debug locations zone" or command == "debug locations continent" then
        local L=ns.CreatureLocations
        if not L then say("Location module unavailable; reload the UI.");return end
        L.SetPrototypeLookup(command:match("(%w+)$"))
        say("Location prototype lookup: "..L.prototypeLookup.." until /reload. Run /fieldbook debug locations to inspect it.")
    elseif command == "debug locations" then
        local L=ns.CreatureLocations
        if not L then say("Location module unavailable; reload the UI.");return end
        local lines={}
        L.ReportPrototype(function(line) lines[#lines+1]=line end,ST.journal)
        if ns.ShowDebugReport then ns.ShowDebugReport(table.concat(lines,"\n"))
        else for _,line in ipairs(lines) do say(line) end end
        say("Location snapshot opened. Live-test recording is on by default; off pauses it until /reload.")
    elseif command == "debug kills on" or command == "debug kills off" then
        if not ns.KillDiagnostics then say("Kill diagnostic module unavailable; reload the UI."); return end
        local enabled = command == "debug kills on"
        ns.KillDiagnostics:SetEnabled(enabled)
        if enabled then
            ns.KillDiagnostics:Sample("target", ST.journal, "start")
            ns.KillDiagnostics:Sample("mouseover", ST.journal, "start")
        end
        say(enabled and "Kill evidence recording on until /reload. Qualified kills and discovery remain active. /fieldbook debug kills opens the report."
            or "Kill evidence recording off.")
    elseif command == "debug kills" then
        if not ns.KillDiagnostics then say("Kill diagnostic module unavailable; reload the UI."); return end
        local lines = {}
        ns.KillDiagnostics:Report(function(line) lines[#lines + 1] = line end)
        if ns.ShowDebugReport then ns.ShowDebugReport(table.concat(lines, "\n")) end
        say("Kill diagnostic snapshot opened. Decision lines separate kill awards from discovery knowledge.")
    elseif command == "debug bestiary model on" or command == "debug bestiary model off" or command == "debug bestiary model verify" then
        local probe=ns.BestiaryModelProbe
        if not probe then say("Bestiary model probe unavailable.");return end
        probe:SetEnabled(command~="debug bestiary model off",command=="debug bestiary model verify")
        say(probe.enabled and "Bestiary model probe on. Select encountered creatures, then /fieldbook debug bestiary model to copy the report."
            or "Bestiary model probe off.")
    elseif command == "debug bestiary model" then
        if ns.BestiaryModelProbe and ns.ShowDebugReport then ns.ShowDebugReport(ns.BestiaryModelProbe:Report()) end
    elseif command == "debug model" then
        if not ST.gatheringBook or not ST.gatheringBook.ReportModel then say("Open the Gatherer's Compendium first.");return end
        local lines={}
        ST.gatheringBook:ReportModel(function(line) lines[#lines+1]=line end)
        if ns.ShowDebugReport then ns.ShowDebugReport(table.concat(lines,"\n")) end
    elseif command == "debug on" or command == "debug off" then
        local enabled = command == "debug on"
        if ns.CastIDs then ns.CastIDs:SetDebug(enabled) end
        say(enabled and "Cast ID diagnostics on until /reload." or "Cast ID diagnostics off.")
    elseif command == "debug ?" then
        say("/fieldbook debug opens a copyable diagnostic report; /fieldbook debug on | off toggles cast ID diagnostic text.")
        say("/fieldbook debug kills on | off controls the temporary kill evidence recorder; /fieldbook debug kills opens its report.")
        say("/fieldbook debug locations opens nearby-map/range checks; append on | off for temporary observation recording, or zone | continent to compare lookup maps.")
    elseif command == "debug" then
        local lines = {}
        local function say(line)
            lines[#lines + 1] = line
        end
        local function section(label, source, method)
            if not source or type(source[method]) ~= "function" then return end
            local ok = pcall(source[method], source, say)
            if not ok then say(label .. ": diagnostic collection failed; other sections follow.") end
        end
        local function collect()
            section("Cast ID display", ns.CastIDs, "Report")
            section("Spell ID window", ns.SpellIDWindow, "Report")
            section("Automatic abilities", ST.journal, "ReportBuffs")
            section("Player Loss of Control", ST.lossOfControl, "Report")
            section("Automatic behaviours", ST.journal, "ReportBehaviours")
            if ns.KillDiagnostics then
                say("Kill evidence recorder: " .. (ns.KillDiagnostics.enabled and "ON" or "OFF")
                    .. ". /fieldbook debug kills opens its separate report.")
            end
            local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "unknown"
            say("Version " .. version .. "; all cast events: " .. diagnostics.events .. "; new observations: " .. diagnostics.learned
                .. "; tooltip callbacks: " .. diagnostics.tooltips)
            say("Last cast check: " .. diagnostics.last)
            say("Events matched to target/mouseover: " .. ns.BestiaryEvents.MatchedEvents() .. ". All-event count includes unrelated units.")
            say("Last tooltip: " .. tooltips.Status())
            if ST.encounters then say("Encounter learning: " .. encounters.status .. " (/fieldbook encounters for details)") end
            if ns.BestiaryCombatFeed then ns.BestiaryCombatFeed:Report(say) end
            for _, unit in ipairs({ "target", "mouseover" }) do
                local trace = {}
                local id, reason = watchedEnemy(unit, nil, nil, trace)
                say(unit .. ": " .. (id and "eligible NPC" or reason))
                if not id and trace.reason then say(unit .. " first failed quest check: " .. trace.reason) end
            end
            local keys = {}
            for key in pairs(probes) do keys[#keys + 1] = key end
            table.sort(keys)
            for _, key in ipairs(keys) do
                local probe = probes[key]
                say(key .. ": " .. probe.latest .. " [" .. probe.samples .. " checks]")
                if probe.problem and probe.problem ~= probe.latest then
                    say("  Earlier non-readable result: " .. probe.problem)
                end
            end
            if #keys == 0 then say("No eligible NPC cast API checks yet. Target an enemy and witness a cast.") end
            say("SECRET = issecretvalue confirmed hidden data. UI may display it, but this addon cannot inspect it.")
            say("API ERROR = call threw an error; it may be an API/access problem, not necessarily secret data.")
            say("MISSING/INVALID = no usable value. API MISSING = function absent. IDLE is normal between casts.")
            say("Readable name OR ID can identify a spell; NPC identity must also pass. Checks are samples, not unique casts.")
            say("Earlier results are session-wide, may belong to a previous target, and survive idle polls until /reload.")
            say("Equal-hit automation unavailable: Forever blocks addon combat-log events; C_DamageMeter exposes totals, not individual hits or crit flags.")
        end
        -- A diagnostic failure must leave a copyable partial report. Error
        -- payloads can contain restricted data, so never append them verbatim.
        local ok = pcall(collect)
        if not ok then say("Report interrupted by a diagnostic error; available snapshot is shown above.") end
        if ns.ShowDebugReport then
            ns.ShowDebugReport(table.concat(lines, "\n"))
        else
            -- Degraded hosts can still expose the report if the UI module failed.
            for _, line in ipairs(lines) do
                if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line) end
            end
        end
    elseif command == "alerts" then
        ST.db.announce = not ST.db.announce
        say(ST.db.announce and Tr("Discovery messages on.") or Tr("Discovery messages off."))
    else
        local creatures, spells = 0, 0
        for _, creature in pairs(ST.trackingDB.bestiary.creatures) do
            creatures = creatures + 1
            for _ in pairs(creature.spells) do spells = spells + 1 end
            for _ in pairs(creature.names or {}) do spells = spells + 1 end
        end
        say(string.format(Tr("%s creatures; %s observed creature/ability pairs."), creatures, spells))
        say(Tr("Learns from direct NPC casts and readable post-combat records, including party encounters."))
        if ST.encounters then say(string.format(Tr("Encounter learning: %s"), encounters.status)) end
        say(string.format(Tr("Unreadable spell IDs this session: %s (readable active cast names can still be learned)."), observer.Skipped()))
        say(Tr("/fieldbook debug explains discovery checks (no hidden spell data)."))
        say(Tr("/fieldbook alerts toggles discovery messages; /fieldbook wipe starts the double-confirmed wipe."))
        say(Tr("/fieldbook opens the Forever Fieldbook Bestiary; confirm entries and add your own ability notes there."))
        say(Tr("/fieldbook notes opens ID Logs and Notes for the selected Bestiary creature."))
    end
end
