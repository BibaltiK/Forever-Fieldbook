-- Blizzard's filtered sentences and unattributed player effects last for this UI session.
local _, ns = ...
local Tr = ns.Tr
local feed = { entries = {}, first = 1, last = 0, revision = 0 }
ns.BestiaryCombatFeed = feed
local limit = 256
local hookedFrame, lastRecap, deathToken, retryHook = nil, nil, nil, 0
local function public(value) return not (issecretvalue and issecretvalue(value)) end
local function read(fn, ...)
    if type(fn) == "function" then
        local ok, value = pcall(fn, ...)
        if ok then return value end
    end
end
local function active()
    return feed.ready and not ns.InitializationBlocked
        and (not ns.IsFieldbookSectionEnabled or ns.IsFieldbookSectionEnabled("bestiary"))
end

function feed:Reset()
    self.entries, self.first, self.last = {}, 1, 0
    self.revision = self.revision + 1
    self.ready = true
    self.messages, deathToken = 0, nil
    lastRecap = read(C_DeathRecap and C_DeathRecap.GetRecapLink)
end

local function append(entry)
    entry.time = date("%Y-%m-%d %H:%M:%S")
    ns.BestiaryCombatLog:SnapshotTargets(entry)
    feed.last = feed.last + 1
    feed.entries[feed.last] = entry
    if feed.last - feed.first >= limit then
        feed.entries[feed.first] = nil
        feed.first = feed.first + 1
    end
    feed.revision = feed.revision + 1
end

local function enableFilteredEvents()
    if not active() or not C_CombatLog then return end
    local enabled = read(C_CombatLog.AreFilteredEventsEnabled)
    if public(enabled) and enabled == false and C_CombatLog.SetFilteredEventsEnabled then
        pcall(C_CombatLog.SetFilteredEventsEnabled, true)
    end
end

function feed:Listen()
    if not active() or not C_CombatLog then return end
    -- The default log installs the player's chosen filter when it loads.
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.LoadAddOn
        and not C_AddOns.IsAddOnLoaded("Blizzard_CombatLog") and not InCombatLockdown() then
        pcall(C_AddOns.LoadAddOn, "Blizzard_CombatLog")
    end
    local chat = COMBATLOG or ChatFrame2
    if chat and chat ~= hookedFrame and type(chat.HookScript) == "function" then
        if pcall(chat.HookScript, chat, "OnHide", enableFilteredEvents) then hookedFrame = chat end
    end
    enableFilteredEvents()
end

-- A replacement chat frame may arrive after login. Stop retrying once the native hide hook is installed.
function feed:Update(elapsed)
    if hookedFrame and hookedFrame == (COMBATLOG or ChatFrame2) then return end
    retryHook = retryHook + elapsed
    if retryHook >= 2 then retryHook = 0; self:Listen() end
end

-- Blizzard has one active filter for both chat and COMBAT_LOG_MESSAGE.
-- Only an explicit player command selects a profile. Login always respects the current one.
function feed:SelectAllEvents(say)
    if not active() then say(Tr("Enable the Bestiary to use its combat log.")); return end
    if InCombatLockdown() then say(Tr("Select the combat log profile outside combat.")); return end
    self:Listen()
    local config = Blizzard_CombatLog_Filters
    if type(config) ~= "table" or type(config.filters) ~= "table" or not DEFAULT_COMBATLOG_FILTER_TEMPLATE
        or type(Blizzard_CombatLog_GenerateFullEventList) ~= "function"
        or type(Blizzard_CombatLog_GenerateFullFlagList) ~= "function"
        or type(Blizzard_CombatLog_QuickButton_OnClick) ~= "function" then
        say(Tr("Open Blizzard's Combat Log tab, then try /fieldbook log all again."))
        return
    end
    local index
    for i, filter in ipairs(config.filters) do
        if filter.fieldbookAllEvents == true then index = i; break end
    end
    if not index and #config.filters >= (MAX_COMBATLOG_FILTERS or 20) then
        say(Tr("Blizzard's combat log filter list is full. Free a filter slot to add Fieldbook All."))
        return
    end
    if config == Blizzard_CombatLog_Filter_Defaults then
        config = CopyTable(config)
        Blizzard_CombatLog_Filters = config
    end
    local filter = CopyTable(DEFAULT_COMBATLOG_FILTER_TEMPLATE)
    filter.fieldbookAllEvents = true
    filter.name, filter.quickButtonName = "Fieldbook All", "Fieldbook All"
    filter.tooltip = Tr("All combat events and units offered by Blizzard, including casts and auras.")
    filter.settings.hideBuffs, filter.settings.hideDebuffs = false, false
    filter.filters = {
        {eventList=Blizzard_CombatLog_GenerateFullEventList(), sourceFlags=Blizzard_CombatLog_GenerateFullFlagList(true)},
        {eventList=Blizzard_CombatLog_GenerateFullEventList(), destFlags=Blizzard_CombatLog_GenerateFullFlagList(true)},
    }
    local previous = config.currentFilter
    index = index or #config.filters + 1
    config.filters[index] = filter
    if not pcall(Blizzard_CombatLog_QuickButton_OnClick, index) then
        if previous and config.filters[previous] then pcall(Blizzard_CombatLog_QuickButton_OnClick, previous) end
        say(Tr("Fieldbook All is available in Blizzard's Combat Log. Select it there to apply it."))
        return
    end
    say(Tr("Fieldbook All selected for Blizzard's Combat Log and the Bestiary live feed. Switch back with Blizzard's filter buttons."))
end

function feed:Message(message, _, _, _, order)
    local newest = Enum and Enum.CombatLogMessageOrder and Enum.CombatLogMessageOrder.Newest
    if not active() or newest == nil or not public(order) or order ~= newest then return end
    if public(message) and type(message) ~= "string" then return end
    -- Even an ordinary Lua string here is an opaque |K message. Pass it whole to native UI.
    append({kind="message", message=message})
    self.messages = self.messages + 1
end

function feed:PlayerControl(data, caster, creatureID)
    if not active() then return end
    local entry = {kind="control", creature=caster, creatureID=creatureID}
    if data then
        entry.spellID, entry.effect, entry.school = data.spellID, data.displayText, data.lockoutSchool
        if public(entry.effect) and entry.effect == nil then entry.effect = data.locType end
        if not public(entry.spellID) or type(entry.spellID) == "number" then
            entry.spellName = read(C_Spell and C_Spell.GetSpellName, entry.spellID)
        end
    end
    append(entry)
    return entry
end

local function sourceFromGUID(guid, identify)
    if not public(guid) or type(guid) ~= "string" or not guid:match("^Creature%-") then return end
    local function match(unit)
        if not public(unit) or type(unit) ~= "string" then return end
        local current = read(UnitGUID, unit)
        if not public(current) or current ~= guid then return end
        local id = identify(unit, false, guid)
        if id then return id, read(UnitName, unit) end
    end
    local id, name = match(read(UnitTokenFromGUID, guid))
    if not id then id, name = match("target") end
    if not id then id, name = match("mouseover") end
    return id, name
end

function feed:PlayerInterrupted(event, unit, castGUID, spellID, interruptedBy, bar, identify)
    if not active() or not public(unit) or unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_CHANNEL_STOP" and not public(interruptedBy) then return end
    if public(interruptedBy) and (type(interruptedBy) ~= "string" or interruptedBy == "" or interruptedBy == "0000000000000000") then
        -- Movement can interrupt a cast, and normal channel completion also sends CHANNEL_STOP.
        return
    end
    local id, caster = sourceFromGUID(interruptedBy, identify)
    -- The payload's spell belongs to the player. It is never offered to the creature journal.
    local key
    if public(castGUID) and type(castGUID) == "string" and castGUID ~= "" then key = "interrupted:"..castGUID
    elseif public(bar) and type(bar) == "number" and bar > 0 then key = "interrupted:bar:"..bar end
    ns.BestiaryCombatLog:Record(caster, spellID, nil, key, nil, "interrupted", id)
end

-- Only a new recap following a player death can contribute. A matching live
-- creature GUID verifies the actor. Recap spell damage never implies a cast time.
function feed:PlayerDied(identify, record)
    if not active() or not C_DeathRecap then return end
    local token = {}
    deathToken = token
    local function accessible(value)
        return public(value) and type(value) == "table" and (not canaccesstable or canaccesstable(value))
            and (not issecrettable or not issecrettable(value))
    end
    local function check()
        if not active() or deathToken ~= token then return end
        local link = read(C_DeathRecap.GetRecapLink)
        if not public(link) or type(link) ~= "string" or link == "" then return end
        if not public(lastRecap) then lastRecap = link; return end
        if link == lastRecap then return end
        local events = read(C_DeathRecap.GetRecapEvents)
        if not accessible(events) then return end
        local first = read(function() return events[1] end)
        if not accessible(first) then return end
        lastRecap, deathToken = link, nil
        for index = 1, 32 do
            local row = events[index]
            if public(row) and row == nil then break end
            if accessible(row) and public(row.hideCaster) and not row.hideCaster and public(row.event)
                and (row.event=="SPELL_DAMAGE" or row.event=="RANGE_DAMAGE" or row.event=="SPELL_PERIODIC_DAMAGE")
                and public(row.spellId) and type(row.spellId)=="number" and row.spellId>0 and row.spellId==math.floor(row.spellId) then
                local id, name = sourceFromGUID(row.sourceGUID, identify)
                if id then record(id, row.spellId, row.spellName, name) end
            end
        end
    end
    check()
    if deathToken == token and C_Timer and C_Timer.After then
        C_Timer.After(0.3, check)
        C_Timer.After(1.5, check)
    end
end

function feed:Report(say)
    local enabled = read(C_CombatLog and C_CombatLog.AreFilteredEventsEnabled)
    local function state(value)
        if not public(value) or type(value) ~= "boolean" then return "unavailable" end
        return value and "on" or "off"
    end
    local config = Blizzard_CombatLog_Filters
    local filter = config and config.filters and config.filters[config.currentFilter]
    local name = filter and filter.name
    say("Blizzard combat log filter: " .. (public(name) and type(name) == "string" and name or "unavailable")
        .. ". Filtered delivery: " .. state(enabled) .. ". New Blizzard messages this session: " .. (self.messages or 0) .. ".")
    if filter and filter.filters and filter.filters[1] and filter.settings then
        local events = filter.filters[1].eventList or {}
        say("Successful casts: " .. state(events.SPELL_CAST_SUCCESS == true)
            .. ". Aura applications: " .. state(events.SPELL_AURA_APPLIED == true)
            .. ". Aura refreshes: " .. state(events.SPELL_AURA_REFRESH == true)
            .. ". Beneficial auras: " .. state(not filter.settings.hideBuffs) .. ".")
        if COMBATLOG_FILTER_HOSTILE_UNITS then
            local fromEnemies, onEnemies = false, false
            for _, branch in ipairs(filter.filters) do
                if branch.sourceFlags and branch.sourceFlags[COMBATLOG_FILTER_HOSTILE_UNITS] then fromEnemies = true end
                if branch.destFlags and branch.destFlags[COMBATLOG_FILTER_HOSTILE_UNITS] then onEnemies = true end
            end
            say("Hostile units selected as sources: " .. state(fromEnemies) .. ". As recipients: " .. state(onEnemies) .. ".")
        end
        if not filter.fieldbookAllEvents then say("Use /fieldbook log all outside combat to select all event and unit groups.") end
    end
    if C_ChatInfo and type(C_ChatInfo.IsLoggingCombat) == "function" then
        local ok, disk, advanced = pcall(C_ChatInfo.IsLoggingCombat)
        if ok then say("Combat log file: " .. state(disk) .. ". Advanced Combat Logging: " .. state(advanced) .. ".") end
    end
end
