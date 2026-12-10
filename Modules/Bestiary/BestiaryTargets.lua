local _,ns=...

-- Target classification for the Bestiary observer. Every check reads only
-- public API results; secret or unreadable values fail closed. These functions
-- hold no journal state, so the observer passes its own journal checks in.
local T={}
ns.BestiaryTargets=T
local S=ns.Secrets
local public, publicString, positiveID = S.Public, S.String, S.PositiveID
local readTrue, valueState, publicTable = S.ReadTrue, S.ValueState, S.Table

local function booleanCheck(label, fn, expected, ...)
    if type(fn) ~= "function" then return false, label .. ": API MISSING." end
    local ok, value = pcall(fn, ...)
    if not ok then return false, label .. ": API ERROR (call failed)." end
    if not public(value) then return false, label .. ": SECRET (client prevents inspection)." end
    if type(value) ~= "boolean" then return false, label .. ": MISSING/INVALID boolean result." end
    if value ~= expected then return false, label .. ": " .. (value and "true" or "false") .. " (unit excluded)." end
    return true
end

local function npcID(unit)
    if not publicString(unit) then return nil, "Unit token unavailable." end
    -- Apply ownership checks to both discovery and tooltip display.
    -- Unknown/secret ownership fails closed, including charmed creatures.
    local ownershipOK, reason = booleanCheck("UnitPlayerControlled", UnitPlayerControlled, false, unit)
    if not ownershipOK then return nil, reason end
    if type(UnitGUID) ~= "function" then return nil, "UnitGUID: API MISSING." end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok then return nil, "UnitGUID: API ERROR (call failed)." end
    if not publicString(guid) then return nil, "UnitGUID: " .. valueState(guid) .. "; cannot identify NPC." end
    -- Creature only: never players, pets, or vehicles. Match exact creature ID.
    local id = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    return id, id and "NPC identity readable." or "Not a Creature GUID.", guid
end

local publicTable = ns.Secrets.Table

local function npcLabel(text)
    if not publicString(text) or #text > 200 then return end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
    return (text:match("^<(.-)>$") or text):match("^%s*(.-)%s*$"):gsub("%s+", " "):lower()
end

local serviceTitles = {
    ["flight master"]=true, ["flightmaster"]=true, ["gryphon master"]=true,
    ["wind rider master"]=true, ["hippogryph master"]=true, ["bat handler"]=true,
    ["dragonhawk master"]=true, ["wyvern master"]=true, ["innkeeper"]=true,
    ["banker"]=true, ["auctioneer"]=true, ["stable master"]=true, ["stablemaster"]=true,
    ["battlemaster"]=true, ["battle master"]=true, ["spirit healer"]=true,
    ["spirit guide"]=true, ["guild master"]=true, ["guildmaster"]=true,
    ["weapon master"]=true, ["weapons master"]=true, ["trainer"]=true,
    ["vendor"]=true, ["merchant"]=true, ["repair"]=true, ["repairs"]=true,
    ["reagents"]=true, ["ammunition"]=true, ["poisons"]=true, ["food & drink"]=true,
    ["weapons"]=true, ["armor"]=true, ["cloth armor"]=true, ["leather armor"]=true,
    ["mail armor"]=true, ["plate armor"]=true, ["bags"]=true,
    ["light armor"]=true, ["heavy armor"]=true, ["weapons & armor"]=true,
    ["armorer"]=true, ["weaponsmith"]=true, ["gunsmith"]=true, ["bowyer"]=true,
    ["fishmonger"]=true, ["butcher"]=true, ["baker"]=true,
}
local serviceTitleGlobals = {
    "INNKEEPER", "MINIMAP_TRACKING_FLIGHTMASTER", "MINIMAP_TRACKING_INNKEEPER",
    "MINIMAP_TRACKING_BANKER", "MINIMAP_TRACKING_AUCTIONEER", "MINIMAP_TRACKING_STABLEMASTER",
    "MINIMAP_TRACKING_BATTLEMASTER", "MINIMAP_TRACKING_TRAINER_CLASS", "MINIMAP_TRACKING_TRAINER_PROFESSION",
    "MINIMAP_TRACKING_VENDOR_AMMO", "MINIMAP_TRACKING_VENDOR_FOOD", "MINIMAP_TRACKING_VENDOR_POISON",
    "MINIMAP_TRACKING_VENDOR_REAGENT", "MINIMAP_TRACKING_REPAIR",
}
local serviceTitleSuffixes = {
    " trainer", " vendor", " merchant", " supplies", " goods", " repairs",
    " flight master", " gryphon master", " wind rider master", " hippogryph master",
    " bat handler", " dragonhawk master", " wyvern master", " banker", " auctioneer",
    " stable master", " battlemaster",
}
local function factionServiceTitle(text)
    local label = npcLabel(text)
    if not label then return end
    for _, key in ipairs(serviceTitleGlobals) do
        if label == npcLabel(_G[key]) then return true end
    end
    if label == npcLabel(PVP_RANK_CIVILIAN) then return true end
    local locale = type(GetLocale) == "function" and GetLocale() or nil
    if not public(locale) or (locale ~= "enUS" and locale ~= "enGB") then return end
    if serviceTitles[label] or label == "civilian" then return true end
    for _, suffix in ipairs(serviceTitleSuffixes) do
        if label:sub(-#suffix) == suffix then return true end
    end
    return false
end

-- Quest relevance alone includes interactions and item objectives. Require a
-- native tooltip row matching this character's active kill objective instead.
-- A subtitle can name a quest enemy's rank or clan; exclude service roles,
-- rather than every title. Explicit service evidence overrides saved eligibility.
local function factionQuestObjective(unit, guid, knownQuest, trace)
    local function failed(reason)
        if trace and not trace.reason then trace.reason = reason end
    end
    local ok, questID, service = pcall(function()
        if type(UnitIsCivilian) == "function" then
            if readTrue(UnitIsCivilian, unit) then failed("UnitIsCivilian returned true."); return nil, true end
            local valid, reason = booleanCheck("UnitIsCivilian", UnitIsCivilian, false, unit)
            if not valid then return failed(reason) end
        end
        if not knownQuest then
            local related, reason = booleanCheck("UnitIsRelatedToActiveQuest", C_QuestLog and C_QuestLog.UnitIsRelatedToActiveQuest, true, unit)
            if not related then return failed(reason) end
        end
        local types = Enum and Enum.TooltipDataLineType
        if not types or not types.UnitName then return failed("Tooltip unit name type unavailable.") end
        if not C_TooltipInfo or type(C_TooltipInfo.GetUnit) ~= "function" then return failed("GetUnit tooltip API unavailable.") end
        if trace then trace.stage = "reading the unit tooltip" end
        local data = C_TooltipInfo.GetUnit(unit)
        if not publicTable(data) or not publicTable(data.lines) then return failed("Tooltip lines unavailable or restricted.") end
        if not public(data.guid) or (data.guid ~= nil and data.guid ~= guid) then return failed("Tooltip GUID restricted or mismatched.") end
        local afterName, headerEnded
        for index, line in ipairs(data.lines) do
            if index > 128 then return failed("Tooltip exceeded 128 lines.") end
            if not publicTable(line) or not public(line.type) then return failed("Tooltip row or type unreadable.") end
            local kind, text = line.type, line.leftText
            if kind == types.UnitName and not afterName then afterName = true
            elseif afterName and kind ~= nil and (kind == types.UnitLevel or kind == types.QuestTitle) then
                -- Forever can start the quest section without a typed level row.
                headerEnded = true
            elseif afterName and not headerEnded and kind ~= types.Blank then
                -- An unreadable subtitle cannot prove the absence of a role.
                if not public(text) then return failed("Restricted NPC subtitle.") end
                if text ~= nil and text ~= "" then
                    -- Forever can supply typed rows between name and level.
                    -- Check their text for service roles regardless of row type.
                    local role = factionServiceTitle(text)
                    if role == true then failed("Service NPC subtitle."); return nil, true end
                    if role == nil then return failed("Cannot classify NPC subtitle text for the current locale.") end
                end
            end
            local label = npcLabel(text)
            if label and label == npcLabel(PVP_RANK_CIVILIAN) then failed("Civilian tooltip label."); return nil, true end
        end
        if not afterName then return failed("Missing tooltip unit name row.") end
        if not headerEnded then return failed("Missing level or quest title row after unit name.") end
        if knownQuest then return knownQuest end
        if not types.QuestTitle or not types.QuestObjective or not C_QuestLog
            or type(C_QuestLog.GetLogIndexForQuestID) ~= "function"
            or type(C_QuestLog.GetQuestObjectives) ~= "function" then return failed("Quest tooltip types or quest-log APIs unavailable.") end
        local ownQuest, matchedQuest
        for _, line in ipairs(data.lines) do
            local kind, text = line.type, line.leftText
            if kind == types.QuestTitle then
                ownQuest = nil
                if trace then trace.stage = "looking up the tooltip quest ID" end
                if not positiveID(line.id) then failed("Quest title has no readable positive quest ID.")
                elseif positiveID(C_QuestLog.GetLogIndexForQuestID(line.id)) then ownQuest = line.id
                else failed("Tooltip quest ID has no readable active quest-log index.") end
            elseif kind == types.QuestPlayer then
                ownQuest = nil -- Party members' objectives never grant personal eligibility.
            elseif kind == types.QuestObjective and not ownQuest then
                failed("Objective row has no active personal quest title.")
            elseif kind == types.QuestObjective and not publicString(text) then
                failed("Objective row text unreadable.")
            elseif kind == types.QuestObjective then
                if trace then trace.stage = "reading quest-log objectives" end
                local objectives = C_QuestLog.GetQuestObjectives(ownQuest)
                if publicTable(objectives) then
                    for objectiveIndex, objective in ipairs(objectives) do
                        if objectiveIndex > 64 then return failed("Quest exceeded 64 objectives.") end
                        if not publicTable(objective) or not public(objective.type) then failed("Quest-log objective or type unreadable.")
                        elseif objective.type ~= "monster" then failed("Quest-log objective is not a monster objective.")
                        elseif not public(objective.finished) or objective.finished ~= false then failed("Objective completion is not readable as false.")
                        elseif not publicString(objective.text) then failed("Quest-log objective text unreadable.")
                        elseif objective.text ~= text then failed("Tooltip and quest-log objective text differ.")
                        else matchedQuest = ownQuest end
                    end
                    if trace and #objectives == 0 then failed("Quest log returned no objectives.") end
                else failed("Quest-log objective list unavailable or restricted.") end
            end
        end
        if not matchedQuest then failed(ownQuest and "Missing personal quest objective row." or "Missing active personal quest title.") end
        return matchedQuest
    end)
    if not ok and trace then failed("API error while " .. (trace.stage or "checking NPC quest eligibility") .. ".") end
    if ok and service then return nil, true end
    -- Preserve earlier personal proof when combat restrictions hide new data.
    return knownQuest or (ok and positiveID(questID) and questID or nil)
end

T.BooleanCheck=booleanCheck
T.NpcID=npcID
T.FactionQuestObjective=factionQuestObjective
