local _,ns=...

-- Wires the Bestiary journal to its companion features: soul shards, the spell ID
-- window, automatic ability callbacks and loss-of-control observation. Every
-- dependency is a getter so the callbacks see the current bootstrap state.
local W={}
ns.BestiaryJournalSetup=W

function W.Wire(journal, env)
    local lossOfControl
    if journal then
        if ns.InitializeSoulShards then
            ns.InitializeSoulShards(env.db(), journal, env.watchedEnemy, function() return env.paused() or env.afterWipeHold() end)
        end
        if ns.SpellIDWindow and ns.SpellIDWindow.SetCreatureLockedCheck then
            ns.SpellIDWindow:SetCreatureLockedCheck(function(candidate)
                local entry = journal.entries[candidate.id]
                return entry and entry.confirmed == true or false
            end)
        end
        if ns.SpellIDWindow and ns.SpellIDWindow.SetRecordedAbilityCheck then
            ns.SpellIDWindow:SetRecordedAbilityCheck(function(candidate, spellID)
                -- An unverified target is not evidence of who caused a debuff.
                if candidate.label == "Target:" then return false end
                local entry = journal.entries[candidate.id]
                for _, ability in pairs(entry and entry.abilities or {}) do
                    if ability.spellID == spellID and ability.state ~= "rejected" then return true end
                end
                return false
            end)
        end
        if journal.SetAutomaticRecordCallback then journal:SetAutomaticRecordCallback(function(message, details)
            if details and details.spellID and details.kind ~= "behaviour" then
                if env.db().spellFeedback == true then env.say(message) end
            else env.say(message) end
        end) end
        if ns.SpellIDWindow and ns.SpellIDWindow.SetAssignmentCapture then
            ns.SpellIDWindow:SetAssignmentCapture(function(unit, spellID, kind)
                if env.afterWipeHold() or not journal.CaptureSpellAssignment then return end
                return journal:CaptureSpellAssignment(unit, spellID, kind, env.say, function() return not env.afterWipeHold() end)
            end)
        end
        if ns.SpellIDWindow and ns.SpellIDWindow.SetCreatureOpener then
            ns.SpellIDWindow:SetCreatureOpener(function(candidate)
                if ns.InitializationBlocked or env.afterWipeHold() or not env.book() then return false end
                return candidate.open(function(id)
                    return env.book():GetShell():ShowSection("bestiary", {creatureID=id})
                end)
            end)
        end
        if ns.CreateLossOfControlObserver then lossOfControl = ns.CreateLossOfControlObserver(journal, env.watchedEnemy, function(message) if env.db().spellFeedback == true then env.say(message) end end) end
        journal:SetPointsRecordedCallback(function(entry, amount, reason, observation)
            local killTitles = { ["first kill"] = "First kill!", ["silver star"] = "25 kills!", ["gold star"] = "50 kills!!", ["gold crown"] = "100 kills!!!" }
            local discoveryTitles = { location = "New Location Observed" }
            local title = killTitles[reason] or (reason == "new creature entry" and "New discovery!")
                or (observation and discoveryTitles[observation.kind])
            if title then env.announce(entry, title, amount, observation, killTitles[reason] ~= nil,journal:GetPointAnnouncements()) end
        end)
        journal:SetEntryAddedCallback(function(entry, discovered, observation, previouslyCredited, existed)
            if ns.RecordFieldbookDiscovery then ns.RecordFieldbookDiscovery("bestiary",entry,journal) end
            local chatEnabled=journal:GetCreatureAnnouncement()
            local title=discovered and (existed and "Entry updated" or "New discovery!")
                or (previouslyCredited and "Entry restored" or "Entry observed")
            env.announce(entry,title,nil,observation,false,chatEnabled)
        end)
        journal:SetDiscoveryRecordedCallback(function(entry, observation)
            env.announce(entry,"New Location Observed",nil,observation,false,journal:GetCreatureAnnouncement())
        end)
    end
    return lossOfControl
end
