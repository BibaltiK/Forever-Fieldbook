local _, ns = ...
local Tr = ns.Tr

ns.TrackingSections = {{"bestiary","Bestiary"},{"gathering","Gatherer's Compendium"},
    {"atlas","Traveller's Atlas"},{"angling","Angler's Almanac"},{"ledger","Merchant's Ledger"},
    {"treasure","Treasure Journal"},{"lore","Lorekeeper's Chronicle"},{"items","Item Compendium"}}
function ns.GetSectionAccountTracking(db,section)
    local choices=db.accountTrackingSections
    if type(choices)=="table" and type(choices[section])=="boolean" then return choices[section] end
    return db.accountWideTracking~=false
end
function ns.ValidTrackingSections(value)
    if value==nil then return true end
    if type(value)~="table" or getmetatable(value) then return false end
    local known={};for _,section in ipairs(ns.TrackingSections) do known[section[1]]=true end
    for key,enabled in pairs(value) do if not known[key] or type(enabled)~="boolean" then return false end end
    return true
end

-- The saved Fieldbook choice owns startup intent; the CVar is client-wide.
-- Apply only at initialization, explicit option changes and settings resets.
function ns.ApplySpellIDTooltipPreference(db)
    if type(db.showSpellIDs) ~= "boolean" then db.showSpellIDs = true end
    db.spellIDTooltipInitialized = nil -- obsolete first-run marker
    if type(GetCVarBool) == "function" then
        local ok, enabled = pcall(GetCVarBool, "tooltipShowAuraSpellIDs")
        if ok and enabled == (db.showTooltips ~= false and db.showSpellIDs) then return end
    end
    if type(SetCVar) == "function" then
        pcall(SetCVar, "tooltipShowAuraSpellIDs", (db.showTooltips ~= false and db.showSpellIDs) and "1" or "0")
    end
end

ns.BestiaryImmunityEffects = {
    "Bleed", "Poison", "Disease", "Curse", "Stun", "Fear", "Horror", "Polymorph",
    "Charm", "Sleep", "Disorient", "Incapacitate", "Root", "Snare", "Daze",
    "Silence", "Interrupt", "Disarm", "Banish", "Knockback",
}
ns.BestiaryImmunityEffectNames = {}
for _,name in ipairs(ns.BestiaryImmunityEffects) do ns.BestiaryImmunityEffectNames[name]=true end

-- Only client-observed legacy marks can become verified basic information.
-- Old manual dispositions are removed and will be filled by a readable reaction.
function ns.MigrateDisposition(entry)
    local marks,sources=entry.behaviours or {},entry.behaviourSources or {}
    if not entry.disposition and entry.personalEncountered then
        local hostile=marks.Hostile and sources.Hostile=="unitReaction"
        local neutral=marks.Neutral and sources.Neutral=="unitReaction"
        if hostile and not neutral then entry.disposition="Hostile"
        elseif neutral and not hostile then entry.disposition="Neutral" end
    end
    for _,field in ipairs({"behaviours","behaviourSources","ignoredBehaviours"}) do
        if entry[field] then entry[field].Hostile=nil;entry[field].Neutral=nil end
    end
    for i=#(entry.rumours or {}),1,-1 do
        local claim=entry.rumours[i]
        if claim.kind=="behaviour" and (claim.value=="Hostile" or claim.value=="Neutral") then table.remove(entry.rumours,i) end
    end
end

function ns.EarliestEncounterTime(left, right)
    local function valid(value)
        return not (issecretvalue and issecretvalue(value)) and type(value)=="number"
            and value>0 and value<=9999999999 and value==math.floor(value)
    end
    left=valid(left) and left or nil
    right=valid(right) and right or nil
    return left and right and math.min(left,right) or left or right
end

-- Keep legacy name keys for notes, reports and editing. Distinguish same-named
-- observed variants by their actual ID whenever the original key is occupied.
function ns.ObservedAbilityKey(abilities, name, spellID, preserveUnlinked)
    local function occupied(key)
        local known = abilities[key]
        return known and known.spellID ~= spellID and (known.spellID or preserveUnlinked)
    end
    local key, suffix = name, " (" .. spellID .. ")"
    if occupied(key) then
        key = #name + #suffix <= 100 and name .. suffix or "Spell ID " .. spellID
        local variant = 1
        while occupied(key) do
            variant = variant + 1
            key = "Spell ID " .. spellID .. " (" .. variant .. ")"
        end
    end
    return key
end

local helpCallVerbs = {
    calls=true, calling=true, cries=true, crying=true, shouts=true, shouting=true,
    yells=true, yelling=true, howls=true, howling=true, screeches=true, screeching=true,
    roars=true, roaring=true, bellows=true, bellowing=true,
}
local helpRequests = { help=true, aid=true, assistance=true, reinforcements=true }

local function monsterEmoteBehaviour(message, sender)
    message = message:match("^%s*(.-)%s*$")
    -- The client sends either a literal %s or the creature's name.
    local prefix = message:sub(1, 3) == "%s " and "%s " or sender .. " "
    if message:sub(1, #prefix) ~= prefix then return end
    local action = message:sub(#prefix + 1)
    if action == "attempts to run away in fear!" then return "Flees at low health" end
    action = action:lower()
    if action:match("^becomes%s+enraged[!.]*$") then return "Enrages" end

    -- The call must be the speaker's own action, as in "pounds his chest, calling
    -- for help". A creature that "hears a cub calling for help" is only listening.
    local lead, request = action:match("^(.-)%s+for%s+(%a+)[!.]*$")
    if not helpRequests[request] then return end
    lead = lead:gsub("%s+out$", "")
    local verb = lead:match("^%s*(%a+)$") or lead:match("^is%s+(%a+)$")
        or lead:match(",%s*(%a+)$") or lead:match("%s+and%s+(%a+)$")
        or lead:match("%s+while%s+(%a+)$")
    if helpCallVerbs[verb] then return "Calls allies" end
end

function ns.CreateBestiaryJournal(db, identify, trackingDB)
    trackingDB = trackingDB or db
    trackingDB.bestiary = type(trackingDB.bestiary) == "table" and trackingDB.bestiary or {}
    trackingDB.bestiary.entries = type(trackingDB.bestiary.entries) == "table" and trackingDB.bestiary.entries or {}
    trackingDB.bestiary.creatures = type(trackingDB.bestiary.creatures) == "table" and trackingDB.bestiary.creatures or {}
    trackingDB.bestiary.deletedEntries=type(trackingDB.bestiary.deletedEntries)=="table" and trackingDB.bestiary.deletedEntries or {}
    local journal = { entries = trackingDB.bestiary.entries, revision = 0 }
    for _,entry in pairs(journal.entries) do ns.MigrateDisposition(entry) end
    local activeAccountWideTracking = ns.GetSectionAccountTracking(db,"bestiary")
    local activeTrackingSections={}
    for _,section in ipairs(ns.TrackingSections) do activeTrackingSections[section[1]]=ns.GetSectionAccountTracking(db,section[1]) end
    local seenGUIDs = {}
    local seenOrder, nextSeen, sightingLimit = {}, 1, 2048
    local function clearSightings()
        seenGUIDs, seenOrder, nextSeen = {}, {}, 1
    end
    local function rememberSighting(guid, id)
        if seenGUIDs[guid] then return false end
        local previous = seenOrder[nextSeen]
        if previous and seenGUIDs[previous.guid] == previous then seenGUIDs[previous.guid] = nil end
        local observed = { guid = guid, id = id }
        seenGUIDs[guid], seenOrder[nextSeen] = observed, observed
        nextSeen = nextSeen % sightingLimit + 1
        return true
    end
    local killedGUIDs = {}
    local killInstances = {}
    local recentKills
    local instanceLimit, observationSeconds, pendingSeconds, recentLimit = 64, 120, 10, 512
    local onEntryAdded, onPointsAwarded, onPointsRecorded, onEventLogChanged
    local onAutomaticRecorded
    local behaviourDiagnostics={events=0,matched=0,recorded=0,last="No monster emote received.",lastMatched="No readable behaviour emote received."}
    local restoreObservations
    local ledger
    local rankLabels = { elite = "Elite", rare = "Rare", rareelite = "Rare Elite", worldboss = "World Boss" }
    local rankPriority = { ["Rare"] = 1, ["Elite"] = 2, ["Rare Elite"] = 3, ["World Boss"] = 4 }
    local magicSchools = { Arcane=true, Fire=true, Frost=true, Holy=true, Nature=true, Shadow=true }
    local behaviourNames = {
        Melee=true, Ranged=true, Caster=true,
        ["Flees at low health"]=true, ["Calls allies"]=true, Patrols=true,
        Summons=true, Heals=true, Enrages=true, Stealths=true,
    }
    local function public(v) return not (issecretvalue and issecretvalue(v)) end
    local function str(v) return public(v) and type(v) == "string" and v ~= "" end
    local function number(v) return public(v) and type(v) == "number" and v > 0 and v < math.huge and v == math.floor(v) end
    local function read(fn, ...)
        if type(fn) ~= "function" then return end
        local ok, value = pcall(fn, ...)
        if ok and public(value) then return value end
    end
    local function creatureID(guid)
        if not str(guid) or #guid > 128 then return end
        local id = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-%w+$"))
        if number(id) then return id end
    end
    local function now()
        local value = read(GetTime)
        if type(value) == "number" and value >= 0 and value < math.huge then return value end
    end
    local function decision(guid, status, points)
        if ns.KillDiagnostics and ns.KillDiagnostics.enabled then
            ns.KillDiagnostics:Decision(guid, status, points or 0)
        end
        return status == "accepted"
    end
    local function clearTerminal(guid, observed)
        if observed.deadline then decision(guid, "stale: living reset or combat state unknown") end
        observed.dead, observed.eligible, observed.rejected, observed.deadline = nil, nil, nil, nil
    end
    local function pruneInstances(at)
        for guid, observed in pairs(killInstances) do
            local deadline = observed.deadline or (observed.seenAt + observationSeconds)
            if at > deadline or at < observed.seenAt then
                killInstances[guid] = nil
                decision(guid, "expired: observation or pending evidence")
            end
        end
    end
    local function observeInstance(id, guid, at)
        if not at or creatureID(guid) ~= id then return end
        pruneInstances(at)
        local observed = killInstances[guid]
        if not observed then
            local count, oldestGUID, oldest = 0, nil, math.huge
            for key, value in pairs(killInstances) do
                count = count + 1
                if value.seenAt < oldest then oldestGUID, oldest = key, value.seenAt end
            end
            if count >= instanceLimit then
                killInstances[oldestGUID] = nil
                decision(oldestGUID, "evicted: observation limit")
            end
            observed = { id = id }
            killInstances[guid] = observed
        end
        observed.seenAt = at
    end
    local function clean(value, limit)
        if not str(value) then return end
        -- Literal field notes only: no links, textures, colors or control codes.
        value = value:gsub("|", ""):gsub("[%c]", " "):match("^%s*(.-)%s*$")
        if value == "" or #value > limit then return end
        return value
    end
    -- Zone names come from the zone map, not a town/area label in GetZoneText.
    local function currentZone()
        local sub=clean(read(GetSubZoneText),200)
        local raw=clean(read(GetRealZoneText),200) or clean(read(GetZoneText),200)
        -- Instance maps may be absent, be a floor, or lead to an outdoor parent.
        -- The instance's own name is the location for dungeon/raid observations.
        if type(GetInstanceInfo)=="function" then
            local ok,instance,kind=pcall(GetInstanceInfo)
            if ok and public(kind) and (kind=="party" or kind=="raid") then
                local zone=clean(instance,200) or raw
                if zone then return zone,sub,raw end
            end
        end
        local mapID=read(C_Map and C_Map.GetBestMapForUnit,"player")
        local visited={}
        for _=1,16 do
            if not number(mapID) or visited[mapID] then break end
            visited[mapID]=true
            local info=read(C_Map and C_Map.GetMapInfo,mapID)
            if type(info)~="table" then break end
            local kind=read(function() return info.mapType end)
            local zoneType=Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
            local dungeonType=Enum and Enum.UIMapType and Enum.UIMapType.Dungeon or 4
            if kind==zoneType or kind==dungeonType then
                local zone=clean(read(function() return info.name end),200)
                if zone then return zone,sub,raw end
            end
            mapID=read(function() return info.parentMapID end)
        end
        -- Never turn an explicitly identified subzone into a new top-level zone.
        if raw and raw~=sub then return raw,sub,raw end
    end
    local locationAliases={}
    local function rememberAlias(sub,zone)
        if not sub or not zone or sub==zone or locationAliases[sub]==false then return false end
        if locationAliases[sub] and locationAliases[sub]~=zone then locationAliases[sub]=false;return false end
        if locationAliases[sub]==zone then return false end
        locationAliases[sub]=zone;return true
    end
    local function addSubzone(entry,zone,sub)
        if not zone or not sub or zone==sub then return false end
        entry.subzones=entry.subzones or {};entry.subzones[zone]=entry.subzones[zone] or {}
        if entry.subzones[zone][sub] then return false end
        entry.subzones[zone][sub]=true;return true
    end
    function journal:MigrateLocations()
        -- The reported Sentinel Tower case is identifiable when Westfall was
        -- also recorded. Other names require an observed, unambiguous association.
        local changed=false
        for id,entry in pairs(self.entries) do
            local function hasZone(zone)
                if (entry.locations or {})[zone] then return true end
                for _,maps in ipairs({entry.observationLocations or {},entry.killLocations or {}}) do
                    for _,map in pairs(maps) do if map.name==zone then return true end end
                end
                return false
            end
            local aliases={}
            for sub,zone in pairs(locationAliases) do
                if zone and hasZone(zone) then aliases[sub]=zone end
            end
            if hasZone("Westfall") then aliases["Sentinel Tower"]="Westfall" end
            for sub,zone in pairs(aliases) do
                local personal=(entry.locations or {})[sub]
                if personal then
                    entry.locations[sub]=nil;entry.locations[zone]=true
                    addSubzone(entry,zone,sub);changed=true
                end
                local locked=entry.lockedBasic and entry.lockedBasic.locations
                if locked and locked[sub] then locked[sub]=nil;locked[zone]=true;changed=true end
                for _,progress in ipairs({entry.discoveryProgress or {},
                    trackingDB.bestiary.points and trackingDB.bestiary.points.credits[id] or {}}) do
                    if progress.zones and progress.zones[sub] then
                        progress.zones[sub]=nil;progress.zones[zone]=true
                    end
                end
                for _,report in ipairs(entry.sharedReports or {}) do
                    local names,seen={},{}
                    for _,name in ipairs(report.locations or {}) do
                        name=name==sub and zone or name
                        if not seen[name] then names[#names+1]=name;seen[name]=true end
                    end
                    report.locations=names
                end
            end
        end
        if changed then self:Touch() end
        return changed
    end
    function journal:GetSubzones(id,zone)
        local entry=self.entries[id];local names={}
        for name in pairs(entry and entry.subzones and entry.subzones[zone] or {}) do names[#names+1]=name end
        table.sort(names);return names
    end
    local function creatureName(value)
        if not str(value) or #value > 100 or value:find("[%c|]") then return end
        value = value:match("^%s*(.-)%s*$")
        if value == "" or value == UNKNOWNOBJECT or value == UNKNOWN
            or value:match("^Creature #%d+$") or value:match("^Encountered creature #%d+$") then return end
        return value
    end
    function journal:GetCreatureName(id)
        if not number(id) then return end
        local entry = self.entries[id]
        if not entry then return end
        local locked = entry.confirmed and entry.lockedBasic
        local name = locked and creatureName(locked.name) or creatureName(entry.name)
        if name then return name end
        if not entry.confirmed then
            for _, shared in ipairs(entry.sharedReports or {}) do
                name = creatureName(shared.name)
                if name then return name end
            end
        end
    end
    -- Round each milestone award down before adding it to the lifetime total.
    local killMilestones = {
        { kills = 100, points = 3, star = "crown" },
        { kills = 50, points = 2, star = "gold" },
        { kills = 25, points = 1, star = "silver" },
        { kills = 1, points = 1 },
    }
    function journal:GetKnowledgeMultiplier(id)
        local rank = self.entries[id] and self.entries[id].rank
        return (rank == "Rare" or rank == "Rare Elite") and 2 or (rank == "Elite" and 1.5 or 1)
    end
    function journal:GetKillReward(id)
        local entry = self.entries[id]
        -- Kills imported from WoW Forever Diary count in the totals but earn no points.
        local credit = ledger and ledger.credits and ledger.credits[id]
        local imported = credit and math.max(0, math.floor(tonumber(credit.importedKills) or 0)) or 0
        local kills = entry and math.max(0, math.floor(tonumber(entry.kills) or 0) - imported) or 0
        local multiplier = self:GetKnowledgeMultiplier(id)
        local points, star = 0, nil
        for _, milestone in ipairs(killMilestones) do
            if kills >= milestone.kills then
                points = points + math.floor(milestone.points * multiplier)
                star = star or milestone.star
            end
        end
        return points, star, kills
    end
    function journal:GetPointAnnouncements()
        return db.pointAnnouncements ~= false
    end
    function journal:SetPointAnnouncements(enabled)
        db.pointAnnouncements = enabled == true
    end
    function journal:SetPointsAwardedCallback(callback)
        onPointsAwarded = type(callback) == "function" and callback or nil
    end
    function journal:SetPointsRecordedCallback(callback) onPointsRecorded=callback end
    function journal:SetDiscoveryRecordedCallback(callback) self.onDiscoveryRecorded=callback end
    function journal:GetEventLog()
        if type(db.eventLog)~="table" then db.eventLog={startedAt=read(time),entries={}} end
        return db.eventLog
    end
    function journal:SetEventLogChangedCallback(callback) onEventLogChanged=callback end
    function journal:RecordEvent(message, details, template)
        local log=self:GetEventLog()
        log.entries[#log.entries+1]={timestamp=read(time),message=message,details=details,template=template and template.template,args=template and template.args}
        if onEventLogChanged then onEventLogChanged() end
    end
    function journal:SetAutomaticRecordCallback(callback)
        onAutomaticRecorded=type(callback)=="function" and callback or nil
    end
    function journal:RecordAutomaticEvent(message,details,template)
        self:RecordEvent(message,details,template)
        if onAutomaticRecorded then onAutomaticRecorded(message,details) end
    end
    local firstEncounterHistory={}
    for _,event in ipairs(journal:GetEventLog().entries) do
        local details=event.details
        -- Only a scored personal discovery identifies a first encounter. Casts,
        -- later levels/locations and received reports cannot supply this date.
        if type(details)=="table" and details.title=="New discovery!" and details.points==1 and number(details.creatureID) then
            firstEncounterHistory[details.creatureID]=ns.EarliestEncounterTime(firstEncounterHistory[details.creatureID],event.timestamp)
        end
    end
    local function award(self, entry, amount, reason, observation)
        if amount > 0 then ledger.earned = ledger.earned + amount end
        if amount > 0 and onPointsRecorded then onPointsRecorded(entry,amount,reason,observation) end
        if amount > 0 and self:GetPointAnnouncements() and onPointsAwarded then
            onPointsAwarded(entry, amount, reason, observation)
        end
    end
    local function discoveryProgress(entry)
        if type(entry.discoveryProgress) ~= "table" then
            local progress = { levels = {}, zones = {} }
            -- Older journals kept only level endpoints; never infer unseen levels between them.
            if number(entry.levelMin) then progress.levels[entry.levelMin] = true end
            if number(entry.levelMax) then progress.levels[entry.levelMax] = true end
            for zone in pairs(entry.locations or {}) do progress.zones[zone] = true end
            entry.discoveryProgress = progress
        end
        local progress = entry.discoveryProgress
        if progress.points == nil then
            local levels, zones = 0, 0
            for _ in pairs(progress.levels) do levels = levels + 1 end
            for _ in pairs(progress.zones) do zones = zones + 1 end
            -- Remove the first level/zone bonuses from older scoring. Old records
            -- do not retain whether later discoveries happened together.
            progress.points = math.max(0, levels-1) + math.max(0, zones-1)
        end
        return progress
    end
    -- Credit survives deletion of a display entry. Migration runs only once and
    -- preserves the old derived total, including its legacy endpoint rules.
    local function initializePoints()
        if type(trackingDB.bestiary.points) ~= "table" then
            ledger = { version = 1, earned = 0, spent = 0, credits = {}, reservations = {} }
            for id, entry in pairs(journal.entries) do
                local progress = discoveryProgress(entry)
                local credit = { discovered = true, levels = {}, zones = {}, points = progress.points,
                    initial = progress.initial, killPoints = 0, killGUIDs = {} }
                local _, star = journal:GetKillReward(id)
                credit.killPoints = star == "crown" and 6 or (star == "gold" and 3 or (star == "silver" and 1 or 0))
                for level in pairs(progress.levels) do credit.levels[level] = true end
                for zone in pairs(progress.zones) do credit.zones[zone] = true end
                ledger.credits[id] = credit
                ledger.earned = ledger.earned + 1 + credit.points + credit.killPoints
                entry.personalEncountered = true
            end
            trackingDB.bestiary.points = ledger
        else
            ledger = trackingDB.bestiary.points
        end
        -- Reconcile newly available tiers for existing personal records. Keep
        -- earlier credit when a threshold rises; never repeat a paid milestone.
        for id,entry in pairs(journal.entries) do
            local credit = ledger.credits[id]
            if credit and (credit.discovered or entry.personalEncountered) then
                local reward = journal:GetKillReward(id)
                local previous = credit.killPoints or 0
                ledger.earned = ledger.earned + math.max(0, reward - previous)
                credit.killPoints = math.max(previous, reward)
            end
            if entry.personalEncountered or (credit and credit.discovered) then
                local stamp=ns.EarliestEncounterTime(entry.firstEncounteredAt,credit and credit.firstEncounteredAt)
                stamp=ns.EarliestEncounterTime(stamp,firstEncounterHistory[id])
                entry.firstEncounteredAt=stamp
                if credit then credit.firstEncounteredAt=stamp end
            end
        end
    end
    initializePoints()
    local function initializeRecentKills()
        -- Separate from the point ledger: a bounded replay guard, never credit.
        recentKills, killedGUIDs = {}, {}
        local saved = type(trackingDB.bestiary.recentKills) == "table" and trackingDB.bestiary.recentKills or {}
        for index = math.max(1, #saved - recentLimit + 1), #saved do
            local guid = saved[index]
            if creatureID(guid) and not killedGUIDs[guid] then
                recentKills[#recentKills + 1], killedGUIDs[guid] = guid, true
            end
        end
        trackingDB.bestiary.recentKills = recentKills
    end
    initializeRecentKills()
    local function creditFor(id)
        local credit = ledger.credits[id]
        if not credit then
            credit = { levels = {}, zones = {}, points = 0, killPoints = 0, killGUIDs = {} }
            ledger.credits[id] = credit
        end
        return credit
    end
    local locationNotices={}
    local function recordDiscovery(self, entry, level, zone, observation)
        -- Retain observation history without awarding discovery Knowledge.
        local progress = creditFor(entry.id)
        local newLevel=number(level) and not progress.levels[level]
        local newZone=str(zone) and not progress.zones[zone]
        if newLevel then progress.levels[level]=true end
        if newZone then progress.zones[zone]=true end
        progress.initial=nil
        -- Only a newly stored journal zone merits a location announcement.
        if observation.locationZoneAdded and str(zone) and self.onDiscoveryRecorded
            and not observation.entryAnnouncement then
            self.onDiscoveryRecorded(entry, observation)
        end
        if newLevel or newZone then self:Touch() end
    end
    function journal:GetTotals()
        local count = 0
        for id in pairs(self.entries) do if self:GetCreatureName(id) and not self:IsFactionAffiliated(id) then count = count + 1 end end
        return count, ledger.earned
    end
    function journal:GetSharingBalance()
        local reserved = 0
        for _, cost in pairs(ledger.reservations) do reserved = reserved + cost end
        return math.max(0, ledger.earned - ledger.spent - reserved), ledger.earned, ledger.spent, reserved
    end
    function journal:ReserveShare(transaction, cost)
        if not str(transaction) or not (number(cost) or (public(cost) and cost==0)) then return false end
        if ledger.reservations[transaction] then return ledger.reservations[transaction] == cost end
        if self:GetSharingBalance() < cost then return false end
        ledger.reservations[transaction] = cost
        self:Touch()
        return true
    end
    function journal:ReleaseShare(transaction)
        ledger.reservations[transaction] = nil
        self:Touch()
    end
    function journal:CommitShare(transaction, waiveBasic, basicDiscount)
        local cost = ledger.reservations[transaction]
        if not cost then return false end
        -- Settle the recipient's rounded basic-information discount atomically
        -- with the existing reservation; never refund or reprice a paid report.
        if waiveBasic == true then cost = math.max(0, cost - (basicDiscount or 1)) end
        ledger.spent = ledger.spent + cost
        ledger.reservations[transaction] = nil
        self:Touch()
        return true, cost
    end
    function journal:GetSharingStorage()
        if trackingDB ~= db then
            trackingDB.bestiary.sharingCharacters = trackingDB.bestiary.sharingCharacters or {}
            local stores, key = trackingDB.bestiary.sharingCharacters, db.accountTrackingKey
            stores[key] = stores[key] or { sequence = 0, receipts = {}, incoming = {} }
            return stores[key]
        end
        trackingDB.bestiary.sharing = trackingDB.bestiary.sharing or { sequence = 0, receipts = {}, incoming = {} }
        return trackingDB.bestiary.sharing
    end
    function journal:Touch() self.revision = self.revision + 1 end
    function journal:GetFactionQuestObjective(id)
        local entry=self.entries[id]
        return entry and number(entry.factionQuestObjective) and entry.factionQuestObjective or nil
    end
    local fieldEnemyFactions = {
        [3732] = "Horde", -- Forsaken Seeker
        [3733] = "Horde", -- Forsaken Herbalist
        [3734] = "Horde", -- Forsaken Thug
    }
    function journal:GetFieldEnemyFaction(id)
        return fieldEnemyFactions[id]
    end
    function journal:GetFactionAffiliation(id)
        local entry = self.entries[id]
        return (entry and entry.factionAffiliation) or fieldEnemyFactions[id]
    end
    function journal:IsFactionEnemyException(id)
        -- The Bathran's Haunt enemies and Kaijo's banner bounty do not need an active kill objective.
        return fieldEnemyFactions[id] ~= nil or id == 263071
    end
    function journal:IsFactionAffiliated(id)
        local entry=self.entries[id]
        return entry~=nil and (entry.factionAffiliation=="Alliance" or entry.factionAffiliation=="Horde")
            and not self:IsFactionEnemyException(id) and not self:GetFactionQuestObjective(id)
    end
    function journal:MarkFactionAffiliation(id, faction, questObjective, service)
        if faction~="Alliance" and faction~="Horde" then return end
        local entry=self.entries[id]
        -- Keep personal kill-objective evidence after quest completion. It can
        -- also restore a previously hidden page without losing its knowledge.
        -- A later explicit civilian/service identification removes the exception.
        if entry and (entry.factionAffiliation~=faction or (service and entry.factionQuestObjective~=nil)
            or (number(questObjective) and not self:GetFactionQuestObjective(id))) then
            entry.factionAffiliation=faction
            if service then entry.factionQuestObjective=nil
            elseif number(questObjective) then entry.factionQuestObjective=questObjective end
            self:Touch()
        end
    end
    function journal:GetFirstEncounteredAt(id)
        if not number(id) then return end
        local entry=self.entries[id]
        if not entry then return end
        local credit=ledger.credits[id]
        return ns.EarliestEncounterTime(entry.firstEncounteredAt,credit and credit.firstEncounteredAt),
            entry.personalEncountered==true or (credit and credit.discovered==true) or false
    end
    function journal:SetEntryAddedCallback(callback)
        onEntryAdded = type(callback) == "function" and callback or nil
    end
    db.deletedBestiarySelections=type(db.deletedBestiarySelections)=="table" and db.deletedBestiarySelections or {}
    local deletedSelections=db.deletedBestiarySelections
    function journal:UpdateDeletedSelections()
        for id,tokens in pairs(deletedSelections) do
            if not (trackingDB.bestiary.deletedEntries or {})[id] then deletedSelections[id]=nil
            else
                for unit,guid in pairs(tokens) do
                    local current=read(UnitGUID,unit)
                    if (str(current) and current~=guid) or read(UnitExists,unit)==false then tokens[unit]=nil end
                end
                if not next(tokens) then deletedSelections[id]=nil end
            end
        end
    end
    function journal:DeleteEntry(id)
        if not number(id) or not self.entries[id] then return false end
        if self.ClearBeastLoreCapture then self:ClearBeastLoreCapture(id) end
        self.entries[id] = nil
        trackingDB.bestiary.deletedEntries=trackingDB.bestiary.deletedEntries or {}
        trackingDB.bestiary.deletedEntries[id]=true
        local tokens={}
        for _,unit in ipairs({"target","mouseover"}) do
            local guid=read(UnitGUID,unit)
            if str(guid) and (creatureID(guid)==id or identify(unit)==id) then tokens[unit]=guid end
        end
        if next(tokens) then deletedSelections[id]=tokens end
        -- Forget transient sightings, but keep the durable discovery/kill credit.
        for guid, observed in pairs(seenGUIDs) do if observed.id == id then seenGUIDs[guid] = nil end end
        for guid, observed in pairs(killInstances) do if observed.id == id then killInstances[guid] = nil end end
        -- Remove legacy observations too, so reload cannot migrate the entry back.
        trackingDB.bestiary.creatures[id] = nil
        self:Touch()
        return true
    end
    function journal:GetSingleObservationWindow()
        return db.singleObservationWindow ~= false
    end
    function journal:GetLockNewCritters() return db.lockNewCritters~=false end
    function journal:SetLockNewCritters(enabled) db.lockNewCritters=enabled==true end
    -- Retain the original saved key, including an existing OFF preference.
    function journal:GetAutoRecordAbilities() return db.autoRecordBuffs~=false end
    function journal:SetAutoRecordAbilities(enabled) db.autoRecordBuffs=enabled==true end
    journal.GetAutoRecordBuffs = journal.GetAutoRecordAbilities
    journal.SetAutoRecordBuffs = journal.SetAutoRecordAbilities
    function journal:GetAutoLockEnabled() return db.autoLockEnabled~=false end
    function journal:GetAutoLockKills() return number(db.autoLockKills) and db.autoLockKills or 10 end
    function journal:IsEntryAutoLocked(id)
        local entry=self.entries[id]
        if not entry or not entry.confirmed then return false end
        if entry.autoLocked==nil then
            -- Legacy entries have no lock origin. Retain a completed saved
            -- streak as evidence before later content or option changes reset it.
            entry.autoLocked=(entry.unchangedKills or 0)>=self:GetAutoLockKills()
        end
        return entry.autoLocked==true
    end
    function journal:SetAutoLockEnabled(enabled)
        if self:GetAutoLockEnabled()~=(enabled==true) then
            for _,entry in pairs(self.entries) do
                if (entry.unchangedKills or 0)>0 then
                    entry.autoLockResetReason=enabled==true and "auto-lock enabled" or "auto-lock disabled"
                end
                entry.unchangedKills=0
            end
        end
        db.autoLockEnabled=enabled==true
    end
    function journal:SetAutoLockKills(value)
        value=tonumber(value)
        if not number(value) then return false end
        db.autoLockKills=value;return true
    end
    local function contentSignature(value,fields)
        if type(value)~="table" then return type(value)..":"..tostring(value) end
        local parts={}
        for key,item in pairs(value) do
            local encoded=contentSignature(item)
            if fields then fields[key]=encoded end
            local part=contentSignature(key).."="..encoded
            parts[#parts+1]=#part..":"..part
        end
        table.sort(parts)
        return "{"..table.concat(parts).."}"
    end
    local stableFields={"name","category","rank","levelMin","levelMax","locations","subzones","ignoredAbilities",
        "offenses","resistances","immunities","ignoredTypeImmunities","behaviours","behaviourSources","ignoredBehaviours","disposition","damage","idNotes","tameable","discoveryProgress"}
    -- Entries replaced by deletion, reset or backup restore must not be retained.
    local stableRevisions=setmetatable({},{__mode="k"})
    local stableContentSignatures=setmetatable({},{__mode="k"})
    local resetReasons={
        {"levelMin","level range changed"},{"levelMax","level range changed"},
        {"abilities","abilities changed"},{"idNotes","notes changed"},{"damage","damage records changed"},
        {"locations","location changed"},{"subzones","location changed"},
        {"behaviours","behaviour changed"},{"behaviourSources","behaviour changed"},{"ignoredBehaviours","behaviour changed"},
        {"offenses","offenses changed"},{"resistances","resistances changed"},{"immunities","immunities changed"},
        {"ignoredTypeImmunities","immunities changed"},{"ignoredAbilities","abilities changed"},
        {"name","creature details changed"},{"category","creature details changed"},{"rank","creature details changed"},
        {"disposition","disposition changed"},{"tameable","tameability changed"},{"discoveryProgress","discovery record changed"},
    }
    function journal:TrackStableContent(id,skipUnchanged)
        local entry=self.entries[id]
        if not entry then return end
        if skipUnchanged and stableRevisions[entry]==self.revision then return end
        local content={}
        for _,key in ipairs(stableFields) do content[key]=entry[key] end
        -- Pending offers and session-only cast hints are observation evidence.
        -- Only confirmed ability records reset the credited-kill streak.
        for name,ability in pairs(entry.abilities or {}) do
            if ability.state=="confirmed" then
                content.abilities=content.abilities or {}
                content.abilities[name]=ability
            end
        end
        -- Loot is independent of creature recording and never restarts auto-lock.
        local fields={}
        local signature="knowledge4:"..contentSignature(content,fields)
        if entry.autoLockSignature~=signature then
            -- Upgrading a previous signature format must preserve saved progress.
            local upgrading=type(entry.autoLockSignature)=="string" and (entry.autoLockSignature:sub(1,1)=="{"
                or entry.autoLockSignature:sub(1,11)=="knowledge2:"
                or entry.autoLockSignature:sub(1,11)=="knowledge3:")
            entry.autoLockSignature=signature
            if not upgrading then
                if (entry.unchangedKills or 0)>0 then
                    local previous=stableContentSignatures[entry]
                    local reason="recorded information changed"
                    if previous then
                        for _,change in ipairs(resetReasons) do
                            if previous[change[1]]~=fields[change[1]] then reason=change[2];break end
                        end
                    end
                    entry.autoLockResetReason=reason
                end
                entry.unchangedKills=0
            end
        end
        stableContentSignatures[entry]=fields
        stableRevisions[entry]=self.revision
    end
    function journal:GetAlwaysAnchorToMain()
        return db.alwaysAnchorToMain ~= false
    end
    function journal:SetAlwaysAnchorToMain(enabled)
        db.alwaysAnchorToMain = enabled == true
    end
    function journal:GetBlockIncomingOffers()
        return db.blockIncomingOffers == true
    end
    function journal:SetBlockIncomingOffers(enabled)
        db.blockIncomingOffers = enabled == true
        if self.sharing then self.sharing:ApplyIncomingOfferSetting() end
        self:Touch()
    end
    function journal:GetAccountWideTracking(section)
        return ns.GetSectionAccountTracking(db,section or "bestiary")
    end
    function journal:SetAccountWideTracking(enabled,section)
        if section then
            db.accountTrackingSections=db.accountTrackingSections or {}
            db.accountTrackingSections[section]=enabled==true
        else
            -- Retain the legacy bulk setter for existing callers.
            db.accountWideTracking=enabled==true;db.accountTrackingSections=nil
        end
    end
    function journal:IsTrackingChangePending(section)
        if section then return self:GetAccountWideTracking(section)~=activeTrackingSections[section] end
        for key,enabled in pairs(activeTrackingSections) do if self:GetAccountWideTracking(key)~=enabled then return true end end
        return false
    end
    function journal:IsAccountWideTrackingActive()
        return activeAccountWideTracking
    end
    function journal:SetSingleObservationWindow(enabled)
        db.singleObservationWindow = enabled == true
    end
    function journal:GetUIScale()
        if ns.UIScale then return ns.UIScale:Get() end
        return math.max(0.5, math.min(1.5, tonumber(db.uiScale) or 1))
    end
    function journal:SetUIScale(value)
        if ns.UIScale then ns.UIScale:Set(value); return end
        db.uiScale = math.max(0.5, math.min(1.5, tonumber(value) or 1))
        if ns.UIScale then ns.UIScale:Set(db.uiScale) end
    end
    function journal:GetMinimapButton()
        return db.showMinimapButton ~= false
    end
    function journal:GetWorldMapBestiaryButton() return db.showWorldMapBestiaryButton~=false end
    function journal:SetWorldMapBestiaryButton(enabled)
        db.showWorldMapBestiaryButton=enabled==true
        if ns.RefreshWorldMapJournalButtons then ns.RefreshWorldMapJournalButtons() end
    end
    function journal:GetWorldMapMerchantButton() return db.showWorldMapMerchantButton~=false end
    function journal:SetWorldMapMerchantButton(enabled)
        db.showWorldMapMerchantButton=enabled==true
        if ns.RefreshWorldMapJournalButtons then ns.RefreshWorldMapJournalButtons() end
    end
    function journal:GetCloseMapOnJournalOpen() return db.closeMapOnJournalOpen==true end
    function journal:SetCloseMapOnJournalOpen(enabled) db.closeMapOnJournalOpen=enabled==true end
    function journal:GetMapClickNavigation() return db.mapClickNavigation~=false end
    function journal:SetMapClickNavigation(enabled) db.mapClickNavigation=enabled==true end
    ns.IsMapClickNavigationEnabled=function() return journal:GetMapClickNavigation() end
    function journal:SetMinimapButton(enabled)
        db.showMinimapButton = enabled == true
        if ns.MinimapButton then ns.MinimapButton:ApplySettings() end
    end
    function journal:GetNotesFollowTarget()
        return db.creatureNotesFollowTarget ~= false
    end
    function journal:SetNotesFollowTarget(enabled)
        db.creatureNotesFollowTarget = enabled == true
    end
    function journal:GetNotesTarget()
        if not self:GetNotesFollowTarget() then return end
        return self:Observe("target")
    end
    function journal:GetCreatureAnnouncement()
        return db.creatureAnnouncements == true
    end
    function journal:SetCreatureAnnouncement(enabled)
        db.creatureAnnouncements = enabled == true
    end
    function journal:GetDisplayCastIDs()
        return db.displayCastIDs ~= false
    end
    function journal:SetDisplayCastIDs(enabled)
        db.displayCastIDs = enabled == true
        if ns.CastIDs then ns.CastIDs:SetEnabled(db.displayCastIDs) end
    end
    function journal:GetSpellIDWindowOption(key)
        if key == "displaySpellIDWindow" then return db[key] ~= false end
        if key == "spellIDWindowAlpha" then return tonumber(db[key]) or 0.35 end
        return db[key] == true
    end
    function journal:SetSpellIDWindowOption(key, value)
        if key == "spellIDWindowAlpha" then
            db[key] = math.max(0, math.min(1, tonumber(value) or 0.35))
        elseif key == "highlightRestrictedData" or key == "displaySpellIDWindow" or key == "displayHoveredAuraSnapshots" or key == "spellIDWindowLocked" or key == "spellIDWindowIndefinite" or key == "spellIDWindowAutoFade" then
            db[key] = value == true
        else return end
        if ns.SpellIDWindow then ns.SpellIDWindow:ApplySettings() end
        if key=="highlightRestrictedData" then
            if ns.CastIDs and ns.CastIDs.RefreshRestrictedColour then ns.CastIDs:RefreshRestrictedColour() end
            self:Touch()
        end
    end
    function journal:GetTooltips() return db.showTooltips ~= false end
    function journal:SetTooltips(enabled)
        db.showTooltips = enabled == true
        ns.ApplySpellIDTooltipPreference(db)
        if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.SetUnit then
            local ok, _, unit = pcall(GameTooltip.GetUnit, GameTooltip)
            if ok and public(unit) and type(unit) == "string" then pcall(GameTooltip.SetUnit, GameTooltip, unit) end
        end
    end
    function journal:GetSpellFeedback() return db.spellFeedback == true end
    function journal:SetSpellFeedback(enabled) db.spellFeedback = enabled == true end
    function journal:GetKillCountTooltips() return db.showKillCountTooltips~=false end
    function journal:GetSuppressRankInfo() return db.suppressRankInfo~=false end
    function journal:GetDispositionNameColour() return db.dispositionNameColour~=false end
    function journal:SetDispositionNameColour(enabled)
        db.dispositionNameColour=enabled==true
        self:Touch()
    end
    function journal:SetSuppressRankInfo(enabled)
        db.suppressRankInfo=enabled==true
        self:Touch()
    end
    function journal:GetBehaviourTooltips() return db.showBehaviourTooltips~=false end
    function journal:SetBehaviourTooltips(enabled)
        db.showBehaviourTooltips=enabled==true
        self:Touch()
    end
    function journal:SetKillCountTooltips(enabled)
        db.showKillCountTooltips=enabled==true
        self:Touch()
    end
    function journal:GetSpellIDTooltips()
        return db.showSpellIDs ~= false
    end
    function journal:SetSpellIDTooltips(enabled)
        db.showSpellIDs = enabled == true
        ns.ApplySpellIDTooltipPreference(db)
    end
    function journal:GetDarkMode()
        return db.darkMode == true
    end
    function journal:SetDarkMode(enabled)
        db.darkMode = enabled == true
    end
    function journal:GetBackgroundBrightness()
        local value = tonumber(db.backgroundBrightness)
        if not value then return 1 end
        return math.max(0.5, math.min(1.5, value))
    end
    function journal:GetLocationMapBrightness()
        if ns.MapBrightness and ns.MapBrightness.saved then return ns.MapBrightness:Get() end
        local value=db.locationMapBrightness
        if not public(value) or type(value)~="number" or value~=value then return 0.8 end
        return math.max(0.2,math.min(1,value))
    end
    function journal:SetLocationMapBrightness(value)
        if ns.MapBrightness and ns.MapBrightness.saved then
            if public(value) and type(value)=="number" and value==value then ns.MapBrightness:Set(math.max(0.2,math.min(1,value))) end
            return
        end
        if not public(value) or type(value)~="number" or value~=value then return end
        db.locationMapBrightness=math.max(0.2,math.min(1,value))
    end
    function journal:GetLocationTrackingMode()
        return db.locationTrackingMode=="observations" and "observations" or "kills"
    end
    function journal:SetLocationTrackingMode(mode)
        if mode~="kills" and mode~="observations" then return end
        db.locationTrackingMode=mode
    end
    function journal:SetBackgroundBrightness(value)
        value = tonumber(value)
        if not value then return end
        db.backgroundBrightness = math.max(0.5, math.min(1.5, value))
        self:Touch()
    end
    -- Debuff chat reporting is intentionally unavailable: Forever exposes
    -- combat aura details as secret values that addons cannot inspect.
    function journal:Ensure(id, sharedOnly, name, observation)
        if not number(id) then return end
        if not sharedOnly and next(deletedSelections) then
            self:UpdateDeletedSelections()
            if deletedSelections[id] then return end
        end
        -- Retained combat sessions carry names/IDs, not fresh live observations.
        -- Keep explicit deletions authoritative across reload and historical scans.
        if (trackingDB.bestiary.deletedEntries or {})[id] and not sharedOnly and not observation then return end
        name = creatureName(name)
        local wasNamed = self:GetCreatureName(id)
        -- Spell IDs alone cannot establish a creature entry. Shared reports
        -- supply their validated basics immediately after allocating the entry.
        if not sharedOnly and not wasNamed and not name then return end
        if not sharedOnly and observation then
            if trackingDB.bestiary.deletedEntries then trackingDB.bestiary.deletedEntries[id]=nil end
            deletedSelections[id]=nil
        end
        local existed = self.entries[id] ~= nil
        local entry = self.entries[id]
        if not entry then
            entry = { id = id, category = "Unclassified", abilities = {}, damage = {}, locations = {}, offenses = {}, resistances = {}, immunities = {}, behaviours = {}, kills = 0, confirmed = false }
            self.entries[id] = entry
            self:Touch()
        end
        if name and not creatureName(entry.name) then
            entry.name = name
            -- Older versions could lock a nameless page. Repair identity only;
            -- its saved abilities, notes and other locked metadata stay intact.
            if entry.confirmed and entry.lockedBasic and not creatureName(entry.lockedBasic.name) then
                entry.lockedBasic.name = name
            end
            self:Touch()
        end
        local discovered = false
        if not sharedOnly then
            local credit = creditFor(id)
            local stamp=ns.EarliestEncounterTime(entry.firstEncounteredAt,credit.firstEncounteredAt)
            stamp=ns.EarliestEncounterTime(stamp,firstEncounterHistory[id])
            if not credit.discovered and not entry.personalEncountered then
                stamp=ns.EarliestEncounterTime(stamp,read(time))
            end
            entry.firstEncounteredAt,credit.firstEncounteredAt=stamp,stamp
            firstEncounterHistory[id]=stamp
            if not entry.personalEncountered then entry.personalEncountered = true; self:Touch() end
            if not credit.discovered and observation and number(observation.level) then
                credit.discovered, credit.initial = true, true
                discovered = true
                self:Touch()
            end
        end
        if not wasNamed and self:GetCreatureName(id) and restoreObservations then restoreObservations(self, id) end
        return entry, discovered, existed
    end
    function journal:ExistingUnitEntry(unit)
        local ok,id=pcall(identify,unit)
        if ok and number(id) and self.entries[id] then return id end
    end
    function journal:MatchesModelUnit(unit, id)
        if unit ~= "target" and unit ~= "mouseover" then return false end
        local ok, candidate = pcall(identify, unit)
        return ok and number(candidate) and candidate == id
    end
    function journal:ObserveTameability(unit)
        if unit~="target" and unit~="mouseover" then return end
        local id=identify(unit)
        local entry=id and self.entries[id]
        if not entry or not self:GetCreatureName(id) then return end
        -- No family/type inference: only the game's explicit Beast Lore text.
        -- Until localized strings are verified, other locales remain unknown.
        local locale=read(GetLocale)
        if locale~="enUS" and locale~="enGB" then return end
        if not C_TooltipInfo or type(C_TooltipInfo.GetUnit)~="function" then return end
        local status=read(function()
            local data=C_TooltipInfo.GetUnit(unit)
            if not public(data) or type(data)~="table" or not public(data.lines) or type(data.lines)~="table" then return end
            local result
            for _,line in ipairs(data.lines) do
                if public(line) and type(line)=="table" then
                    local text=line.leftText
                    if str(text) then
                        text=text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):match("^%s*(.-)%s*$")
                        local value
                        if text=="Tameable" then value=true elseif text=="Cannot be Tamed" then value=false end
                        if value~=nil then
                            if result~=nil and result~=value then return end
                            result=value
                        end
                    end
                end
            end
            return result
        end)
        if type(status)=="boolean" and entry.tameable~=status then
            entry.tameable=status
            entry.tameabilitySource="gameTooltip"
            self:Touch()
        end
    end
    local locationCapture=setmetatable({}, {__mode="k"})
    local function prototypeObservation(self,entry,unit,guid,observation)
        local L=ns.CreatureLocations
        if not L or not L.prototypeEnabled then return end
        local at=now()
        if not at then return end
        local state=locationCapture[entry]
        if state and at>=state.at and at-state.at<1 then return end
        state=state or {};locationCapture[entry]=state;state.at=at
        -- Location capture has its own cadence. Ordinary creature/combat scans
        -- continue, but do no range or border work for stationary captures.
        local candidate=L.Observation()
        if not candidate then return end
        local last=state.last
        if last and last.mapID==candidate.mapID then
            if not candidate.width or not candidate.height then return end
            local dx=(candidate.point.x-last.point.x)*candidate.width/10000
            local dy=(candidate.point.y-last.point.y)*candidate.height/10000
            if dx*dx+dy*dy<100 then return end
        end
        local _,sample=L.CheckObservation(unit,guid)
        if not sample then return end
        state.last=sample
        observation.locationQualified=true
        local zone=sample.zoneName
        entry.locations=entry.locations or {}
        local changed=not entry.locations[zone]
        observation.locationZoneAdded=changed
        entry.locations[zone]=true
        if entry.lockedBasic then
            entry.lockedBasic.locations=entry.lockedBasic.locations or {}
            if not entry.lockedBasic.locations[zone] then changed=true end
            entry.lockedBasic.locations[zone]=true
        end
        -- Cyan marks still describe where the observer stood. An outer-zone
        -- guard supplies no evidence about which named subzone the NPC occupies.
        local p=sample.point
        local saved=entry.observationLocations and entry.observationLocations[sample.mapID]
        local old=saved and saved.points[1+p.x*10001+p.y]
        if not old then
            local recorded=L.Record(entry,sample,"observations")
            saved=entry.observationLocations and entry.observationLocations[sample.mapID]
            local stored=saved and saved.points[1+p.x*10001+p.y]
            if recorded and stored then
                changed=true
                observation.locationAdded=not old
                -- Transient diagnostics, separate from SavedVariables. Keep the
                -- last actual write visible through subsequent unchanged scans.
                self.prototypeLocationStats=self.prototypeLocationStats or {added=0,refreshed=0}
                local stats=self.prototypeLocationStats
                local action=old and "refreshed" or "added"
                stats[action]=stats[action]+1
                local total=0;for _ in pairs(saved.points) do total=total+1 end
                stats.last={action=action,creatureID=entry.id,mapID=sample.mapID,x=p.x,y=p.y,points=total}
            end
        end
        observation.location=zone
        if changed then self:Touch() end
        return zone
    end
    function journal:Observe(unit, explicit, sourceGUID)
        if ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("bestiary") then return end
        self:UpdateDeletedSelections()
        local id, _, affiliation, questObjective = identify(unit, explicit, sourceGUID)
        if not id or deletedSelections[id] then return end
        -- Match Blizzard's target-frame level/skull decision. Never fall back
        -- to the raw level when the effective value is hidden or unknown.
        local levelAPI = type(UnitEffectiveLevel)=="function" and UnitEffectiveLevel or UnitLevel
        local category, level = read(UnitCreatureType, unit), read(levelAPI, unit)
        local observation = {
            category = clean(category, 100),
            level = number(level) and level > 0 and level or nil,
        }
        local liveGUID = read(UnitGUID, unit)
        if sourceGUID and liveGUID ~= sourceGUID then return end
        if str(liveGUID) and read(UnitIsDead, unit) == false then
            observeInstance(id, liveGUID, now())
            local observed = killInstances[liveGUID]
            if observed and read(UnitAffectingCombat, unit) ~= true then
                clearTerminal(liveGUID, observed)
            end
        end
        if self.entries[id] and self.entries[id].confirmed and self:GetCreatureName(id) then
            local entry=self.entries[id]
            local wasPersonal=entry.personalEncountered
            -- A locked skull placeholder can acquire its first readable level;
            -- an already observed, locked range remains frozen.
            if not number(entry.levelMin) and number(level) then
                entry.levelMin,entry.levelMax=level,level
                if entry.lockedBasic and not number(entry.lockedBasic.levelMin) then
                    entry.lockedBasic.levelMin,entry.lockedBasic.levelMax=level,level
                end
                self:Touch()
            end
            self:ObserveTameability(unit)
            local _,discovered,existed=self:Ensure(id, false, nil, observation)
            observation.entryAnnouncement=not wasPersonal
            local zone=prototypeObservation(self,entry,unit,liveGUID,observation)
            recordDiscovery(self, self.entries[id], level, zone, observation)
            if not wasPersonal and onEntryAdded then onEntryAdded(entry,discovered,observation,creditFor(id).discovered,existed) end
            return id
        end
        local name = creatureName(read(UnitName, unit))
        if not name then return end
        if sourceGUID and read(UnitGUID, unit) ~= sourceGUID then return end
        local wasNamed = self.entries[id] and creatureName(self.entries[id].name)
        local wasPersonal = self.entries[id] and self.entries[id].personalEncountered
        local unclassified = not self.entries[id] or self.entries[id].category == "Unclassified"
        local entry, discovered, existed = self:Ensure(id, false, name, observation)
        if not entry then return end
        self:MarkFactionAffiliation(id, affiliation, questObjective)
        observation.entryAnnouncement=not wasNamed or not wasPersonal
        self:ObserveTameability(unit)
        local zone=prototypeObservation(self,entry,unit,liveGUID,observation)
        recordDiscovery(self, entry, level, zone, observation)
        if entry.confirmed then return id end
        local classification = read(UnitClassification, unit)
        local changed = entry.name ~= name
        entry.name = name
        if str(category) and category ~= entry.category then entry.category = category; changed = true end
        local rank = rankLabels[classification]
        if rank and (not entry.rank or rankPriority[rank] > (rankPriority[entry.rank] or 0)) then
            entry.rank = rank
            changed = true
        end
        entry.locations = type(entry.locations) == "table" and entry.locations or {}
        entry.offenses = type(entry.offenses) == "table" and entry.offenses or {}
        entry.resistances = type(entry.resistances) == "table" and entry.resistances or {}
        entry.immunities = type(entry.immunities) == "table" and entry.immunities or {}
        entry.behaviours = type(entry.behaviours) == "table" and entry.behaviours or {}
        entry.kills = tonumber(entry.kills) or 0
        if number(level) then
            if not entry.levelMin or level < entry.levelMin then entry.levelMin = level; changed = true end
            if not entry.levelMax or level > entry.levelMax then entry.levelMax = level; changed = true end
        end
        local guid = read(UnitGUID, unit)
        -- Sightings are transient display statistics, separate from durable
        -- discovery credit and kill replay protection. Bound instance identities
        -- and avoid allocating a new record on every target/mouseover poll.
        if str(guid) and #guid <= 128 and rememberSighting(guid, id) then
            entry.sightings = (entry.sightings or 0) + 1
            changed = true
        end
        -- Snapshot the complete first observation before locking. Do not relock
        -- existing critters after a manual unlock or a later option change.
        if unclassified and entry.category == "Critter" and self:GetLockNewCritters() then
            self:SetEntryConfirmed(id,true,true)
        end
        if (not wasNamed or not wasPersonal) and onEntryAdded then onEntryAdded(entry, discovered, observation, creditFor(id).discovered, existed) end
        if changed then self:Touch() end
        return id
    end
    local function typeImmunity(entry,name)
        if not entry or not entry.personalEncountered then return false end
        local category=entry.category
        if name=="Polymorph" then
            return str(category) and category~="Unclassified" and category~="Not specified"
                and category~="Other" and category~="Humanoid" and category~="Beast" and category~="Critter"
        end
        return category=="Mechanical" and (name=="Bleed" or name=="Fear")
    end
    function journal:GetShowExpectedImmunities() return db.showExpectedImmunities==true end
    function journal:SetShowExpectedImmunities(enabled)
        db.showExpectedImmunities=enabled==true;self:Touch()
    end
    function journal:GetExpectedImmunities(id)
        local entry=self.entries[id];local result={}
        if not self:GetShowExpectedImmunities() then return result end
        for _,name in ipairs({"Bleed","Fear","Polymorph"}) do
            if typeImmunity(entry,name) and not (entry.immunities and entry.immunities[name])
                and not (entry.ignoredTypeImmunities and entry.ignoredTypeImmunities[name]) then result[name]=true end
        end
        return result
    end
    local function setSchoolObservation(self, id, field, school, enabled)
        local entry = self.entries[id]
        local allowed=magicSchools[school] or (field=="immunities" and ns.BestiaryImmunityEffectNames[school])
        if not entry or entry.confirmed or not allowed then return false end
        entry[field] = type(entry[field]) == "table" and entry[field] or {}
        local value = enabled == true and true or nil
        if value and self.ResolveRumours then
            local kinds={offenses="offense",resistances="resistance",immunities="immunity"}
            self:ResolveRumours(id,{kind=kinds[field],value=school})
        end
        if entry[field][school] == value then return true end
        entry[field][school] = value
        self:Touch()
        return true
    end
    function journal:SetResistance(id, school, enabled)
        return setSchoolObservation(self, id, "resistances", school, enabled)
    end
    function journal:SetImmunity(id, school, enabled)
        local entry=self.entries[id]
        if not entry or entry.confirmed then return false end
        local expected=typeImmunity(entry,school)
        if not setSchoolObservation(self,id,"immunities",school,enabled) then return false end
        if expected then
            entry.ignoredTypeImmunities=entry.ignoredTypeImmunities or {}
            local ignored=enabled~=true and true or nil
            if entry.ignoredTypeImmunities[school]~=ignored then
                entry.ignoredTypeImmunities[school]=ignored;self:Touch()
            end
        end
        return true
    end
    function journal:SetOffense(id, school, enabled)
        return setSchoolObservation(self, id, "offenses", school, enabled)
    end
    function journal:SetBehaviour(id, name, enabled)
        local entry = self.entries[id]
        if not entry or entry.confirmed or not behaviourNames[name] then return false end
        entry.behaviours = type(entry.behaviours) == "table" and entry.behaviours or {}
        entry.behaviourSources=entry.behaviourSources or {}
        entry.ignoredBehaviours=entry.ignoredBehaviours or {}
        local value = enabled == true and true or nil
        if value and self.ResolveRumours then self:ResolveRumours(id,{kind="behaviour",value=name}) end
        local changed=entry.behaviours[name]~=value
            or entry.ignoredBehaviours[name]~=(not value or nil)
        entry.behaviours[name] = value
        -- The checkbox changes the current mark, not its observation history.
        -- Retain automatic provenance while unchecked and after rechecking.
        entry.ignoredBehaviours[name]=not value or nil
        if changed then self:Touch() end
        return true
    end
    function journal:RecordAutomaticBehaviour(id,name,source,identity,spellID)
        local entry=self.entries[id]
        local sourceLabel=source=="monsterEmote" and "monster emote"
            or source=="observedSpell" and number(spellID) and ("spell ID "..spellID)
        if not entry or not entry.personalEncountered or not behaviourNames[name] or not sourceLabel then return false end
        local creature=self:GetCreatureName(id)
        if not creature then return false end
        entry.behaviours=entry.behaviours or {}
        entry.behaviourSources=entry.behaviourSources or {}
        -- A spell and its emote can arrive in either order for the same trait.
        if entry.behaviours[name] and entry.behaviourSources[name] then return false end
        entry.behaviours[name]=true;entry.behaviourSources[name]=source
        if entry.ignoredBehaviours then entry.ignoredBehaviours[name]=nil end
        if self.ResolveRumours then self:ResolveRumours(id,{kind="behaviour",value=name}) end
        self:Touch();self:TrackStableContent(id)
        behaviourDiagnostics.recorded=behaviourDiagnostics.recorded+1
        behaviourDiagnostics.lastMatched="Recorded "..name.." using "..(spellID and sourceLabel or identity or sourceLabel).."."
        local message, template
        if source=="monsterEmote" then
            message, template = ns.EventText("Automatically recorded: %s |cff80d0ff[A]|r — %s (%s)",name,creature,{tr="monster emote",text="monster emote"})
        else
            message, template = ns.EventText("Automatically recorded: %s |cff80d0ff[A]|r — %s (%s %s)",name,creature,{tr="spell ID",text="spell ID"},spellID)
        end
        self:RecordAutomaticEvent(message,
            {kind="behaviour",creatureID=id,behaviour=name,source=source,identity=identity,spellID=spellID},template)
        return true
    end
    function journal:ObserveDisposition(unit,id,guid)
        if creatureID(guid)~=id then return false end
        local reaction=read(UnitReaction,unit,"player")
        if not number(reaction) or reaction>4 or read(UnitGUID,unit)~=guid then return false end
        local entry=self.entries[id]
        if not entry or not entry.personalEncountered then return false end
        local disposition=reaction==4 and "Neutral" or "Hostile"
        if entry.disposition==disposition then return false end
        entry.disposition=disposition
        -- Basic client facts update quietly, even when manual editing is locked.
        self:Touch();self:TrackStableContent(id)
        return true
    end
    local territoryTypes={friendly=true,hostile=true,contested=true,sanctuary=true,arena=true,combat=true,none=true}
    local function playerFaction()
        local faction=read(UnitFactionGroup,"player")
        if faction=="Alliance" or faction=="Horde" or faction=="Neutral" then return faction end
    end
    function journal:ObserveZoneTerritory()
        local zone=currentZone()
        local faction=playerFaction()
        local api=C_PvP and C_PvP.GetZonePVPInfo or GetZonePVPInfo
        if not zone or not faction or type(api)~="function" then return false end
        local ok,kind,subzone=pcall(api)
        if not ok or not public(kind) or not public(subzone) or subzone~=false then return false end
        if kind=="" then kind="none" end
        if not str(kind) or not territoryTypes[kind] then return false end
        -- Do not give a whole zone the colour of a temporary subzone override.
        if zone~=currentZone() then return false end
        local zones=trackingDB.bestiary.zoneTerritories or {}
        if not zones[zone] then
            local count=0;for _ in pairs(zones) do count=count+1 end
            if count>=1024 then return false end
            zones[zone]={}
        end
        if zones[zone][faction]==kind then return false end
        zones[zone][faction]=kind;trackingDB.bestiary.zoneTerritories=zones
        self:Touch()
        return true
    end
    function journal:GetLocationTerritory(zone)
        local faction=playerFaction()
        local zones=trackingDB.bestiary.zoneTerritories
        return faction and zones and zones[zone] and zones[zone][faction]
    end
    function journal:RecordMonsterEmote(message, sender, guid)
        behaviourDiagnostics.events=behaviourDiagnostics.events+1
        local matched=false
        local function skip(reason)
            behaviourDiagnostics.last=reason
            if matched then behaviourDiagnostics.lastMatched=reason end
            return false,reason
        end
        -- Readability checks must precede comparison, trimming or formatting.
        if not public(message) then return skip("Emote text is restricted.") end
        if not str(message) then return skip("Emote text is missing.") end
        if not public(sender) then return skip("Emote sender is restricted.") end
        if not str(sender) then return skip("Emote sender is missing.") end
        local behaviour=monsterEmoteBehaviour(message,sender)
        if not behaviour then return skip("Not a supported behaviour emote.") end
        matched=true;behaviourDiagnostics.matched=behaviourDiagnostics.matched+1
        if not public(guid) then return skip("Emote GUID is restricted.") end
        local id,identity=creatureID(guid),"event GUID"
        if guid==nil or guid=="" then
            -- Some monster-emote payloads omit the GUID. Bind the server's
            -- readable sender to a currently watched, readable creature, never
            -- to an arbitrary historical name match. Conflicting IDs fail closed.
            identity="watched creature"
            for _,unit in ipairs({"target","mouseover"}) do
                local candidate=identify(unit)
                if candidate and read(UnitName,unit)==sender and creatureID(read(UnitGUID,unit))==candidate then
                    if id and id~=candidate then return skip("Emote sender matches multiple watched creature IDs.") end
                    id=candidate
                end
            end
            if not id then return skip("Emote GUID missing; no matching readable watched creature.") end
            for otherID,other in pairs(self.entries) do
                if otherID~=id and other.personalEncountered and creatureName(other.name)==sender then
                    return skip("Emote sender has ambiguous personal creature IDs.")
                end
            end
        elseif not id then return skip("Emote GUID is not a valid creature GUID.") end
        local entry=self.entries[id]
        if not entry or not entry.personalEncountered then return skip("Emote speaker has no personal entry.") end
        if sender~=creatureName(entry.name) then return skip("Emote sender does not match the creature entry.") end
        if not self:RecordAutomaticBehaviour(id,behaviour,"monsterEmote",identity) then
            return skip("Emote behaviour is already recorded.")
        end
        behaviourDiagnostics.last=behaviourDiagnostics.lastMatched
        return true,behaviourDiagnostics.last
    end
    function journal:ReportBehaviours(say)
        say("Automatic behaviours: "..behaviourDiagnostics.events.." monster emotes; "..behaviourDiagnostics.matched
            .." readable behaviour messages; "..behaviourDiagnostics.recorded.." behaviours added this session.")
        say("Last monster emote: "..behaviourDiagnostics.last)
        say("Last readable behaviour: "..behaviourDiagnostics.lastMatched)
    end
    function journal:IsSkull(id)
        local entry=self.entries[id]
        local basic=entry and (self.GetBasicInfo and self:GetBasicInfo(id) or entry)
        return entry~=nil and entry.personalEncountered==true and not number(basic.levelMin)
    end
    local function getInstance(guid, at)
        if not at or not creatureID(guid) then return end
        pruneInstances(at)
        return killInstances[guid]
    end
    local function startPending(observed, at)
        -- Repeated scans/events never extend an ambiguous death indefinitely.
        observed.deadline = observed.deadline or (at + pendingSeconds)
    end
    local function sampleEligibility(observed, unit, guid)
        if read(UnitGUID, unit) ~= guid then return end
        local exists, controlled = read(UnitExists, unit), read(UnitPlayerControlled, unit)
        local denied = read(UnitIsTapDenied, unit)
        if read(UnitGUID, unit) ~= guid then return end
        if controlled == true or denied == true then
            observed.rejected, observed.eligible = true, nil
        elseif exists == true and controlled == false and denied == false then
            observed.eligible = true
        end
        -- Missing/error/secret values leave eligibility unknown. This is sampled
        -- only at kill/death time, never from an ordinary unclaimed living mob.
        -- Tag eligibility decides credit, regardless of the finishing attacker,
        -- group/raid loot distribution, XP, or whether loot actually dropped.
    end
    local function completeKill(self, guid, observed)
        if observed.rejected then return decision(guid, "rejected: tap denied or player-controlled") end
        if not observed.dead then return decision(guid, "pending: death not readable yet") end
        if observed.eligible ~= true then return decision(guid, "pending: eligibility unknown") end
        local id, entry = observed.id, self.entries[observed.id]
        if not entry then return decision(guid, "rejected: entry removed") end
        local credit = creditFor(id)
        if killedGUIDs[guid] then return decision(guid, "duplicate") end
        for _, previous in ipairs(credit.killGUIDs) do
            if previous == guid then return decision(guid, "duplicate") end
        end
        -- Consume evidence before callbacks; failed/early attempts consume none.
        killInstances[guid] = nil
        killedGUIDs[guid] = true
        recentKills[#recentKills + 1] = guid
        if #recentKills > recentLimit then killedGUIDs[table.remove(recentKills, 1)] = nil end
        credit.killGUIDs[#credit.killGUIDs + 1] = guid
        if #credit.killGUIDs > 16 then table.remove(credit.killGUIDs, 1) end
        self:Ensure(id)
        entry.kills = math.max(0, tonumber(entry.kills) or 0) + 1
        self:TrackStableContent(id)
        if not entry.confirmed then
            entry.unchangedKills=self:GetAutoLockEnabled() and ((entry.unchangedKills or 0)+1) or 0
            if entry.unchangedKills>=self:GetAutoLockKills() then
                self:SetEntryConfirmed(id,true,true)
                local message, template = ns.EventText("Auto-locked: %s after %s kills without changes.",self:GetCreatureName(id) or "Creature",entry.unchangedKills)
                self:RecordEvent(message,{kind="autoLock",creatureID=id},template)
            end
        end
        self:Touch()
        local points, star = self:GetKillReward(id)
        local newlyEarned = math.max(0, points - credit.killPoints)
        credit.killPoints = math.max(credit.killPoints, points)
        award(self, entry, newlyEarned, star == "crown" and "gold crown" or (star and star .. " star" or "first kill"))
        return decision(guid, "accepted", newlyEarned)
    end
    function journal:ClearKillEvidence()
        killInstances = {}
    end
    function journal:RecordPartyKill(_attackerGUID, victimGUID)
        local at = now()
        if not creatureID(victimGUID) then return false end
        if killedGUIDs[victimGUID] then return decision(victimGUID, "duplicate") end
        local observed = getInstance(victimGUID, at)
        if not observed then return decision(victimGUID, "rejected: no recent living observation") end
        startPending(observed, at)
        -- Optional early eligibility sample if this event arrives before the
        -- target clears. Pet kills need not emit it; death + tag eligibility
        -- also completes through RecordUnitDeath/RecordKill without an attacker.
        -- Query only watched tokens that STILL identify this event's victim.
        -- Eligibility is sampled only with a kill/death notification or corpse,
        -- never cached from ordinary living observations before either event.
        for _, unit in ipairs({ "target", "mouseover" }) do
            sampleEligibility(observed, unit, victimGUID)
        end
        return completeKill(self, victimGUID, observed)
    end
    function journal:RecordUnitDeath(guid)
        if not creatureID(guid) then return false end
        if killedGUIDs[guid] then return decision(guid, "duplicate") end
        local at = now()
        local observed = getInstance(guid, at)
        if not observed then return false end
        observed.dead = true
        startPending(observed, at)
        for _, unit in ipairs({ "target", "mouseover" }) do
            sampleEligibility(observed, unit, guid)
        end
        return completeKill(self, guid, observed)
    end
    function journal:RecordKill(unit)
        if ns.KillDiagnostics and ns.KillDiagnostics.enabled then ns.KillDiagnostics:Sample(unit, self) end
        local guid, at = read(UnitGUID, unit), now()
        if not creatureID(guid) then return false end
        if killedGUIDs[guid] then return decision(guid, "duplicate") end
        local observed = getInstance(guid, at)
        if not observed then return false end
        local dead = read(UnitIsDead, unit)
        if read(UnitGUID, unit) ~= guid then return false end
        if dead == false then
            -- A reset/evade or living reappearance invalidates terminal evidence.
            -- Ordinary live tap/threat/combat observations never authorize kills.
            if read(UnitAffectingCombat, unit) ~= true then
                clearTerminal(guid, observed)
            end
            return false
        end
        if dead ~= true then return false end
        observed.dead = true
        startPending(observed, at)
        sampleEligibility(observed, unit, guid)
        return completeKill(self, guid, observed)
    end
    function journal:ObserveEncounter(id, name)
        if not number(id) or not creatureName(name) then return false end
        local wasNamed = self:GetCreatureName(id)
        local wasPersonal = self.entries[id] and self.entries[id].personalEncountered
        local entry, discovered, existed = self:Ensure(id, false, name)
        if not entry or (wasNamed and wasPersonal) then return false end
        if onEntryAdded then onEntryAdded(entry, discovered, nil, creditFor(id).discovered, existed) end
        return true
    end
    function journal:Offer(id, name, origin, spellID, observedCreatureName)
        name = clean(name, 100)
        if not name or name:lower() == "attack" then return end
        local wasNamed = self:GetCreatureName(id)
        local entry, discovered, existed = self:Ensure(id, false, observedCreatureName)
        if not entry or entry.confirmed then return end
        local knownByID = false
        if number(spellID) then
            name = ns.ObservedAbilityKey(entry.abilities, name, spellID)
            for _, ability in pairs(entry.abilities) do
                if ability.spellID == spellID then knownByID = true; break end
            end
        end
        if entry.ignoredAbilities and entry.ignoredAbilities[name] then return end
        -- Rejected observations stay rejected, and a cast cannot duplicate an
        -- existing buff/manual record with the same ID under a different name.
        if not knownByID and not entry.abilities[name] then
            entry.abilities[name] = { state = "pending", origin = origin or "Observed", spellID = number(spellID) and spellID or nil }
            self:Touch()
        elseif not knownByID and number(spellID) and not entry.abilities[name].spellID then
            entry.abilities[name].spellID = spellID
            self:Touch()
        end
        if not wasNamed and onEntryAdded then onEntryAdded(entry, discovered, nil, creditFor(id).discovered, existed) end
        return true
    end
    function journal:SetEntryConfirmed(id, confirmed, automatic)
        local entry = self.entries[id]
        if not entry then return false end
        if confirmed==true and not entry.confirmed and self.GetBasicInfo then
            entry.lockedBasic = self:GetBasicInfo(id)
        elseif confirmed~=true then
            entry.lockedBasic=nil;entry.unchangedKills=0
            entry.autoLockResetReason="manually unlocked"
        end
        entry.confirmed = confirmed == true
        entry.autoLocked = entry.confirmed and automatic == true
        self:Touch()
        return true
    end
    function journal:SetAbility(id, name, state)
        local entry = self.entries[id]
        if not entry or entry.confirmed or not entry.abilities[name] then return false end
        if state ~= "confirmed" and state ~= "rejected" and state ~= "pending" then return false end
        entry.abilities[name].state = state
        if state=="confirmed" and self.AcknowledgeDetectedAbility then self:AcknowledgeDetectedAbility(id,entry.abilities[name].spellID) end
        if state=="confirmed" and self.ResolveRumours then
            self:ResolveRumours(id,{kind="ability",value=name,spellID=entry.abilities[name].spellID})
        end
        self:Touch()
        return true
    end
    function journal:SetAbilityTooltip(id, name, enabled)
        local entry = self.entries[id]
        if not entry or not entry.abilities[name] then return false end
        entry.abilities[name].showInTooltip = enabled == true
        self:Touch()
        return true
    end
    function journal:RemoveAbility(id, name)
        local entry = self.entries[id]
        if not entry or entry.confirmed or not entry.abilities[name] then return false end
        entry.abilities[name] = nil
        entry.ignoredAbilities = entry.ignoredAbilities or {}
        entry.ignoredAbilities[name] = true
        self:Touch()
        return true
    end
    function journal:GetIDNotes(id)
        local entry = self.entries[id]
        if not entry then return end
        return entry.idNotes or { spells = {}, text = "" }
    end
    function journal:AddNoteSpell(id, reference)
        local entry = self.entries[id]
        if not entry then return false, Tr("Select a creature in the Bestiary first.") end
        local spellID = str(reference) and tonumber(reference:match("^%s*(%d+)%s*$"))
        if not number(spellID) or spellID > 2147483647 then return false, Tr("Enter a positive numeric spell ID.") end
        local log = self:GetIDNotes(id)
        for _, existing in ipairs(log.spells) do
            if existing == spellID then return false, Tr("That spell ID is already recorded.") end
        end
        if #log.spells >= 10 then return false, Tr("Ten abilities recorded. Remove a row to add another.") end
        log.spells[#log.spells + 1] = spellID
        entry.idNotes = log
        self:Touch()
        return true
    end
    function journal:RemoveNoteSpell(id, spellID)
        local log = self:GetIDNotes(id)
        if not log then return false end
        for index, existing in ipairs(log.spells) do
            if existing == spellID then table.remove(log.spells, index); self:Touch(); return true end
        end
        return false
    end
    function journal:SetCreatureNotes(id, text)
        local entry = self.entries[id]
        if not entry or not public(text) or type(text) ~= "string" then return false end
        -- Literal manual notes; preserve line breaks but not embedded UI markup.
        text = text:gsub("|", ""):gsub("%c", function(character)
            return (character == "\n" or character == "\t") and character or ""
        end)
        local characters = 0
        for position in text:gmatch("()[^\128-\191]") do
            characters = characters + 1
            if characters > 400 then text = text:sub(1, position - 1); break end
        end
        local log = self:GetIDNotes(id)
        if log.text == text then return true end
        log.text = text; entry.idNotes = log; self:Touch()
        return true
    end
    local function explicitSpellID(identifier)
        return tonumber(identifier:match("^(%d+)$")) or tonumber(identifier:match("|Hspell:(%d+)[:|]"))
    end
    function journal:ResolveSpell(reference)
        if not str(reference) or not reference:match("%S") then return end
        local identifier = reference:match("^%s*(.-)%s*$")
        local combat = read(InCombatLockdown)
        if combat ~= false then return nil, nil, Tr("Spell linking is available outside combat.") end
        local spellID = explicitSpellID(identifier)
        if not number(spellID) and C_Spell then
            spellID=read(C_Spell.GetSpellIDForSpellIdentifier, identifier)
        end
        if not number(spellID) and C_Spell then
            local link=read(C_Spell.GetSpellLink, identifier)
            if str(link) then spellID=tonumber(link:match("|Hspell:(%d+)[:|]")) end
        end
        if not number(spellID) and C_Spell then
            local info=read(C_Spell.GetSpellInfo, identifier)
            if type(info)=="table" and number(info.spellID) then spellID=info.spellID end
        end
        if not number(spellID) then return nil, nil, string.format(Tr("No readable exact match for '%s'. Use its localized in-game name, an ID, or a spell link."), identifier) end
        local name = C_Spell and read(C_Spell.GetSpellName, spellID)
        if not str(name) then return nil, nil, Tr("That spell is not readable/cached. Try again, or save the name without a link.") end
        return spellID, name
    end
    -- Name lookup by identifier can return only one spell, or none for an
    -- unlearned ability. Check localized names by ID in small batches while
    -- the editor is open. Keep only this query's matches in memory.
    function journal:SearchSpellNames(reference)
        if not str(reference) then return end
        local query = reference:match("^%s*(.-)%s*$")
        if query == "" or explicitSpellID(query) then return end
        if read(InCombatLockdown) ~= false then return nil, Tr("Spell linking is available outside combat.") end
        if not C_Spell or type(C_Spell.GetSpellName) ~= "function" then return nil, Tr("Spell names are unavailable.") end
        local lower = strlower or string.lower
        local needle = lower(query)
        local matches = {}
        local function consider(id, name)
            if not str(name) then return end
            local key = lower(name)
            if key:find(needle, 1, true) then
                matches[#matches+1] = {id=id, name=name, key=key}
            end
        end
        -- A direct client match can also cover a spell added after the catalog build.
        local directID, directName = self:ResolveSpell(query)
        if directID then consider(directID, directName) end
        local ranges = ns.BestiarySpellIDRanges:gmatch("(%d+)%-?(%d*)")
        local id, last = 1, 0
        return function()
            if read(InCombatLockdown) ~= false then return nil, Tr("Spell linking is available outside combat.") end
            for i=1,512 do
                if id > last then
                    local first, finish = ranges()
                    if not first then
                        table.sort(matches, function(a,b)
                            if a.key == b.key then return a.id < b.id end
                            if a.key == needle then return true end
                            if b.key == needle then return false end
                            return a.key < b.key
                        end)
                        return matches
                    end
                    id = tonumber(first)
                    last = tonumber(finish) or id
                end
                if id ~= directID then consider(id, read(C_Spell.GetSpellName, id)) end
                id = id + 1
            end
        end
    end
    function journal:ResolveAbility(id, name)
        local entry = self.entries[id]
        local ability = entry and entry.abilities[name]
        if not ability then return false, Tr("Select a recorded ability first.") end
        if entry.confirmed then return false, Tr("Unlock this creature before changing its abilities.") end
        local reference = number(ability.spellID) and tostring(ability.spellID) or name
        local spellID, linkedName, errorMessage = self:ResolveSpell(reference)
        if errorMessage then return false, errorMessage end
        if not spellID then return false, Tr("No exact readable spell match. Use Edit to enter an ID or spell link.") end
        linkedName = clean(linkedName, 100)
        if not linkedName then return false, Tr("The resolved spell name is unavailable.") end
        if name == ns.ObservedAbilityKey(entry.abilities, linkedName, spellID, true) then linkedName = name end
        local existing = entry.abilities[linkedName]
        local note, effects = ability.note, {}
        for effect, enabled in pairs(ability.effects or {}) do effects[effect] = enabled end
        if existing and existing ~= ability then
            if number(existing.spellID) and existing.spellID ~= spellID then
                return false, string.format(Tr("Another ability named %s has a different spell ID. Use Edit to review it."), linkedName)
            end
            if str(existing.note) and existing.note ~= note then
                note = str(note) and (note .. "\n" .. existing.note) or existing.note
                if #note > 300 then return false, Tr("Combining these abilities would exceed the note limit. Use Edit to review their notes.") end
            end
            for effect, enabled in pairs(existing.effects or {}) do if enabled then effects[effect] = true end end
        end
        -- The recorded ID is authoritative. Keep the canonical spelling and
        -- suppress the old observation name so rescans/reloads cannot revive it.
        if linkedName ~= name then
            entry.abilities[name] = nil
            entry.ignoredAbilities = entry.ignoredAbilities or {}
            entry.ignoredAbilities[name] = true
        end
        if entry.ignoredAbilities then entry.ignoredAbilities[linkedName] = nil end
        ability.note, ability.effects, ability.origin = note, effects, "Your note"
        ability.spellID = spellID
        if existing and existing.playerLossOfControl then ability.playerLossOfControl = true end
        if existing and existing.showInTooltip == false then ability.showInTooltip = false end
        entry.abilities[linkedName] = ability
        self:SetAbility(id, linkedName, "confirmed")
        if self.AcknowledgeDetectedAbility then self:AcknowledgeDetectedAbility(id,spellID) end
        return true, string.format(Tr("Ability confirmed: %s (ID %s)."), linkedName, spellID)
    end
    function journal:AddManual(id, name, note, reference, effects)
        local entry = self.entries[id]
        if entry and entry.confirmed then return false, Tr("Unlock this creature before changing its abilities.") end
        name = clean(name, 100)
        local spellID, linkedName, errorMessage = self:ResolveSpell(reference)
        if errorMessage then return false, errorMessage end
        if linkedName then
            local key = ns.ObservedAbilityKey(entry and entry.abilities or {}, linkedName, spellID)
            if entry then
                for knownName, known in pairs(entry.abilities) do
                    if known.spellID == spellID and (not name or name == knownName or name:lower() == linkedName:lower()) then
                        key = knownName
                        break
                    end
                end
            end
            if name and name:lower() ~= linkedName:lower() and name ~= key then
                return false, string.format(Tr("The link is for %s. Use that name or remove the link."), linkedName)
            end
            name = key
        end
        if not entry or not name then return false, Tr("Select a seen creature and enter an ability name (up to 100 characters).") end
        local cleaned = clean(note, 300)
        if str(note) and not cleaned and note:match("%S") then return false, Tr("Keep the effect note under 300 characters.") end
        if entry.ignoredAbilities then entry.ignoredAbilities[name] = nil end
        local savedEffects={}
        if type(effects)=="table" then
            for effect,enabled in pairs(effects) do
                local valid=clean(effect,60)
                if enabled==true and valid then savedEffects[valid]=true end
            end
        end
        local previous = entry.abilities[name]
        local playerLossOfControl = previous and previous.spellID == spellID and previous.playerLossOfControl or nil
        entry.abilities[name] = { state = "confirmed", origin = "Your note", note = cleaned, effects = savedEffects, spellID = spellID,
            playerLossOfControl = playerLossOfControl }
        if previous and previous.spellID==spellID and previous.showInTooltip==false then entry.abilities[name].showInTooltip=false end
        if self.ResolveRumours then self:ResolveRumours(id,{kind="ability",value=name,spellID=spellID}) end
        self:Touch()
        if self.AcknowledgeDetectedAbility then self:AcknowledgeDetectedAbility(id,spellID) end
        return true
    end
    function journal:AddDamage(id, level, low, high, playerLevel)
        local entry = self.entries[id]
        if entry and entry.confirmed then return false, Tr("Unlock this creature before recording damage.") end
        level, low, high = tonumber(level), tonumber(low), tonumber(high)
        playerLevel = playerLevel == nil and level or tonumber(playerLevel)
        if not entry or not number(level) or not number(playerLevel) or not number(low) or not number(high) or low > high then
            return false, Tr("Enter positive whole-number player and creature levels and a valid minimum/maximum hit range.")
        end
        if not entry.levelMin or level < entry.levelMin or level > entry.levelMax then
            return false, Tr("That level is outside this creature's observed level range.")
        end
        local record = entry.damage[level]
        if not record then record = { notes = {} }; entry.damage[level] = record end
        record.notes = type(record.notes) == "table" and record.notes or {}
        if #record.notes == 0 and record.low and record.high and (record.reports or 0) > 0 then
            record.notes[1] = { low = record.low, high = record.high, legacy = true }
        end
        self:DamageNotes(id, level)
        record.notes[#record.notes + 1] = { low = low, high = high, playerLevel = playerLevel, creatureLevel = level }
        record.low, record.high, record.reports = nil, nil, #record.notes
        for _, note in ipairs(record.notes) do
            record.low = record.low and math.min(record.low, note.low) or note.low
            record.high = record.high and math.max(record.high, note.high) or note.high
        end
        self:Touch()
        return true, Tr("Saved your damage observation.")
    end
    function journal:DamageNotes(id, level)
        local entry = self.entries[id]
        local record = entry and entry.damage[level]
        if not record then return {} end
        record.notes = type(record.notes) == "table" and record.notes or {}
        if #record.notes == 0 and record.low and record.high and (record.reports or 0) > 0 then
            record.notes[1] = { low = record.low, high = record.high, legacy = true }
        end
        -- Records made before separate levels were supported were equal-level.
        for _, note in ipairs(record.notes) do
            note.playerLevel = note.playerLevel or level
            note.creatureLevel = note.creatureLevel or level
        end
        return record.notes
    end
    function journal:RemoveDamageNote(id, level, index)
        local entry = self.entries[id]
        if entry and entry.confirmed then return false end
        local record = entry and entry.damage[level]
        local notes = self:DamageNotes(id, level)
        if not record or not number(index) or not notes[index] then return false end
        table.remove(notes, index)
        if #notes == 0 then
            entry.damage[level] = nil
        else
            record.low, record.high, record.reports = nil, nil, #notes
            for _, note in ipairs(notes) do
                record.low = record.low and math.min(record.low, note.low) or note.low
                record.high = record.high and math.max(record.high, note.high) or note.high
            end
        end
        self:Touch()
        return true
    end
    function journal:ConfirmedNames(id)
        local entry, names = self.entries[id], {}
        if entry and self:GetCreatureName(id) then
            for name, ability in pairs(entry.abilities) do
            if ability.state == "confirmed" and ability.showInTooltip ~= false then names[#names + 1] = name end
            end
        end
        table.sort(names)
        return names
    end
    function journal:TooltipDefenses(id)
        local entry,resistances,immunities=self.entries[id],{},{}
        if entry and self:GetCreatureName(id) then
            -- Recorded marks only; type expectations and rumours are unverified.
            local resistant=type(entry.resistances)=="table" and entry.resistances or {}
            local immune=type(entry.immunities)=="table" and entry.immunities or {}
            for name in pairs(magicSchools) do
                if resistant[name]==true then resistances[#resistances+1]=name end
                if immune[name]==true then immunities[#immunities+1]=name end
            end
            for _,name in ipairs(ns.BestiaryImmunityEffects) do
                if immune[name]==true then immunities[#immunities+1]=name end
            end
        end
        table.sort(resistances)
        table.sort(immunities)
        return resistances,immunities
    end
    function journal:TooltipBehaviours(id)
        local entry,names=self.entries[id],{}
        if entry and self:GetCreatureName(id) and type(entry.behaviours)=="table" then
            -- Only checked, recognised behaviour marks. Disposition, tameability
            -- and unverified rumours are separate facts, never tooltip traits.
            for name in pairs(behaviourNames) do
                if entry.behaviours[name]==true then names[#names+1]=name end
            end
        end
        table.sort(names)
        return names
    end
    function journal:GetCategoryFilter(category)
        if category == "Unclassified" or category == "Not specified"
            or category == "Totem" or category == "Gas Cloud" then return "Other" end
        return category
    end
    function journal:IsAbilityEditorCollapsed()
        return db.abilityEditorCollapsed == true
    end
    function journal:SetAbilityEditorCollapsed(collapsed)
        db.abilityEditorCollapsed = collapsed == true
    end
    local sortFields={name=true,kills=true,maxLevel=true,minLevel=true,firstEncountered=true}
    function journal:GetListSort()
        local field=type(db.listSort)=="string" and sortFields[db.listSort] and db.listSort or "name"
        return field,db.listSortDescending==true
    end
    function journal:SetListSort(field,descending)
        if type(field)~="string" or not sortFields[field] then return false end
        db.listSort,db.listSortDescending=field,descending==true
        self:Touch()
        return true
    end
    function journal:GetLootSearchName(itemID)
        local name = read(C_Item and C_Item.GetItemInfo, itemID)
        if str(name) then return name:lower() end
    end
    function journal:List(category, query, reviewOnly, initial, locations, ranks, lootSearchName)
        local sortField,descending=self:GetListSort()
        query = (query or ""):lower()
        lootSearchName = lootSearchName or self.GetLootSearchName
        local locationFilterActive = type(locations) == "table" and next(locations) ~= nil
        local itemMatches = {}
        local function matchesLoot(loot)
            if not loot or not loot.items then return false end
            for itemID in pairs(loot.items) do
                if itemMatches[itemID] == nil then
                    local itemName = lootSearchName(self, itemID)
                    itemMatches[itemID] = itemName ~= nil and itemName:find(query, 1, true) ~= nil
                end
                if itemMatches[itemID] then return true end
            end
            return false
        end
        local rows = {}
        for id, entry in pairs(self.entries) do
            local name = self:GetCreatureName(id)
            -- Keep unresolved old records for later identification, without
            -- exposing placeholder pages or counting them as usable entries.
            if name and not self:IsFactionAffiliated(id) then
                local basic = self.GetBasicInfo and self:GetBasicInfo(id) or entry
                local review = not entry.confirmed
                for _, ability in pairs(entry.abilities) do if ability.state == "pending" then review = true end end
                local first = name:sub(1, 1):upper()
                local locationMatch = not locationFilterActive
                if locationFilterActive then
                    for location in pairs(basic.locations or {}) do
                        if locations[location] then locationMatch = true; break end
                    end
                end
                local categoryMatch = not category or self:GetCategoryFilter(basic.category) == category
                if categoryMatch and (not initial or first == initial)
                    and (not reviewOnly or review)
                    and (not ranks or not next(ranks) or ranks[entry.rank] == true)
                    and locationMatch
                    and (name:lower():find(query, 1, true) or basic.category:lower():find(query, 1, true)
                        or ns.Tr(basic.category):lower():find(query, 1, true)
                        or matchesLoot(entry.loot)) then
                    local sortValue=name:lower()
                    if sortField=="kills" then sortValue=entry.kills or 0
                    elseif sortField=="maxLevel" then sortValue=self:IsSkull(id) and math.huge or basic.levelMax
                    elseif sortField=="minLevel" then sortValue=basic.levelMin
                    elseif sortField=="firstEncountered" then sortValue=self:GetFirstEncounteredAt(id) end
                    rows[#rows + 1] = { id = id, name = name, review = review, sortValue=sortValue }
                end
            end
        end
        table.sort(rows, function(a,b)
            -- Skull entries sort above numeric maximum levels. Other missing
            -- values stay last in either direction. Ties are stable,
            -- using alphabetical names and then creature IDs.
            if a.sortValue~=b.sortValue then
                if a.sortValue==nil then return false end
                if b.sortValue==nil then return true end
                if descending then return a.sortValue>b.sortValue end
                return a.sortValue<b.sortValue
            end
            local left,right=a.name:lower(),b.name:lower()
            if left~=right then return left<right end
            return a.id<b.id
        end)
        return rows
    end
    function journal:Reset()
        if self.ClearBeastLoreCapture then self:ClearBeastLoreCapture() end
        trackingDB.bestiary = { entries = {}, creatures = {} }
        self.entries = trackingDB.bestiary.entries
        db.deletedBestiarySelections={};deletedSelections=db.deletedBestiarySelections
        initializePoints()
        initializeRecentKills()
        clearSightings()
        killInstances = {}
        if self.sharing then self.sharing:Reset() end
        if ns.UIScale then ns.UIScale:Initialize(db) end
        if ns.MinimapButton then ns.MinimapButton:ApplySettings() end
        if ns.RefreshWorldMapJournalButtons then ns.RefreshWorldMapJournalButtons() end
        self:Touch()
    end
    function journal:ResetDatabase()
        local personalBestiary, trackingKey, eventLog = db.bestiary, db.accountTrackingKey, self:GetEventLog()
        local savedBackups = db.bestiaryBackups
        local combatLog = db.combatLog
        local trackingActive = db.accountTrackingActive
        local trackingSections,sectionActive=db.accountTrackingSections,db.accountTrackingSectionsActive
        local trackingDefault=db.accountWideTracking
        local autoArchiveLore,loreOnlyOpenedPages=db.autoArchiveLore,db.loreOnlyOpenedPages
        local autoRecordMail=db.autoRecordMail
        local sectionVisibility=db.sectionVisibility
        local soulShards=db.soulShards
        for key in pairs(db) do db[key] = nil end
        db.soulShards=soulShards
        db.sectionVisibility=sectionVisibility
        db.autoArchiveLore,db.loreOnlyOpenedPages=autoArchiveLore,loreOnlyOpenedPages
        db.autoRecordMail=autoRecordMail
        db.eventLog=eventLog
        db.combatLog=combatLog
        db.bestiaryBackups=savedBackups
        db.version, db.announce, db.creatureAnnouncements = 1, false, true
        db.accountTrackingKey, db.accountWideTracking = trackingKey, trackingDefault
        db.accountTrackingSections,db.accountTrackingSectionsActive=trackingSections,sectionActive
        db.accountTrackingActive = trackingActive
        if trackingDB ~= db then db.bestiary = personalBestiary end
        self:SetSpellIDTooltips(true)
        db.backgroundBrightness = 1
        self:SetDisplayCastIDs(true)
        if ns.SpellIDWindow then ns.SpellIDWindow:Initialize(db) end
        db.ignoreEncounterHistory = true
        self:Reset()
        -- Closing sharing dialogs during Reset can save their final positions.
        if ns.WindowPositions then ns.WindowPositions:Reset() end
    end
    if ns.InstallBestiaryBackups then
        ns.InstallBestiaryBackups(journal,db,trackingDB,function(restored)
            -- Keep current transfer state and receipt identities. No transaction
            -- is loaded from a backup, queued again, or silently cancelled.
            restored.sharing=trackingDB.bestiary.sharing
            restored.sharingCharacters=trackingDB.bestiary.sharingCharacters
            for _,guid in ipairs(recentKills) do restored.recentKills[#restored.recentKills+1]=guid end
            trackingDB.bestiary=restored
            journal.entries=restored.entries
            journal:MigrateLocations()
            initializePoints()
            initializeRecentKills()
            clearSightings();killInstances={}
            for id,e in pairs(journal.entries) do
                local unchanged=e.unchangedKills
                local resetReason=e.autoLockResetReason
                journal:IsEntryAutoLocked(id)
                journal:TrackStableContent(id)
                e.unchangedKills=unchanged or 0
                e.autoLockResetReason=resetReason
            end
            journal:Touch()
        end)
    end
    -- Unknown legacy spell records wait in their original store until a live
    -- observation or an attributed encounter supplies the creature's name.
    restoreObservations = function(self, id)
        local creature = trackingDB.bestiary.creatures[id]
        if not creature or not self:GetCreatureName(id) then return end
        for spellID, spell in pairs(creature.spells or {}) do
            if type(spell) == "table" then self:Offer(id, spell.name, "Previous observations", spellID) end
        end
        for name in pairs(creature.names or {}) do self:Offer(id, name, "Previous observations") end
    end
    if ns.InstallSharingRecords then ns.InstallSharingRecords(journal) end
    if ns.InstallBeastLore then ns.InstallBeastLore(journal,identify) end
    if ns.InstallDetectedAbilities then ns.InstallDetectedAbilities(journal) end
    if ns.InstallBestiaryBuffs then ns.InstallBestiaryBuffs(journal,identify,trackingDB) end
    -- Compare recorded content, not kill totals, sightings, timestamps or points.
    -- No-op setters and repeated sightings therefore keep the current streak.
    for _,name in ipairs({"Ensure","Offer","SetAbility","SetAbilityTooltip","RemoveAbility","AddManual","ResolveAbility",
        "SetResistance","SetImmunity","SetOffense","SetBehaviour","AddDamage","RemoveDamageNote",
        "AddNoteSpell","RemoveNoteSpell","SetCreatureNotes"}) do
        local original=journal[name]
        journal[name]=function(self,id,...)
            local a,b,c=original(self,id,...)
            self:TrackStableContent(id,true)
            return a,b,c
        end
    end
    local originalObserve=journal.Observe
    function journal:Observe(unit, explicit, sourceGUID)
        self:ObserveZoneTerritory()
        local guid=read(UnitGUID,unit)
        local id=originalObserve(self,unit,explicit,sourceGUID)
        if id then self:ObserveDisposition(unit,id,guid) end
        if id then self:TrackStableContent(id,true) end
        return id
    end
    for id in pairs(journal.entries) do
        journal:IsEntryAutoLocked(id)
        journal:TrackStableContent(id)
    end
    for id in pairs(trackingDB.bestiary.creatures) do restoreObservations(journal, id) end
    for _,entry in pairs(journal.entries) do
        for zone,subs in pairs(entry.subzones or {}) do
            for sub in pairs(subs) do rememberAlias(sub,zone) end
        end
    end
    journal:MigrateLocations()
    return journal
end
