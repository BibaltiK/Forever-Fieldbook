local _,ns=...
local Tr=ns.Tr

-- Bestiary event dispatch and the periodic observation scan. The bootstrap
-- registers the frame and attaches getters; this module reads the current
-- journal, settings and wipe hold for every event.
local E={}
ns.BestiaryEvents=E
local S=ns.Secrets
local public, publicString = S.Public, S.String
local readTrue, valueState = S.ReadTrue, S.ValueState
local O=ns.BestiaryObserver
local diagnostics, noteProbe = O.diagnostics, O.NoteProbe
local tooltips=ns.BestiaryTooltips
local matchedEvents=0
local elapsedSinceScan=0
local bindingReminderShown=false
local env

function E.Attach(getters)
    env=getters
end

function E.MatchedEvents() return matchedEvents end

local function watchedAlias(unit)
    if not publicString(unit) then return end
    if unit == "target" or unit == "mouseover" then return unit end
    -- A nameplate/boss token may refer to our target. Require a readable match;
    -- this never admits unrelated background enemies.
    for _, watched in ipairs({ "target", "mouseover" }) do
        if readTrue(UnitIsUnit, unit, watched) then return watched end
    end
end

local function remindAboutUnboundBookKey()
    if bindingReminderShown or type(GetBindingKey) ~= "function" then return end
    bindingReminderShown = true
    local primary, secondary = GetBindingKey("CLASSICBESTIARY_BOOK")
    if not primary and not secondary then
        env.say(Tr("The Forever Fieldbook Bestiary has no keybinding. Bind it in Options > Keybindings."))
    end
end

function E.Dispatch(event, ...)
    local db, journal, book = env.db(), env.journal(), env.book()
    local lossOfControl, encounters = env.lossOfControl(), env.encounters()
    local unit, castGUID, spellID, sentSpellID = ...
    if not db or env.paused() then return end
    if not db or env.paused() then return end
    if ns.BestiaryCombatLog and (event == "DAMAGE_METER_RESET" or event == "PLAYER_ENTERING_WORLD" and unit == true) then
        ns.BestiaryCombatLog:RetainMeterSessions({})
    end
    if event == "COMBAT_LOG_MESSAGE" then
        if ns.BestiaryCombatFeed and not env.afterWipeHold() then ns.BestiaryCombatFeed:Message(...) end
        return
    end
    if ns.BestiaryCombatFeed then
        if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_REGEN_ENABLED" then
            ns.BestiaryCombatFeed:Listen()
        elseif not env.afterWipeHold() and (event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_CHANNEL_STOP") then
            ns.BestiaryCombatFeed:PlayerInterrupted(event, unit, castGUID, spellID, sentSpellID, select(5,...), env.watchedEnemy)
        elseif event=="PLAYER_DEAD" and not env.afterWipeHold() then
            ns.BestiaryCombatFeed:PlayerDied(env.watchedEnemy, function(id, abilityID, spell, creature)
                if env.afterWipeHold() or not journal or not journal.entries[id] or journal.entries[id].confirmed then return end
                ns.BestiaryCombatLog:Record(creature, abilityID, spell, nil, nil, "recap", id)
                O.StoreObserved(id, abilityID, spell, journal:GetCreatureName(id), "recap")
            end)
        end
    end
    if lossOfControl and not env.afterWipeHold() then lossOfControl:Event(event, ...) end
    if journal and not env.afterWipeHold() and journal.BeastLoreEvent then
        journal:BeastLoreEvent(event,unit,castGUID,spellID,sentSpellID)
    end
    if encounters then encounters:Event(event) end
    if event == "MODIFIER_STATE_CHANGED" then
        if unit == "LCTRL" or unit == "RCTRL" then tooltips.RefreshAbility() end
    elseif event == "SPELL_DATA_LOAD_RESULT" then
        if public(castGUID) and castGUID == true then
            if journal and journal.SpellNameLoaded then journal:SpellNameLoaded(unit) end
            if ns.BestiaryCombatLog then ns.BestiaryCombatLog:SpellNameLoaded(unit) end
        end
    elseif event == "SPELL_TEXT_UPDATE" then
        tooltips.RefreshAbility()
    elseif event == "PLAYER_LOGIN" then
        remindAboutUnboundBookKey()
    elseif event == "PLAYER_TARGET_CHANGED" then
        if journal then journal:UpdateDeletedSelections() end
        env.setAfterWipeHold(false)
        O.ObserveCurrent("target", true)
        if journal and journal.ObserveBuffs then journal:ObserveBuffs("target") end
        if book then book:FollowNotesTarget() end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        if journal then journal:UpdateDeletedSelections() end
        env.setAfterWipeHold(false)
        O.ObserveCurrent("mouseover")
        if journal and journal.ObserveBuffs then journal:ObserveBuffs("mouseover") end
    elseif event == "CHAT_MSG_MONSTER_EMOTE" then
        if journal and not env.afterWipeHold() then journal:RecordMonsterEmote(unit,castGUID,select(12,...)) end
    elseif event == "PARTY_KILL" then
        if journal and not env.afterWipeHold() then journal:RecordPartyKill(unit, castGUID) end
    elseif event == "UNIT_DIED" then
        if journal and not env.afterWipeHold() then journal:RecordUnitDeath(unit) end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if journal then journal:ObserveZoneTerritory() end
        if journal then journal:ClearKillEvidence() end
        if journal and not env.afterWipeHold() and journal.ObserveBuffs then
            journal:ObserveBuffs("target"); journal:ObserveBuffs("mouseover")
        end
    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED_INDOORS" then
        if journal then journal:ObserveZoneTerritory() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if journal and not env.afterWipeHold() and journal.ObserveBuffs then
            journal:ObserveBuffs("target"); journal:ObserveBuffs("mouseover")
        end
    elseif event == "UNIT_AURA" then
        local watched = watchedAlias(unit)
        if watched and journal and not env.afterWipeHold() and journal.ObserveBuffs then journal:ObserveBuffs(watched) end
    elseif event == "UNIT_HEALTH" then
        local watched = watchedAlias(unit)
        if watched and journal then journal:RecordKill(watched) end
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_EMPOWER_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        -- START counts even if interrupted later: the enemy was seen attempting it.
        -- SUCCEEDED captures instant casts without inferring from damage or auras.
        diagnostics.events = diagnostics.events + 1
        local watched = watchedAlias(unit)
        if watched then
            matchedEvents = matchedEvents + 1
            local state = valueState(spellID, "id")
            noteProbe("Matched cast event", "spell ID " .. state, state ~= "READABLE")
            O.Remember(watched, spellID, nil, sentSpellID)
            -- Use the actual active cast name if the spell cache is not ready.
            O.ObserveCurrent(watched)
        elseif not publicString(unit) then
            noteProbe("Unmatched event unit", valueState(unit), true)
            diagnostics.last = "Event unit " .. valueState(unit) .. "; cannot associate with target/mouseover."
        end
    end
end

function E.Update(elapsed)
    local db, journal, encounters = env.db(), env.journal(), env.encounters()
    if not db or env.paused() then return end
    if not db or env.paused() then return end
    if ns.BestiaryCombatFeed then ns.BestiaryCombatFeed:Update(elapsed) end
    if journal and not env.afterWipeHold() and journal.PollBeastLore then journal:PollBeastLore(elapsed) end
    if journal and not env.afterWipeHold() and journal.PollBuffs then journal:PollBuffs(elapsed) end
    if encounters then encounters:Update(elapsed) end
    elapsedSinceScan = elapsedSinceScan + elapsed
    if elapsedSinceScan < 0.2 then return end
    elapsedSinceScan = 0
    O.ObserveCurrent("target")
    O.ObserveCurrent("mouseover")
end
