local _, ns = ...
local Tr = ns.Tr
local log = {}
ns.BestiaryCombatLog = log

-- Saved rows contain only public values and restriction flags. Opaque values
-- are held separately for native rendering and never enter the character DB.
local entries, liveFields, recent, keys, fallback = {}, {}, {}, {}, {}
local nextKey, revision = 1, 0
local settings, missingNames
local function public(value) return not (issecretvalue and issecretvalue(value)) end
local function available(value)
    return not public(value) or value ~= nil and value ~= ""
end
local kinds = {cast="Enemy cast", buff="Buff on creature", debuff="Debuff on you", link="Linked spell",
    control="Control effect on you", interrupted="Your interrupted spell", encounter="Encounter summary", recap="Death recap damage"}
local targetUnits = {"target", "mouseover", "targettarget"}
local targetLabels = {target="Selected target", mouseover="Mouseover", targettarget="Target's target"}
local function read(fn, ...)
    if type(fn) == "function" then
        local ok, value = pcall(fn, ...)
        if ok then return value end
    end
end
local function creatureIDFromGUID(guid)
    if public(guid) and type(guid) == "string" then
        return tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    end
end
-- Only the native tooltip receives the supplied identifier. Never inspect its contents.
function ns.SetObservedSpellTooltip(tooltip, id, name, owner, anchor)
    if not public(id) or (type(id) == "number" and id > 0) then
        local shown = read(tooltip.SetSpellByID, tooltip, id)
        if public(shown) and shown == true then return true end
    end
    if not public(name) or type(name) ~= "string" or name == "" then return false end
    -- A failed native lookup can hide the tooltip and release its owner.
    if owner then tooltip:SetOwner(owner, anchor) end
    local shown = read(tooltip.SetSpellByID, tooltip, name)
    if not public(shown) or shown ~= true then return false end
    tooltip:AddLine(Tr("Name match only. The exact spell variant is unverified."), 1, 0.82, 0.4, true)
    return true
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
            or entry.spellID ~= nil and type(entry.spellID) ~= "number"
            or entry.effect ~= nil and type(entry.effect) ~= "string"
            or entry.school ~= nil and type(entry.school) ~= "number"
            or entry.kind ~= nil and not kinds[entry.kind]
            or entry.sessionID ~= nil and type(entry.sessionID) ~= "number" then return false end
        for _, unit in ipairs(targetUnits) do
            if entry[unit] ~= nil and type(entry[unit]) ~= "string"
                or entry[unit.."ID"] ~= nil and type(entry[unit.."ID"]) ~= "number" then return false end
        end
        count = count + 1
    end
    return count == length
end

function log:Initialize(db)
    settings = db
    missingNames = {}
    db.combatLog = db.combatLog or {}
    entries = db.combatLog
    liveFields, recent, keys, fallback = setmetatable({}, {__mode="k"}), {}, {}, {}
    nextKey, revision = 1, revision + 1
    if ns.BestiaryCombatFeed then ns.BestiaryCombatFeed:Reset() end
end

-- The meter can return the same sessions after a UI reload. Keep receipt markers
-- for exactly the sessions it still retains, even if the player clears the drawer.
function log:RetainMeterSessions(retained)
    local sessions = settings and settings.combatLogMeterSessions
    if not sessions then return end
    for sessionID in pairs(sessions) do
        if not retained[sessionID] then sessions[sessionID] = nil end
    end
end

function log:SpellNameLoaded(id)
    if not public(id) or type(id) ~= "number" or not missingNames or not missingNames[id] then return end
    local name = read(C_Spell and C_Spell.GetSpellName, id)
    if not public(name) or type(name) ~= "string" or name == "" then return end
    for entry in pairs(missingNames[id]) do
        if entry.spellID == id and not entry.spellName then
            entry.spellName, entry.spellNameRestricted = name, nil
            if liveFields[entry] then liveFields[entry].spellName = nil end
            revision = revision + 1
        end
    end
    missingNames[id] = nil
end
local function watchMissingName(entry)
    local id = entry.spellID
    if not id or entry.spellName or not missingNames then return end
    local waiting = missingNames[id]
    local request = not waiting
    if not waiting then
        waiting = setmetatable({}, {__mode="k"})
        missingNames[id] = waiting
    end
    if waiting[entry] then return end
    waiting[entry] = true
    log:SpellNameLoaded(id)
    if request and missingNames[id] then read(C_Spell and C_Spell.RequestLoadSpellData, id) end
end

function log:Encounter(creature, npcID, spellID, sessionID)
    if not settings or not sessionID then return end
    local sessions = settings.combatLogMeterSessions or {}
    local seen = sessions[sessionID] or {}
    local key = npcID .. ":" .. spellID
    if seen[key] then return end
    local row = self:Record(creature, spellID, nil, nil, nil, "encounter", npcID)
    if row then
        row.sessionID = sessionID
        seen[key], sessions[sessionID], settings.combatLogMeterSessions = true, seen, sessions
    end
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
        if type(value) ~= ((field == "spellID" or field == "school") and "number" or "string") then return false end
        entry[field], entry[flag] = value, nil
        local live = liveFields[entry]
        if live then
            live[field] = nil
            if not next(live) then liveFields[entry] = nil end
        end
    end
    return true
end

function log:Field(entry, field)
    if entry[field.."Restricted"] and liveFields[entry] then return liveFields[entry][field] end
    return entry[field]
end

function log:ControlDetails(entry, effect, school)
    if not entry then return end
    local effectAdded = capture(entry, "effect", effect)
    if capture(entry, "school", school) or effectAdded then revision = revision + 1 end
end

function log:SnapshotTargets(entry)
    for _, unit in ipairs(targetUnits) do
        local guid = read(UnitGUID, unit)
        capture(entry, unit, read(UnitName, unit))
        entry[unit.."ID"] = creatureIDFromGUID(guid)
    end
end

function log:Record(creature, id, name, key, creatureGUID, kind, npcID, message)
    if ns.InitializationBlocked then return end
    if public(id) and (type(id) ~= "number" or id <= 0) then
        if not available(name) then return end
        id = nil
    end
    local entry = key and recent[key]
    if entry == false then return end -- Already cleared during this observation.
    if entry and type(key) == "string" then
        local sameID = entry.spellID and public(id) and entry.spellID == id
        if not sameID and (entry.kind=="control" and kind=="debuff" or entry.kind=="debuff" and kind=="control") then
            -- An aura can apply a distinct control spell. A shared instance alone
            -- cannot turn one effect's readable identity into the other's.
            key = key .. ":" .. kind
            entry = recent[key]
        end
        if entry and entry.spellID and public(id) and type(id)=="number" and entry.spellID~=id then
            key = key .. ":spell:" .. id
            entry = recent[key]
        end
        if entry == false then return end
    end
    local creatureID = (not entry or not entry.creatureID) and (npcID or creatureIDFromGUID(creatureGUID))
    if (not entry or not entry.spellID and public(id)) and not available(name) and available(id)
        and C_Spell and C_Spell.GetSpellName then
        local ok, result = pcall(C_Spell.GetSpellName, id)
        if ok then name = result end
    end
    local added = not entry
    if added then
        entry = { time = message and message.time or date("%Y-%m-%d %H:%M:%S"), kind = kind }
        if message then
            for _, unit in ipairs(targetUnits) do
                capture(entry, unit, self:Field(message, unit))
                entry[unit.."ID"] = message[unit.."ID"]
            end
        elseif kind ~= "encounter" and kind ~= "recap" then
            self:SnapshotTargets(entry)
        end
        entries[#entries + 1] = entry
        if key then
            local old = keys[nextKey]
            if old then recent[old] = nil end
            keys[nextKey], recent[key] = key, entry
            nextKey = nextKey % 128 + 1
        end
    end
    if kind == "control" and entry.kind ~= kind then entry.kind = kind; revision = revision + 1 end
    if creatureID then entry.creatureID = creatureID end
    local idChanged = capture(entry, "spellID", id)
    local nameChanged = capture(entry, "spellName", name)
    local creatureChanged = capture(entry, "creature", creature)
    if idChanged or added then watchMissingName(entry) end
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
    return self:Record(creature, id, name, token, guid, "cast")
end

function log:Idle(guid)
    if not public(guid) or type(guid) ~= "string" then return end
    for _, state in ipairs(fallback) do
        if state.guid == guid then state.ended = state.ended or GetTime(); return end
    end
end

function log:CreateDrawer(section, book, journal, selectCreature, reviewSpell)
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
    local title = ui.Label(panel, Tr("Combat Log"), 14, -12, 115, "GameFontNormalLarge")
    local feed, showLive = ns.BestiaryCombatFeed, false
    local function field(x, y, w, style)
        local f = ui.Label(panel, "", x, y, w, style or "GameFontHighlightSmall")
        f:SetWordWrap(false)
        return f
    end
    local rows, pageSize = {}, 0
    local function hasPage(id)
        return id and journal:GetCreatureName(id) and not journal:IsFactionAffiliated(id)
    end
    local function canReview(e)
        return reviewSpell and e and e.kind ~= "interrupted"
            and (public(e.spellID) and type(e.spellID) == "number" or public(e.spellName) and type(e.spellName) == "string")
            and hasPage(e.creatureID)
    end
    local function detail(label, value)
        if not available(value) then return end
        if GameTooltip.AddDoubleLine then
            pcall(GameTooltip.AddDoubleLine, GameTooltip, label, value, 0.7, 0.7, 0.7, 1, 1, 1)
        end
    end
    local function unitDetail(label, name, npcID)
        if npcID then
            if not available(name) then detail(label, string.format(Tr("NPC %s"), npcID)); return end
            label = string.format(Tr("%s (NPC %s)"), label, npcID)
        end
        detail(label, name)
    end
    local function showEvidence(control)
        local e = control.entry
        if not e or not GameTooltip then return end
        GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
        local id, name = log:Field(e, "spellID"), log:Field(e, "spellName")
        if e.kind == "message" then
            GameTooltip:SetText(Tr("Blizzard combat log"))
            GameTooltip:AddLine(e.message, 1, 1, 1, true)
        elseif not ns.SetObservedSpellTooltip(GameTooltip, id, name, control, "ANCHOR_RIGHT") then
            GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
            if control.restricted then
                GameTooltip:SetText(string.format(Tr("%s restricted"), control.fieldLabel))
                GameTooltip:AddLine(Tr("WoW restricted this field when the ability was observed. Only readable values survive a reload."), 1, 1, 1, true)
            elseif available(name) then GameTooltip:SetText(name)
            else GameTooltip:SetText(Tr(kinds[e.kind] or "Spell observation")) end
        end
        if kinds[e.kind] then GameTooltip:AddLine(Tr(kinds[e.kind]), 1, 0.82, 0.4) end
        detail(Tr("Observed spell ID"), id)
        local creatureLabel = e.kind == "buff" and Tr("Buff on") or e.kind == "interrupted" and Tr("Interrupted by") or Tr("Creature")
        unitDetail(creatureLabel, log:Field(e, "creature"), e.creatureID)
        detail(Tr("Effect on you"), log:Field(e, "effect"))
        local mask = log:Field(e, "school")
        if available(mask) and (not public(mask) or mask ~= 0) then
            local school
            if public(mask) then school = read(GetSchoolString, mask) end
            if available(school) then detail(Tr("Locked school"), school) else detail(Tr("School mask"), mask) end
        end
        for _, unit in ipairs(targetUnits) do
            unitDetail(Tr(targetLabels[unit]), log:Field(e, unit), e[unit.."ID"])
        end
        detail((e.kind == "encounter" or e.kind == "recap") and Tr("Summary received") or Tr("Observed"), e.time)
        detail(Tr("Combat session"), e.sessionID)
        if control.review and canReview(e) then GameTooltip:AddLine(Tr("Click to review this spell in the ability editor."), 0.5, 0.82, 1, true) end
        GameTooltip:Show()
    end
    local function hideRestriction(control)
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(control) then GameTooltip:Hide() end
    end
    local function hitArea(x, y, width, label, clickable)
        local control = CreateFrame(clickable and "Button" or "Frame", nil, panel)
        control:SetPoint("TOPLEFT", x, y)
        control:SetSize(width, 16)
        control.fieldLabel = label
        control:EnableMouse(true)
        control:SetScript("OnEnter", showEvidence)
        control:SetScript("OnLeave", hideRestriction)
        control:SetScript("OnHide", hideRestriction)
        return control
    end
    local function linkedSpellID(link)
        if not public(link) or type(link) ~= "string" then return end
        local id = tonumber(link:match("^spell:(%d+):") or link:match("^spell:(%d+)$"))
        if id and id > 0 and id <= 2147483647 then return id end
    end
    local function addRow(i)
        local y = -44 - (i - 1) * rowHeight
        rows[i] = {time=field(14,y,142), creature=field(160,y,158,"GameFontHighlight"),
            idLabel=field(14,y-16,18), spellID=field(32,y-16,66), spellName=field(101,y-16,217),
            idHover=hitArea(32,y-16,66,Tr("Spell ID"),true), nameHover=hitArea(101,y-16,217,Tr("Spell name"),true)}
        for _, button in ipairs({rows[i].idHover, rows[i].nameHover}) do
            button.review = true
            button:SetScript("OnClick",function(self)
                if not ns.InitializationBlocked and canReview(self.entry) then reviewSpell(self.entry) end
            end)
        end
        rows[i].idLabel:SetText(Tr("ID"))
        rows[i].time:SetTextColor(0.68, 0.67, 0.62)
        rows[i].spellName:SetTextColor(1, 0.82, 0.4)
        local link = hitArea(160,y,158,Tr("Creature name"),true)
        link:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        link:SetScript("OnClick", function(self)
            if not ns.InitializationBlocked and hasPage(self.creatureID) then selectCreature(self.creatureID) end
        end)
        rows[i].link = link
        if feed then
            local body = hitArea(14, y-13, 304, Tr("Combat message"))
            body:SetHeight(26)
            local sentence = ui.Label(body, "", 0, 0, 304, "GameFontHighlightSmall")
            sentence:SetHeight(26)
            sentence:SetWordWrap(true)
            sentence:SetJustifyV("TOP")
            body.sentence = sentence
            rows[i].liveBody = body
            if body.SetHyperlinksEnabled then
                body:SetHyperlinksEnabled(true)
                body:SetScript("OnHyperlinkEnter", function(self, linkData)
                    local id = linkedSpellID(linkData)
                    if id and GameTooltip and GameTooltip.SetHyperlink then
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetHyperlink(linkData)
                        detail(Tr("Linked spell ID"), id)
                        local saved = self.entry and self.entry.savedLinks and self.entry.savedLinks[id]
                        GameTooltip:AddLine(saved and Tr("Saved in the combat log.") or Tr("Click to save this spell ID."), 0.5, 0.82, 1)
                        GameTooltip:Show()
                    end
                end)
                body:SetScript("OnHyperlinkClick", function(self, linkData, _, button)
                    local id, message = linkedSpellID(linkData), self.entry
                    if button ~= "LeftButton" or not id or not message or message.kind ~= "message"
                        or ns.InitializationBlocked or message.savedLinks and message.savedLinks[id] then return end
                    if log:Record(nil, id, nil, nil, nil, "link", nil, message) then
                        message.savedLinks = message.savedLinks or {}
                        message.savedLinks[id] = true
                        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then
                            GameTooltip:AddLine(string.format(Tr("Saved spell ID %s."), id), 0.5, 0.82, 1)
                            GameTooltip:Show()
                        end
                    end
                end)
                body:SetScript("OnHyperlinkLeave", hideRestriction)
            end
        end
    end
    local empty = ui.Label(panel, Tr("No abilities recorded."), 14, -44, 300)
    local status = field(201, -16, 94)
    status:SetJustifyH("RIGHT")
    local newest, rendered, progress, opened = nil, -1, 0, false
    local journalRevision
    local newer, older, clear
    local function renderField(font, control, e, fieldName, placeholder, r, g, b)
        control.entry = e
        control.restricted = e[fieldName .. "Restricted"] == true
        control:SetShown(true)
        if control.restricted then
            font:SetTextColor(1, 0.55, 0.78)
            font:SetText(Tr("Restricted"))
            local live = liveFields[e]
            if live and not public(live[fieldName]) then
                pcall(font.SetFormattedText, font, Tr("* %s"), live[fieldName])
            end
        else
            font:SetTextColor(r, g, b)
            font:SetText(e[fieldName] or placeholder)
        end
    end
    local function range()
        if showLive then return feed.first, feed.last end
        return 1, #entries
    end
    local function renderLive(row, e)
        row.spellID:Hide(); row.spellName:Hide(); row.idLabel:Hide()
        row.idHover:Hide(); row.nameHover:Hide()
        row.time:SetText(e.time:sub(-8))
        local unit = available(log:Field(e,"target")) and "target" or "mouseover"
        local name = log:Field(e,unit)
        local targetID = e[unit.."ID"]
        row.link.creatureID = hasPage(targetID) and targetID or nil
        row.link:SetShown(row.link.creatureID ~= nil)
        row.creature:SetText("")
        row.creature:SetTextColor(0.75,0.8,0.8)
        if available(name) then
            pcall(row.creature.SetFormattedText, row.creature, unit == "target" and Tr("Target: %s") or Tr("Mouseover: %s"), name)
        end
        local body = row.liveBody
        body.entry = e
        if e.kind == "message" then
            if not pcall(body.sentence.SetText, body.sentence, e.message) then body.sentence:SetText(Tr("Combat message restricted")) end
            return
        end
        local label = e.spellName
        if not available(label) then label = e.effect end
        body.sentence:SetText(Tr("Control effect on you"))
        if available(e.spellID) and available(label) then
            if pcall(body.sentence.SetFormattedText, body.sentence, Tr("Control on you: %s  (ID %s)"), label, e.spellID) then return end
        end
        if available(label) and pcall(body.sentence.SetFormattedText, body.sentence, Tr("Control on you: %s"), label) then return end
        if available(e.spellID) then pcall(body.sentence.SetFormattedText, body.sentence, Tr("Control on you: Spell ID %s"), e.spellID) end
    end
    local function refresh()
        local low, high = range()
        if newest and newest < low then newest = math.min(high, low + pageSize - 1) end
        local first = math.min(high, math.max(low, newest or high))
        for i, row in ipairs(rows) do
            local e = i <= pageSize and (showLive and feed.entries or entries)[first-i+1] or nil
            -- A recycled hover must never continue showing the previous spell or creature.
            for _, control in ipairs({row.link, row.idHover, row.nameHover, row.liveBody}) do
                if control.entry ~= e then hideRestriction(control); control.entry = e end
            end
            for _, f in pairs(row) do f:SetShown(e ~= nil) end
            local linked = e and hasPage(e.creatureID)
            row.link.creatureID = linked and e.creatureID or nil
            if e and showLive then renderLive(row, e)
            elseif e then
                if row.liveBody then row.liveBody:Hide() end
                watchMissingName(e)
                local kindLabel = e.kind == "buff" and Tr("Buff on") or kinds[e.kind] and Tr(kinds[e.kind])
                row.time:SetText(kindLabel and (e.time:sub(-8) .. "  " .. kindLabel) or e.time)
                renderField(row.creature, row.link, e, "creature", e.kind=="interrupted" and Tr("Unknown interrupter") or (e.kind=="debuff" or e.kind=="control") and Tr("Unknown source") or Tr("Unknown creature"),
                    linked and 0.5 or 0.75, linked and 0.82 or 0.8, linked and 1 or 0.8)
                renderField(row.spellID, row.idHover, e, "spellID", Tr("Unavailable"), 0.75, 0.8, 0.8)
                renderField(row.spellName, row.nameHover, e, "spellName", Tr("Name unavailable"), 1, 0.82, 0.4)
            end
        end
        empty:SetText(showLive and Tr("Waiting for Blizzard combat messages. Use /fieldbook log to check the filter.") or Tr("No abilities recorded."))
        empty:SetShown(high < low)
        status:SetText(high >= low and string.format(Tr("%s–%s of %s"), math.max(1,first-low-pageSize+2), first-low+1, high-low+1) or "")
        newer:SetEnabled(first < high)
        older:SetEnabled(first-low+1 > pageSize)
        clear:SetShown(not showLive)
        clear:SetEnabled(#entries > 0)
        rendered = showLive and feed.revision or revision
        journalRevision = journal.revision
    end
    local function page(delta)
        local low, high = range()
        local first = math.min(high, math.max(low, (newest or high) + delta * pageSize))
        if first == high then newest = nil else newest = first end
        refresh()
    end
    newer = ui.Button(panel, Tr("Newer"), 0, 0, 80, function() page(1) end)
    if feed then
        local switch
        switch = ui.Button(panel, Tr("Live feed"), 117, -8, 84, function()
            showLive, newest = not showLive, nil
            switch:SetText(showLive and Tr("Saved spells") or Tr("Live feed"))
            title:SetText(showLive and Tr("Live feed") or Tr("Combat Log"))
            refresh()
        end)
    end
    older = ui.Button(panel, Tr("Older"), 0, 0, 80, function() page(-1) end)
    newer:ClearAllPoints()
    newer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 12)
    older:ClearAllPoints()
    older:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, 12)
    local popupKey = "FOREVERFIELDBOOK_CLEAR_COMBAT_LOG"
    if StaticPopupDialogs then
        StaticPopupDialogs[popupKey] = {
            text = Tr("Clear all saved spell observations from this character's Combat Log?"),
            button1 = Tr("Clear"), button2 = CANCEL or Tr("Cancel"),
            OnAccept = function()
                if ns.InitializationBlocked or not opened or showLive or not view:IsVisible() then return end
                for i = #entries, 1, -1 do
                    liveFields[entries[i]] = nil
                    entries[i] = nil
                end
                if feed then
                    for i = feed.first, feed.last do feed.entries[i].savedLinks = nil end
                end
                missingNames = {}
                for key in pairs(recent) do recent[key] = false end
                revision = revision + 1
                newest = nil
                refresh()
            end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
    end
    clear = ui.Button(panel, Tr("Clear"), 0, 0, 80, function()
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
        if opened and (rendered ~= (showLive and feed.revision or revision) or journalRevision ~= journal.revision) then refresh() end
        if not opened and progress == 0 then view:Hide() end
    end)
    ui.Close(panel):SetScript("OnClick", function() opened = false end)
    view:SetScript("OnHide", function()
        if StaticPopup_Hide then StaticPopup_Hide(popupKey) end
    end)
    section:HookScript("OnHide", function() opened, progress = false, 0; view:Hide() end)
    local toggle = ui.Button(section, Tr("Combat Log"), 830, -656, 105, function()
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
