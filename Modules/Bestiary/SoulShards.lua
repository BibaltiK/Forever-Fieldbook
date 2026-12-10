local _, ns = ...
local shardID = 6265
local drainSoulRanks = { [1120] = true, [8288] = true, [8289] = true, [11675] = true }

local function public(value)
    return not (issecretvalue and issecretvalue(value))
end

local function text(value)
    return public(value) and type(value) == "string" and value ~= ""
end

local function readableTable(value)
    return public(value) and type(value) == "table" and (not canaccesstable or canaccesstable(value))
end

local function number(value)
    return public(value) and type(value) == "number"
end

local function soulName(value)
    return text(value) and value ~= UNKNOWNOBJECT and value ~= UNKNOWN
        and #value <= 100 and not value:find("[|%c]")
end

-- Capture-time quality follows Blueteak's ShardSource conventions.
local function soulQuality(unit)
    local rank, level = UnitClassification(unit), UnitLevel(unit)
    local playerLevel, player = UnitLevel("player"), UnitIsPlayer(unit)
    local skull = number(level) and level == -1
    local delta = number(level) and number(playerLevel) and level - playerLevel
    if public(player) and player then
        if skull then return 6 end
        if delta then return delta >= 0 and 4 or 3 end
        return
    end
    if skull or (text(rank) and rank == "worldboss") then return 5 end
    if text(rank) and (rank == "elite" or rank == "rareelite") then return 2 end
    if delta then return delta < -3 and 0 or 1 end
end

local function shardGUID(bag, slot)
    local guid = C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
    return text(guid) and guid or nil
end

local function carriedShards()
    local found = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS do
        local size = C_Container.GetContainerNumSlots(bag)
        if not number(size) then return end
        for slot = 1, size do
            local id = C_Container.GetContainerItemID(bag, slot)
            if not public(id) then return end
            if id == shardID then
                local guid = shardGUID(bag, slot)
                -- An incomplete baseline could turn an old shard into a capture.
                if not guid then return end
                found[guid] = true
            end
        end
    end
    return found
end

local function cursorEmpty()
    local kind = GetCursorInfo()
    return public(kind) and kind == nil
end

local function slotGUID(bag, slot)
    if not number(bag) or not number(slot) or slot < 1 then return end
    local id = C_Container.GetContainerItemID(bag, slot)
    if public(id) and id == shardID then return shardGUID(bag, slot) end
end

local function installBagDisplay(db, paused)
    local containers, baganatorButtons = {}, {}
    local function record(guid)
        local soul = guid and db.soulShards and db.soulShards[guid]
        if type(soul) == "table" and soulName(soul.name) and number(soul.quality)
            and soul.quality >= 0 and soul.quality <= 6 then return soul end
    end
    local function paint(button)
        if button:IsForbidden() then return end
        local border = button.fieldbookSoulBorder
        local soul
        if not paused() and button.GetBagID then
            soul = record(slotGUID(button:GetBagID(), button:GetID()))
        end
        if not soul then
            if border then border:Hide() end
            return
        end
        if not border then
            if InCombatLockdown() then return end
            border = button:CreateTexture(nil, "OVERLAY")
            border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
            border:SetBlendMode("ADD")
            border:SetPoint("TOPLEFT", -7, 7)
            border:SetPoint("BOTTOMRIGHT", 7, -7)
            button.fieldbookSoulBorder = border
        end
        local r, g, b = C_Item.GetItemQualityColor(soul.quality)
        border:SetVertexColor(r, g, b)
        border:Show()
    end
    local function paintContainer(container)
        if container:IsShown() and container.EnumerateValidItems then
            for _, button in container:EnumerateValidItems() do paint(button) end
        end
    end
    local function baganatorRegion(details)
        local button = details.region
        -- Only live container buttons have the bag quest updater. Cached views
        -- can display another character's copy of the same item.
        if details.regionType == "ItemButton" and button.BGRUpdateQuests and button.GetBagID
            and not baganatorButtons[button] then
            baganatorButtons[button] = true
            hooksecurefunc(button, "SetItemDetails", paint)
        end
    end
    local baganatorHooked
    local function refresh()
        if ContainerFrameUtil_EnumerateContainerFrames then
            for _, container in ContainerFrameUtil_EnumerateContainerFrames() do
                if not containers[container] and not InCombatLockdown() then
                    containers[container] = true
                    container:HookScript("OnShow", paintContainer)
                    if container.UpdateItems then hooksecurefunc(container, "UpdateItems", paintContainer) end
                end
                paintContainer(container)
            end
        end
        local skins = Baganator and Baganator.API and Baganator.API.Skins
        if skins and not baganatorHooked and not InCombatLockdown() then
            baganatorHooked = true
            skins.RegisterListener(baganatorRegion)
            for _, details in ipairs(skins.GetAllFrames()) do baganatorRegion(details) end
        end
        for button in pairs(baganatorButtons) do
            if button:IsVisible() then paint(button) end
        end
    end
    if TooltipDataProcessor and Enum and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
            if paused() or tip ~= GameTooltip or tip:IsForbidden() or not readableTable(data)
                or not public(data.id) or data.id ~= shardID then return end
            if C_RestrictedActions and not C_RestrictedActions.CheckAllowProtectedFunctions(tip, true) then return end
            local info = tip:GetProcessingTooltipInfo()
            if public(info) and not info and tip.GetPrimaryTooltipInfo then info = tip:GetPrimaryTooltipInfo() end
            if not readableTable(info) or not public(info.append) or info.append then return end
            local guid
            if text(info.getterName) and info.getterName == "GetBagItem" and readableTable(info.getterArgs) then
                guid = slotGUID(info.getterArgs[1], info.getterArgs[2])
            elseif text(info.getterName) and info.getterName == "GetItemByGUID" and readableTable(info.getterArgs)
                and text(info.getterArgs[1]) then
                guid = info.getterArgs[1]
            elseif text(data.guid) then
                guid = data.guid
            elseif text(info.getterName) and (info.getterName == "GetHyperlink" or info.getterName == "GetItemByID") then
                local owner = tip:GetOwner()
                if owner and not owner:IsForbidden() and owner.GetBagID and owner.GetID then
                    guid = slotGUID(owner:GetBagID(), owner:GetID())
                end
            end
            local soul = record(guid)
            if not soul then return end
            local title = GameTooltipTextLeft1
            local name = soul.name .. "'s Soul"
            local r, g, b = C_Item.GetItemQualityColor(soul.quality)
            if title then
                title:SetText(name)
                title:SetTextColor(r, g, b)
            else
                tip:AddLine(name, r, g, b)
            end
        end)
    end
    return refresh
end

function ns.InitializeSoulShards(db, journal, identify, paused)
    local _, class
    if UnitClass then _, class = UnitClass("player") end
    if not text(class) or class ~= "WARLOCK" then return end
    local function updateSpellKnowledge()
        local learned = false
        if C_SpellBook and C_SpellBook.IsSpellKnown and Enum and Enum.SpellBookSpellBank then
            for id in pairs(drainSoulRanks) do
                local known = C_SpellBook.IsSpellKnown(id, Enum.SpellBookSpellBank.Player)
                if public(known) and known == true then
                    learned = true
                    break
                end
            end
        end
        if journal.knowsDrainSoul ~= learned then
            journal.knowsDrainSoul = learned
            journal:Touch()
        end
    end
    updateSpellKnowledge()
    local refresh = installBagDisplay(db, paused)
    local sent, channel, target, bankOpen
    local targetRevision = 0

    local function unitSource(unit)
        local guid = UnitGUID(unit)
        local id = identify(unit, true, text(guid) and guid or nil)
        if not id and UnitCreatureID then
            -- Forever can expose the NPC ID while hiding its GUID. Only reuse
            -- an already admitted Bestiary identity in that case.
            local npc = UnitCreatureID(unit)
            local controlled = UnitPlayerControlled(unit)
            if number(npc) and journal.entries[npc] and public(controlled) and controlled == false then id = npc end
        end
        local name = UnitName(unit)
        if not soulName(name) then name = id and journal:GetCreatureName(id) end
        local exists = UnitExists(unit)
        if id or soulName(name) or (public(exists) and exists) then
            return {name = name, creatureID = id, quality = soulQuality(unit)}
        end
    end
    local function sourceFor(name)
        local source = unitSource("target")
        if source and target and (not source.name or source.name == target.name)
            and (not source.creatureID or not target.creatureID or source.creatureID == target.creatureID) then
            source.name = source.name or target.name
            source.creatureID = source.creatureID or target.creatureID
            source.quality = source.quality or target.quality
        end
        source = source or target
        if not soulName(name) or (source and name == source.name) then return source or {}, targetRevision end
        for _, unit in ipairs({"mouseover", "focus"}) do
            local exists = UnitExists(unit)
            if public(exists) and exists then
                local other = unitSource(unit)
                if other and other.name == name then return other end
            end
        end
        return {name = name}, not (source and source.name) and targetRevision or nil
    end
    local function isDrain(spellID)
        if not number(spellID) then return false end
        if drainSoulRanks[spellID] then return true end
        local name, drain = C_Spell.GetSpellName(spellID), C_Spell.GetSpellName(1120)
        return text(name) and text(drain) and name == drain
    end
    local function reconcile()
        if not channel then return end
        if paused() or channel.entries ~= journal.entries or bankOpen or not cursorEmpty() then
            channel = nil
            return
        end
        local collecting = GetTime() <= channel.expires
        if collecting then
            for guid in pairs(carriedShards() or {}) do
                if not channel.before[guid] and not (db.soulShards and db.soulShards[guid]) then
                    channel.gained[guid] = true
                end
            end
        elseif not next(channel.gained) or channel.revision ~= targetRevision or channel.counted then
            channel = nil
            return
        end
        if not next(channel.gained) then return end
        local source = channel.source
        -- A corpse can become readable after combat. Only complete the original
        -- selection, and never substitute a different named victim.
        if channel.revision == targetRevision and (not source.name or not source.creatureID or not source.quality) then
            local live = unitSource("target")
            if live and (not source.name or source.name == live.name)
                and (not source.creatureID or source.creatureID == live.creatureID) then
                source.name = source.name or live.name
                source.creatureID = source.creatureID or live.creatureID
                source.quality = source.quality or live.quality
            end
        end
        if not source.name then return end
        db.soulShards = db.soulShards or {}
        for guid in pairs(channel.gained) do
            local record = db.soulShards[guid] or {name = source.name}
            record.creatureID, record.quality = source.creatureID, source.quality or 1
            db.soulShards[guid] = record
        end
        if not channel.counted and source.creatureID then
            channel.counted = true
            local entry = journal:Ensure(source.creatureID, false, source.name)
            if entry then
                entry.soulCaptures = (entry.soulCaptures or 0) + 1
                entry.soulQuality = math.max(entry.soulQuality or 0, source.quality or 1)
                journal:Touch()
            end
        end
    end

    local frame = CreateFrame("Frame")
    for _, event in ipairs({"PLAYER_ENTERING_WORLD","SPELLS_CHANGED","PLAYER_TARGET_CHANGED","PLAYER_REGEN_ENABLED",
        "BANKFRAME_OPENED","BANKFRAME_CLOSED","BAG_UPDATE_DELAYED","PLAYER_LOGOUT"}) do
        frame:RegisterEvent(event)
    end
    for _, event in ipairs({"UNIT_SPELLCAST_SENT","UNIT_SPELLCAST_CHANNEL_START","UNIT_SPELLCAST_CHANNEL_STOP","UNIT_PET"}) do
        frame:RegisterUnitEvent(event, "player")
    end
    frame:SetScript("OnEvent", function(_, event, unit, arg2, arg3, arg4)
        if ns.InitializationBlocked then return end
        if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then updateSpellKnowledge() end
        if event == "SPELLS_CHANGED" then return end
        if paused() then
            channel, sent, target = nil, nil, nil
            return
        end
        if event == "PLAYER_ENTERING_WORLD" then
            channel, sent, bankOpen = nil, nil, false
            target = unitSource("target")
            refresh()
        elseif event == "PLAYER_TARGET_CHANGED" then
            targetRevision = targetRevision + 1
            target = unitSource("target")
        elseif event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" then
            channel, sent, bankOpen = nil, nil, event == "BANKFRAME_OPENED"
        elseif event == "UNIT_PET" then
            -- A dismissed demon can return a shard.
            channel, sent = nil, nil
        elseif event == "UNIT_SPELLCAST_SENT" then
            sent = nil
            if isDrain(arg4) then
                local source, revision = sourceFor(arg2)
                sent = {guid = text(arg3) and arg3, source = source, revision = revision, expires = GetTime() + 2}
            end
        elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
            reconcile()
            channel = nil
            local match = sent and GetTime() <= sent.expires and
                (not sent.guid or not text(arg2) or sent.guid == arg2)
            local drain = isDrain(arg3)
            if not number(arg3) then
                local name, spell = UnitChannelInfo("player"), C_Spell.GetSpellName(1120)
                drain = (text(name) and text(spell) and name == spell) or (match and text(arg2) and sent.guid == arg2)
            end
            if drain and not bankOpen and cursorEmpty() then
                local source, revision
                if match then source, revision = sent.source, sent.revision
                else source, revision = sourceFor() end
                local before = carriedShards()
                if before then
                    channel = {source = source, revision = revision, before = before, gained = {}, guid = text(arg2) and arg2,
                        entries = journal.entries, expires = GetTime() + 20}
                end
            end
            sent = nil
        elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            if channel and (not channel.guid or not text(arg2) or channel.guid == arg2) then
                channel.expires = math.min(channel.expires, GetTime() + 3)
                reconcile()
            end
        else
            reconcile()
            if event ~= "PLAYER_LOGOUT" then refresh() end
        end
    end)
end
