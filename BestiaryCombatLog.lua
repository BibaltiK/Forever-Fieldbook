local _, ns = ...
local log = {}
ns.BestiaryCombatLog = log

-- Saved rows contain only public values and restriction flags. Opaque values
-- are held separately for native rendering and never enter the character DB.
local entries, liveFields, recent, keys, fallback = {}, {}, {}, {}, {}
local nextKey, revision = 1, 0
local function public(value) return not (issecretvalue and issecretvalue(value)) end
local function available(value)
    return not public(value) or value ~= nil and value ~= ""
end
function log:IsValidHistory(history)
    if type(history) ~= "table" then return false end
    local length, count = #history, 0
    for i, entry in pairs(history) do
        if type(i) ~= "number" or i < 1 or i > length or i ~= math.floor(i)
            or type(entry) ~= "table" or type(entry.time) ~= "string"
            or entry.creatureID ~= nil and type(entry.creatureID) ~= "number"
            or entry.creature ~= nil and type(entry.creature) ~= "string"
            or entry.spellName ~= nil and type(entry.spellName) ~= "string"
            or entry.spellID ~= nil and type(entry.spellID) ~= "number" then return false end
        count = count + 1
    end
    return count == length
end

function log:Initialize(db)
    db.combatLog = db.combatLog or {}
    entries = db.combatLog
    liveFields, recent, keys, fallback = {}, {}, {}, {}
    nextKey, revision = 1, revision + 1
end

local function capture(entry, field, value)
    if entry[field] ~= nil or not available(value) then return false end
    local flag = field .. "Restricted"
    if not public(value) then
        if entry[flag] then return false end
        entry[flag] = true
        liveFields[entry] = liveFields[entry] or {}
        liveFields[entry][field] = value
    else
        if type(value) ~= (field == "spellID" and "number" or "string") then return false end
        entry[field], entry[flag] = value, nil
        local live = liveFields[entry]
        if live then
            live[field] = nil
            if not next(live) then liveFields[entry] = nil end
        end
    end
    return true
end

function log:Record(creature, id, name, key, creatureGUID)
    if ns.InitializationBlocked then return end
    if public(id) and (type(id) ~= "number" or id <= 0) then
        if not available(name) then return end
        id = nil
    end
    local entry = key and recent[key]
    if entry == false then return end -- Already cleared during this observation.
    local creatureID
    if (not entry or not entry.creatureID) and public(creatureGUID) and type(creatureGUID) == "string" then
        creatureID = tonumber(creatureGUID:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    end
    if (not entry or not entry.spellID and public(id)) and not available(name) and available(id)
        and C_Spell and C_Spell.GetSpellName then
        local ok, result = pcall(C_Spell.GetSpellName, id)
        if ok then name = result end
    end
    local added = not entry
    if added then
        entry = { time = date("%Y-%m-%d %H:%M:%S") }
        entries[#entries + 1] = entry
        if key then
            local old = keys[nextKey]
            if old then recent[old] = nil end
            keys[nextKey], recent[key] = key, entry
            nextKey = nextKey % 128 + 1
        end
    end
    if creatureID then entry.creatureID = creatureID end
    local idChanged = capture(entry, "spellID", id)
    local nameChanged = capture(entry, "spellName", name)
    local creatureChanged = capture(entry, "creature", creature)
    if added or creatureID or idChanged or nameChanged or creatureChanged then revision = revision + 1 end
    return entry
end

function log:CastToken(guid, bar)
    if public(guid) and type(guid) == "string" and public(bar) and type(bar) == "number" and bar > 0 then
        return "cast:" .. guid .. ":" .. bar
    end
end

-- A cast without a public bar can still be sampled repeatedly. Retire its
-- fallback identity on idle, allowing both event handlers in one frame to join.
function log:Cast(creature, id, name, guid, token)
    if not token and public(guid) and type(guid) == "string" then
        local state
        for i = #fallback, 1, -1 do
            local cast = fallback[i]
            if cast.guid == guid then
                if (not cast.ended or cast.ended == GetTime())
                    and not (public(id) and type(id) == "number" and cast.id and cast.id ~= id) then
                    state = cast
                else table.remove(fallback, i) end
                break
            end
        end
        if not state then
            state = {guid = guid}
            if #fallback == 4 then table.remove(fallback, 1) end
            fallback[#fallback + 1] = state
        end
        if public(id) and type(id) == "number" then state.id = id end
        token = state
    end
    return self:Record(creature, id, name, token, guid)
end

function log:Idle(guid)
    if not public(guid) or type(guid) ~= "string" then return end
    for _, state in ipairs(fallback) do
        if state.guid == guid then state.ended = state.ended or GetTime(); return end
    end
end

function log:CreateDrawer(section, book, journal, selectCreature)
    local ui = ns.FieldbookUI
    local width, rowHeight = 332, 40
    local bottomInset = 4
    local view = CreateFrame("Frame", nil, section)
    view:SetWidth(width)
    view:SetPoint("BOTTOMLEFT", book, "BOTTOMRIGHT", 0, bottomInset)
    view:SetClampedToScreen(true)
    view:SetClipsChildren(true)
    view:SetFrameStrata("DIALOG")
    view:Hide()
    local panel = CreateFrame("Frame", nil, view, "BackdropTemplate")
    panel:SetWidth(width)
    panel:EnableMouse(true)
    panel:SetBackdrop({bgFile="Interface\\Tooltips\\UI-Tooltip-Background", edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize=12, insets={left=2,right=2,top=2,bottom=2}})
    panel:SetBackdropColor(0.07, 0.05, 0.03, 1)
    ui.Label(panel, "Combat Log", 14, -12, 145, "GameFontNormalLarge")
    local function field(x, y, w, style)
        local f = ui.Label(panel, "", x, y, w, style or "GameFontHighlightSmall")
        f:SetWordWrap(false)
        return f
    end
    local rows, pageSize = {}, 0
    local function hasPage(id)
        return id and journal:GetCreatureName(id) and not journal:IsFactionAffiliated(id)
    end
    local function showRestriction(control)
        if not control.restricted or not GameTooltip then return end
        GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
        GameTooltip:SetText(control.fieldLabel .. " restricted")
        GameTooltip:AddLine("WoW restricted this field when the ability was observed. Fieldbook can display it during that session, but can only save a readable value.", 1, 1, 1, true)
        GameTooltip:Show()
    end
    local function hideRestriction(control)
        if GameTooltip and GameTooltip:IsOwned(control) then GameTooltip:Hide() end
    end
    local function hitArea(x, y, width, label, clickable)
        local control = CreateFrame(clickable and "Button" or "Frame", nil, panel)
        control:SetPoint("TOPLEFT", x, y)
        control:SetSize(width, 16)
        control.fieldLabel = label
        control:EnableMouse(true)
        control:SetScript("OnEnter", showRestriction)
        control:SetScript("OnLeave", hideRestriction)
        control:SetScript("OnHide", hideRestriction)
        return control
    end
    local function addRow(i)
        local y = -44 - (i - 1) * rowHeight
        rows[i] = {time=field(14,y,142), creature=field(160,y,158,"GameFontHighlight"),
            idLabel=field(14,y-16,18), spellID=field(32,y-16,66), spellName=field(101,y-16,217),
            idHover=hitArea(32,y-16,66,"Spell ID"), nameHover=hitArea(101,y-16,217,"Spell name")}
        rows[i].idLabel:SetText("ID")
        rows[i].time:SetTextColor(0.68, 0.67, 0.62)
        rows[i].spellName:SetTextColor(1, 0.82, 0.4)
        local link = hitArea(160,y,158,"Creature name",true)
        link:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        link:SetScript("OnClick", function(self)
            if not ns.InitializationBlocked and hasPage(self.creatureID) then selectCreature(self.creatureID) end
        end)
        rows[i].link = link
    end
    local empty = ui.Label(panel, "No abilities recorded.", 14, -44, 300)
    local status = field(153, -16, 144)
    status:SetJustifyH("RIGHT")
    local newest, rendered, progress, opened = nil, -1, 0, false
    local journalRevision
    local newer, older, clear
    local function renderField(font, control, e, fieldName, placeholder, r, g, b)
        control.restricted = e[fieldName .. "Restricted"] == true
        control:SetShown(control.restricted or control.creatureID ~= nil)
        if control.restricted then
            font:SetTextColor(1, 0.55, 0.78)
            font:SetText("Restricted")
            local live = liveFields[e]
            if live and not public(live[fieldName]) then
                pcall(font.SetFormattedText, font, "* %s", live[fieldName])
            end
        else
            font:SetTextColor(r, g, b)
            font:SetText(e[fieldName] or placeholder)
            hideRestriction(control)
        end
    end
    local function refresh()
        local first = newest or #entries
        for i, row in ipairs(rows) do
            local e = i <= pageSize and entries[first - i + 1] or nil
            for _, f in pairs(row) do f:SetShown(e ~= nil) end
            local linked = e and hasPage(e.creatureID)
            row.link.creatureID = linked and e.creatureID or nil
            if e then
                row.time:SetText(e.time)
                renderField(row.creature, row.link, e, "creature", "Unknown creature",
                    linked and 0.5 or 0.75, linked and 0.82 or 0.8, linked and 1 or 0.8)
                renderField(row.spellID, row.idHover, e, "spellID", "Unavailable", 0.75, 0.8, 0.8)
                renderField(row.spellName, row.nameHover, e, "spellName", "Name unavailable", 1, 0.82, 0.4)
            end
        end
        empty:SetShown(first == 0)
        status:SetText(first > 0 and (math.max(1,first-pageSize+1) .. "–" .. first .. " of " .. #entries) or "")
        newer:SetEnabled(first < #entries)
        older:SetEnabled(first > pageSize)
        clear:SetEnabled(#entries > 0)
        rendered = revision
        journalRevision = journal.revision
    end
    local function page(delta)
        local first = math.min(#entries, math.max(1, (newest or #entries) + delta * pageSize))
        if first == #entries then newest = nil else newest = first end
        refresh()
    end
    newer = ui.Button(panel, "Newer", 0, 0, 80, function() page(1) end)
    older = ui.Button(panel, "Older", 0, 0, 80, function() page(-1) end)
    newer:ClearAllPoints()
    newer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 12)
    older:ClearAllPoints()
    older:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 12)
    local popupKey = "AZEROTHFIELDBOOK_CLEAR_COMBAT_LOG"
    if StaticPopupDialogs then
        StaticPopupDialogs[popupKey] = {
            text = "Clear this character's entire Combat Log? This removes all recorded observations from the log.",
            button1 = "Clear", button2 = CANCEL or "Cancel",
            OnAccept = function()
                if ns.InitializationBlocked or not opened or not view:IsVisible() then return end
                for i = #entries, 1, -1 do entries[i] = nil end
                liveFields = {}
                for key in pairs(recent) do recent[key] = false end
                revision = revision + 1
                newest = nil
                refresh()
            end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
    end
    clear = ui.Button(panel, "Clear", 0, 0, 80, function()
        if not ns.InitializationBlocked and #entries > 0 and StaticPopup_Show then StaticPopup_Show(popupKey) end
    end)
    clear:ClearAllPoints()
    clear:SetPoint("BOTTOM", panel, "BOTTOM", 0, 12)
    local navigation = book.navigation
    local function layout()
        local height = book:GetHeight() - bottomInset
        if navigation:IsShown() then
            local _, _, _, _, topOffset = navigation:GetPoint(1)
            height = height + topOffset - navigation:GetHeight() - 4
        end
        view:SetHeight(height)
        panel:SetHeight(height)
        pageSize = math.max(1, math.floor((height - 44 - 36) / rowHeight))
        for i = #rows + 1, pageSize do addRow(i) end
        refresh()
    end
    local function resizeIfOpen()
        if opened then layout() end
    end
    navigation:HookScript("OnSizeChanged", resizeIfOpen)
    navigation:HookScript("OnShow", resizeIfOpen)
    navigation:HookScript("OnHide", resizeIfOpen)
    book:HookScript("OnSizeChanged", resizeIfOpen)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 and newer:IsEnabled() then page(1)
        elseif delta < 0 and older:IsEnabled() then page(-1) end
    end)
    local function position()
        local eased = progress * progress * (3 - 2 * progress)
        panel:ClearAllPoints()
        panel:SetPoint("LEFT", view, "LEFT", -width * (1 - eased), 0)
    end
    view:SetScript("OnUpdate", function(_, elapsed)
        local target = opened and 1 or 0
        if progress ~= target then
            progress = math.max(0, math.min(1, progress + (opened and 1 or -1) * elapsed / 0.18))
            position()
        end
        if opened and (rendered ~= revision or journalRevision ~= journal.revision) then refresh() end
        if not opened and progress == 0 then view:Hide() end
    end)
    ui.Close(panel):SetScript("OnClick", function() opened = false end)
    view:SetScript("OnHide", function()
        if StaticPopup_Hide then StaticPopup_Hide(popupKey) end
    end)
    section:HookScript("OnHide", function() opened, progress = false, 0; view:Hide() end)
    local toggle = ui.Button(section, "Combat Log", 830, -656, 105, function()
        opened = not opened
        if opened then
            newest = nil
            position()
            layout()
            view:Show()
        end
    end)
    return view, toggle
end
