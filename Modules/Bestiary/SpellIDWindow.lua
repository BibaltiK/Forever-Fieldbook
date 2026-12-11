-- Ephemeral observations only. Secret values go directly to FontStrings, never SavedVariables.
local _, ns = ...
local Tr = ns.Tr
local function paused()
    return ns.InitializationBlocked or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("bestiary")
end
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end
local window = {}
ns.SpellIDWindow = window
BINDING_NAME_FOREVERFIELDBOOK_PIN_CAST = Tr("Pin latest enemy cast")
BINDING_NAME_FOREVERFIELDBOOK_UNPIN_CAST = Tr("Unpin last pinned enemy cast")
local recordedAbility
local creatureLocked
local updateTargetSuppression
local targetSuppressed = false
local function suppressed(candidate)
    return candidate and candidate.suppressionVerified and creatureLocked and creatureLocked(candidate)
end
local db, panel, background
local wasDisplayed
local captureAssignment
local openCreature
local customPosition = false
local rows, seen = {}, { player = {}, target = {} }
local playerDebuffs = {}
local castRows, effectRows = {}, {}
local castSerial = 0
local castTokens, castTokenOrder = {}, {}
local castBars = {}
local castBarOrder = {}
local displayAlpha = 1
local layoutHeight = 44
local auraStatus = { player = "not scanned", target = "not scanned" }
local auraEventSerial = 0
local playerAuraEvents = 0
local lastPlayerAuraEvent = "none received"
local targetAuraEvents, lastTargetAuraEvent = 0, "none received"
local events = CreateFrame("Frame")
local watchedBuff
local function stopBuffWatch()
    watchedBuff = nil
    events:SetScript("OnUpdate", nil)
end
local function public(value) return not (issecretvalue and issecretvalue(value)) end
local function validID(value)
    return public(value) and type(value)=="number" and value>0 and value<=2147483647 and value==math.floor(value)
end
local function bottomAnchor(point,relativePoint,x,y,height)
    local fraction=point:find("TOP",1,true) and 1 or (point:find("BOTTOM",1,true) and 0 or 0.5)
    local bottom=point:find("LEFT",1,true) and "BOTTOMLEFT" or (point:find("RIGHT",1,true) and "BOTTOMRIGHT" or "BOTTOM")
    return bottom,relativePoint,x,y-height*fraction
end
local function layout()
    if not panel then return end
    local count,height=0,0
    local ordered = {}
    for _, row in ipairs(castRows) do
        if row.observed then ordered[#ordered+1]=row end
    end
    table.sort(ordered,function(a,b) return a.serial<b.serial end)
    for index,row in ipairs(ordered) do
        row.title:SetText(index .. ". " .. row.castTitle .. (row.pinned and Tr(Tr(" |cff80ccff[Pinned]|r")) or ""))
    end
    for index=3,5 do
        if effectRows[index] then ordered[#ordered+1]=effectRows[index] end
    end
    for _, row in ipairs(ordered) do
        if row.observed then
            row.body:ClearAllPoints()
            row.body:SetPoint("TOPLEFT",panel,"TOPLEFT",0,-48-height)
            row.body:SetSize(330,row.hasCaster and 68 or 52)
            height=height+(row.hasCaster and 72 or 56)
            row.body:Show();count=count+1
        else row.body:Hide() end
    end
    layoutHeight=count==0 and 44 or 50+height
    panel:SetSize(330,layoutHeight)
end
local function readableTable(value)
    return public(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end
local function read(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok then return value end
end
local function accessibleTable(value)
    if not public(value) or type(value) ~= "table" then return false end
    if type(canaccesstable) == "function" then
        local allowed = read(canaccesstable, value)
        return public(allowed) and allowed == true
    end
    return readableTable(value)
end
local function targetUnit(unit)
    if not public(unit) or type(unit) ~= "string" then return false end
    if unit == "target" then return true end
    local same = read(UnitIsUnit, unit, "target")
    return public(same) and same == true
end
local function npcGUID(unit)
    if not public(unit) or type(unit) ~= "string" or unit == "" then return end
    local controlled = read(UnitPlayerControlled, unit)
    if not public(controlled) or controlled ~= false then return end
    local guid = read(UnitGUID, unit)
    if public(guid) and type(guid) == "string" and guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-%d+%-") then return guid end
end
local function npcTarget()
    local exists = read(UnitExists, "target")
    local player = read(UnitIsPlayer, "target")
    local controlled = read(UnitPlayerControlled, "target")
    return public(exists) and public(player) and public(controlled)
        and exists == true and player == false and controlled == false and npcGUID("target") ~= nil
end
local function enemyTarget()
    local exists = read(UnitExists, "target")
    local enemy = read(UnitIsEnemy, "player", "target")
    local controlled = read(UnitPlayerControlled, "target")
    return public(exists) and public(enemy) and public(controlled)
        and exists == true and enemy == true and controlled == false and npcGUID("target") ~= nil
end
local function clear(row)
    row.observed = nil
    row.pinned=nil
    if row.hovered and GameTooltip then GameTooltip:Hide() end
    row.hovered=nil
    row.rawID=nil;row.rawName=nil;row.token=nil
    row.candidate=nil;row.assignmentSaved=nil
    row.portraitPending=nil;row.portraitRetryUntil=nil
    if row.portraitButton then
        row.portraitButton:Hide();row.portrait:SetTexture(nil)
        if row.portraitHovered and GameTooltip then GameTooltip:Hide() end
        row.portraitHovered=nil
    end
    row.id:SetText(""); row.name:SetText(""); row.effect:SetText("")
    if row.caster then row.caster:SetText("") end
    row.body:Hide()
    layout()
end
local function text(parent, x, y, width, template)
    local value = parent:CreateFontString(nil, "OVERLAY", textFont(template or "GameFontHighlightSmall"))
    value:SetPoint("TOPLEFT", x, y); value:SetSize(width, 14); value:SetJustifyH("LEFT")
    return value
end
local function restrictedColours(row)
    for _,field in ipairs({"id","name","effect","caster"}) do
        local colour=row.normalColours and row.normalColours[field]
        if colour then
            if db.highlightRestrictedData and row.restrictedFields and row.restrictedFields[field] then
                row[field]:SetTextColor(1,0.4,0.7)
            else row[field]:SetTextColor(unpack(colour)) end
        end
    end
end
local function castTooltip(row, owner)
    if not GameTooltip or not row.observed then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if not (ns.SetObservedSpellTooltip and ns.SetObservedSpellTooltip(GameTooltip, row.rawID, row.rawName, owner, "ANCHOR_RIGHT")) then
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.candidate and row.candidate.name or row.castTitle)
    elseif row.candidate then GameTooltip:AddLine(row.candidate.name, 1, 0.82, 0.4) end
    if row.candidate and row.candidate.description then
        GameTooltip:AddLine(Tr(row.candidate.description), 0.7, 0.7, 0.7, true)
    end
    if row.pinned then
        GameTooltip:AddLine(Tr("Pinned. This cast stays until you unpin it."), 0.5, 0.82, 1, true)
        if row.candidate then GameTooltip:AddLine(Tr("Left-click: open this creature in the Bestiary."),1,1,1,true) end
        GameTooltip:AddLine(Tr("Right-click: unpin and restart the timer. Right-click again to remove."), 1, 1, 1, true)
        local pinned=0
        for _,slot in ipairs(castRows) do if slot.pinned then pinned=pinned+1 end end
        if pinned==4 then
            GameTooltip:AddLine(Tr("All four slots are pinned. Clear one to capture another cast."), 1, 0.82, 0.4, true)
        end
    else
        GameTooltip:AddLine(Tr("Left-click: pin this cast and capture the next in another slot."), 1, 1, 1, true)
        GameTooltip:AddLine(Tr("Right-click: remove this slot."), 1, 1, 1, true)
        if not db.spellIDWindowIndefinite then
            GameTooltip:AddLine(Tr("Unpinned observations expire after two minutes."), 0.7, 0.7, 0.7, true)
        end
    end
    if row.candidate then
        GameTooltip:AddLine(Tr("Ctrl+Click: open this creature in the Bestiary."), 0.7, 0.7, 0.7, true)
    end
    if validID(row.rawID) then
        GameTooltip:AddLine(string.format(Tr("Enter Spell ID %s in the Bestiary to record the ability."), row.rawID), 0.7, 0.7, 0.7, true)
    else
        GameTooltip:AddLine(Tr("This spell ID is restricted. Enter the displayed ID manually in the Bestiary."), 1, 0.82, 0.4, true)
    end
    GameTooltip:Show()
end
local function portraitTooltip(row)
    if row.isCast then castTooltip(row,row.portraitButton);return end
    if not GameTooltip or not row.candidate then return end
    GameTooltip:SetOwner(row.portraitButton, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.candidate.name)
    if row.assignmentSaved then
        GameTooltip:AddLine(Tr("Assigned to this creature in the Bestiary."), 0.5, 1, 0.5, true)
        GameTooltip:AddLine(Tr("Left-click: open this creature in the Bestiary."),1,1,1,true)
    else
        GameTooltip:AddLine(row.candidate.description and Tr(row.candidate.description) or Tr("Your target when this effect was detected. The caster is unverified."), 1, 0.82, 0.4, true)
        if row.candidate.casterName then GameTooltip:AddLine(string.format(Tr("Cast by: %s"), row.candidate.casterName), 0.7, 0.7, 0.7, true) end
        if validID(row.rawID) then
            GameTooltip:AddLine(string.format(Tr("Click to assign Spell ID %s to this creature in the Bestiary."), row.rawID), 1, 1, 1, true)
        else
            GameTooltip:AddLine(Tr("This spell ID is restricted. Enter the displayed ID manually in the Bestiary."), 1, 0.82, 0.4, true)
        end
    end
    GameTooltip:AddLine(Tr("Ctrl+Click: open this creature in the Bestiary."), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end
local function pin(row)
    if not row.observed or row.pinned then return false end
    row.pinned=true
    layout()
    if row.portraitHovered then portraitTooltip(row)
    elseif row.hovered then castTooltip(row,row.body) end
    return true
end
local function createPortrait(row)
    local button = CreateFrame("Button", nil, row.body)
    row.portraitButton = button
    button:SetSize(42, 42);button:SetPoint("TOPRIGHT", row.body, "TOPRIGHT", -9, -8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function circle(size, r, g, b, layer)
        local texture = button:CreateTexture(nil, "BACKGROUND", nil, layer)
        texture:SetSize(size, size);texture:SetPoint("CENTER");texture:SetColorTexture(r, g, b, 1)
        if button.CreateMaskTexture and texture.AddMaskTexture then
            local mask = button:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(texture);texture:AddMaskTexture(mask)
        end
        return texture
    end
    circle(44, 0.20, 0.12, 0.055, -2)
    row.portraitRing = circle(42, 0.67, 0.43, 0.19, -1)
    circle(38, 0.035, 0.025, 0.015, 0)
    row.portrait = button:CreateTexture(nil, "ARTWORK")
    row.portrait:SetSize(38, 38);row.portrait:SetPoint("CENTER")
    if button.CreateMaskTexture and row.portrait.AddMaskTexture then
        local mask = button:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(row.portrait);row.portrait:AddMaskTexture(mask)
    end
    row.portraitUnknown = text(button, 0, -11, 42, "GameFontNormalLarge")
    row.portraitUnknown:SetJustifyH("CENTER");row.portraitUnknown:SetText("?")
    row.portraitLevel = text(button, 25, -31, 22, "GameFontNormalSmall")
    row.portraitLevel:SetJustifyH("CENTER")
    button:SetScript("OnEnter", function() row.portraitHovered=true;portraitTooltip(row) end)
    button:SetScript("OnLeave", function() row.portraitHovered=nil;if GameTooltip then GameTooltip:Hide() end end)
    button:SetScript("OnMouseDown", function() row.dragged=nil end)
    button:SetScript("OnClick", function(_, mouseButton)
        if row.isCast or mouseButton == "RightButton" or IsShiftKeyDown() then
            row.body:GetScript("OnMouseUp")(row.body, mouseButton)
        elseif mouseButton == "LeftButton" and row.observed and row.candidate and not paused() then
            if row.assignmentSaved or IsControlKeyDown and IsControlKeyDown() then
                if openCreature then openCreature(row.candidate) end
            elseif not row.assignmentSaved and row.candidate.assign() then
                row.assignmentSaved=true
                row.casterLabel:SetText(Tr(Tr("Saved:")))
                row.portraitRing:SetColorTexture(0.35, 0.75, 0.35, 1)
                if row.portraitHovered then portraitTooltip(row) end
            end
        end
    end)
    button:Hide()
end
local function loadPortrait(row)
    local candidate=row.candidate
    if not row.portraitPending or not candidate then return end
    local unit=candidate.unit or "target"
    local guid=read(UnitGUID,unit)
    if not public(guid) or type(guid)~="string" or guid=="" or guid~=candidate.guid then return end
    if type(IsUnitModelReadyForUI)=="function" then
        local ready=read(IsUnitModelReadyForUI,unit)
        if not public(ready) or ready~=true then return end
    end
    -- A successful native call does not guarantee a texture was supplied.
    -- Clear first and keep the fallback until public texture metadata exists.
    row.portrait:SetTexture(nil)
    row.portrait:Hide();row.portraitUnknown:Show()
    local ok=false
    if type(SetPortraitTexture)=="function" then ok=pcall(SetPortraitTexture,row.portrait,unit) end
    local after=read(UnitGUID,unit)
    local texture=read(row.portrait.GetTexture,row.portrait)
    local supplied=public(texture) and (type(texture)=="string" and texture~=""
        or type(texture)=="number" and texture>0)
    if ok and public(after) and after==candidate.guid and supplied then
        row.portraitPending=nil;row.portraitRetryUntil=nil
        row.portrait:Show();row.portraitUnknown:Hide()
    else row.portrait:SetTexture(nil) end
end
local function showCandidate(row, candidate)
    row.title:SetSize(candidate and 260 or 310, 14)
    row.name:SetSize(candidate and 260 or 310, 14)
    row.effect:SetSize(candidate and 106 or 156, 14)
    row.caster:SetSize(candidate and 205 or 255, 14)
    row.casterLabel:SetText(candidate and Tr(candidate.label or "Target:") or Tr("Cast by:"))
    if not candidate then return end
    row.candidate=candidate
    row.assignmentSaved=candidate.recorded==true
    row.portraitRing:SetColorTexture(0.67, 0.43, 0.19, 1)
    row.portraitUnknown:Show()
    row.portrait:Hide()
    -- Retry slow native loads for five seconds, then wait for a portrait event.
    -- Every attempt verifies the captured GUID; completed portraits stay frozen.
    row.portraitPending=true;row.portraitRetryUntil=GetTime()+5
    loadPortrait(row)
    row.portraitLevel:SetText(candidate.level or "")
    row.portraitButton:Show()
end
local function updateFade(delta)
    local hasData = false
    for _, row in ipairs(rows) do if row.observed then hasData = true; break end end
    local fading = db.spellIDWindowAutoFade == true and not hasData
    if fading then displayAlpha = math.max(0, displayAlpha - delta / 0.3)
    else displayAlpha = 1 end
    panel:SetAlpha(displayAlpha)
    panel:EnableMouse(not db.spellIDWindowLocked and not fading)
end
local function setup()
    if panel then return end
    panel = CreateFrame("Frame", "ForeverFieldbookSpellIDWindow", UIParent)
        if ns.UIScale then ns.UIScale:Register(panel) end
    panel:SetSize(330, 44); panel:SetFrameStrata("LOW")
    panel:SetClampedToScreen(true); panel:SetMovable(true)
    if panel.SetClampRectInsets then panel:SetClampRectInsets(0,0,0,0) end
    panel:EnableMouse(true); panel:RegisterForDrag("LeftButton")
    background = panel:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(); background:SetColorTexture(0, 0, 0, 0.35)
    text(panel, 10, -9, 310, "GameFontNormalSmall"):SetText(Tr("Last observed spell IDs"))
    panel.hint = text(panel, 10, -27, 310)
    panel.hint:SetTextColor(0.6, 0.6, 0.6)
    panel:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and IsShiftKeyDown() then
            db.displaySpellIDWindow = false
            window:ApplySettings()
        end
    end)
    panel:SetScript("OnDragStart", function(self)
        if not db.spellIDWindowLocked then self:StartMoving() end
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        point,relativePoint,x,y=bottomAnchor(point,relativePoint,x,y,layoutHeight)
        self:ClearAllPoints();self:SetPoint(point,UIParent,relativePoint,x,y)
        db.spellIDWindowPosition = { point = point, relativePoint = relativePoint, x = x, y = y }
        customPosition = true
    end)
    local titles = { Tr("Enemy cast"), Tr("Enemy instant cast"), Tr("Debuff on you"), Tr("Buff on target"), Tr("Loss of Control on you") }
    for index, kind in ipairs({ 1, 1, 1, 1, 3, 4, 5 }) do
        local row = {isCast=kind==1,isLossOfControl=kind==5}
        rows[index] = row
        if kind==1 then castRows[#castRows+1]=row else effectRows[kind]=row end
        row.body = CreateFrame("Frame", nil, panel)
        row.body:SetSize(330,68)
        text(row.body, 10, -16, 52):SetText(Tr("Spell ID:"))
        row.id = text(row.body, 65, -16, 92)
        row.effect = text(row.body, 164, -16, 156)
        row.name = text(row.body, 10, -32, 310)
        row.title=text(row.body,10,0,310,"GameFontNormalSmall");row.title:SetText(titles[kind])
        row.casterLabel=text(row.body,10,-48,52);row.casterLabel:SetText(Tr("Cast by:"))
        row.caster=text(row.body,65,-48,255)
        row.caster:SetTextColor(0.7,0.7,0.7)
        row.body:EnableMouse(true);row.body:RegisterForDrag("LeftButton")
        row.body:SetScript("OnMouseDown",function() row.dragged=nil end)
        row.body:SetScript("OnDragStart",function()
            if not db.spellIDWindowLocked then row.dragged=true;panel:StartMoving() end
        end)
        row.body:SetScript("OnDragStop",function() panel:GetScript("OnDragStop")(panel) end)
        row.body:SetScript("OnEnter",function()
            if not row.observed or not GameTooltip then return end
            row.hovered=true
            if row.isCast then castTooltip(row,row.body)
            else
                GameTooltip:SetOwner(row.body,"ANCHOR_RIGHT")
                if not (ns.SetObservedSpellTooltip and ns.SetObservedSpellTooltip(GameTooltip,row.rawID,row.rawName,row.body,"ANCHOR_RIGHT")) then
                    GameTooltip:SetOwner(row.body,"ANCHOR_RIGHT")
                    GameTooltip:SetText(titles[kind])
                    if not public(row.rawName) or type(row.rawName)=="string" then GameTooltip:AddLine(row.rawName,1,1,1,true) end
                end
                GameTooltip:Show()
            end
        end)
        row.body:SetScript("OnLeave",function() row.hovered=nil;if GameTooltip then GameTooltip:Hide() end end)
        row.body:SetScript("OnMouseUp",function(_,button)
            if row.dragged then row.dragged=nil;return end
            if paused() then return end
            if button=="RightButton" then
                if row.isCast and row.pinned then
                    row.pinned=nil;row.observed=GetTime()
                    layout();updateFade(0)
                    if row.hovered then castTooltip(row,row.body)
                    elseif row.portraitHovered then castTooltip(row,row.portraitButton) end
                    return
                end
                local token=row.token
                local dismissedID=validID(row.rawID) and row.rawID or nil
                row.dismissedToken=token
                row.dismissedID=dismissedID
                clear(row);updateFade(0)
            elseif button=="LeftButton" and IsShiftKeyDown() then
                db.displaySpellIDWindow=false;window:ApplySettings()
            elseif button=="LeftButton" and row.isCast and row.observed then
                if row.pinned or IsControlKeyDown and IsControlKeyDown() then
                    if row.candidate and openCreature then openCreature(row.candidate) end
                else
                    pin(row)
                end
            elseif button=="LeftButton" and row.observed and row.assignmentSaved and row.candidate then
                if openCreature then openCreature(row.candidate) end
            end
        end)
        clear(row)
    end
    for _, row in ipairs(rows) do createPortrait(row) end
    local elapsed = 0
    panel:SetScript("OnUpdate", function(_, delta)
        if paused() then return end
        elapsed = elapsed + delta
        if elapsed >= 0.25 then
            elapsed = 0
            updateTargetSuppression()
            if not db.spellIDWindowIndefinite then
                for _, row in ipairs(rows) do
                    if row.observed and not row.pinned and GetTime() - row.observed >= 120 then clear(row) end
                end
            end
            for _, row in ipairs(rows) do
                if row.observed and not row.pinned and row.candidate then
                    if suppressed(row.candidate) then
                        clear(row)
                        if not row.isCast then seen = { player = {}, target = {} } end
                    elseif validID(row.rawID) and recordedAbility and recordedAbility(row.candidate, row.rawID)
                        and not (row.isLossOfControl and row.candidate.recorded) then clear(row) end
                end
            end
            for _,row in ipairs(rows) do
                if row.observed and row.portraitPending and row.portraitRetryUntil
                    and GetTime()<=row.portraitRetryUntil then loadPortrait(row) end
            end
        end
        updateFade(delta)
    end)
    if ns.WindowFocus then ns.WindowFocus:Register(panel, "LOW") end
end
function window:SetAssignmentCapture(callback)
    captureAssignment = callback
end
function window:SetRecordedAbilityCheck(callback)
    recordedAbility = callback
end
function window:SetCreatureLockedCheck(callback)
    creatureLocked = callback
end
function window:SetCreatureOpener(callback)
    openCreature = callback
end
function window:PinLatestCast()
    if not db or db.displaySpellIDWindow==false or paused() then return false end
    for _,row in ipairs(castRows) do
        if row.observed and not row.pinned then return pin(row) end
    end
    return false
end
function window:UnpinLastCast()
    if not db or db.displaySpellIDWindow==false or paused() then return false end
    local latest
    for _,row in ipairs(castRows) do
        if row.observed and row.pinned and (not latest or row.serial>latest.serial) then latest=row end
    end
    if not latest then return false end
    latest.dismissedToken=latest.token
    latest.dismissedID=validID(latest.rawID) and latest.rawID or nil
    clear(latest);updateFade(0)
    return true
end
function ForeverFieldbookPinLatestCast() return window:PinLatestCast() end
function ForeverFieldbookUnpinLastCast() return window:UnpinLastCast() end
local function candidateFor(unit, spellID, kind, expectedGUID, description, label)
    if not captureAssignment or not public(unit) or type(unit) ~= "string" or unit == "" then return end
    if not public(expectedGUID) then return end
    if unit == "target" and (type(expectedGUID) ~= "string" or expectedGUID == "") then return end
    local candidate = captureAssignment(unit, spellID, kind)
    if not candidate or expectedGUID and candidate.guid ~= expectedGUID then return end
    candidate.description, candidate.label = description, label
    -- Buffs belong to the identified recipient; debuffs require their actual
    -- source, never the fallback target offered for manual assignment.
    candidate.suppressionVerified = kind == "cast" or kind == "buff" or kind == "debuff" and label == "Cast by:"
    return candidate
end
updateTargetSuppression = function()
    local candidate
    if not paused() and npcTarget() then
        candidate = candidateFor("target", nil, "cast", read(UnitGUID, "target"))
    end
    targetSuppressed = suppressed(candidate) and true or false
    if panel then
        panel.hint:SetText(targetSuppressed and Tr("Suppressed target") or Tr("Cast: click to pin / Right-click: remove"))
        if targetSuppressed then panel.hint:SetTextColor(1, 0.15, 0.15)
        else panel.hint:SetTextColor(0.6, 0.6, 0.6) end
    end
end
local function present(index, id, name, effect, caster, token, candidate, creatureGUID)
    local isCast = index==1 or index==2
    -- Only positively attributed observations can use the creature's lock.
    if suppressed(candidate) then return false,"locked" end
    if public(id) and (type(id) ~= "number" or id <= 0) then return end
    if isCast and ns.BestiaryCombatLog then
        ns.BestiaryCombatLog:Cast(caster, id, name, creatureGUID, token)
    end
    if db.displaySpellIDWindow == false then return false,"suppressed" end
    local matching
    if isCast and token then
        for _, slot in ipairs(castRows) do
            if slot.observed and slot.token==token then matching=slot;break end
        end
    end
    local duplicate = matching or isCast and token and castTokens[token]
    if matching and matching.pinned then return false,"suppressed" end
    -- A recorded LOC is still an active effect on the player. Retain its
    -- caster portrait/action while the normal creature-lock gate remains above.
    if validID(id) and candidate and recordedAbility and recordedAbility(candidate, id)
        and not (index==5 and candidate.recorded) then
        if matching then clear(matching);updateFade(0) end
        return false,"suppressed"
    end
    -- Late public evidence can replace an opaque ID for the same public cast
    -- token, without adding a slot or extending the original expiry.
    if duplicate and not (matching and validID(id) and not validID(matching.rawID)) then return false,"suppressed" end
    local row = effectRows[index]
    if isCast then
        row=matching
        if not row then
            -- Keep exactly one live slot. Only pinning advances capture; a
            -- cleared hole does not create a second live slot beside it.
            for _, slot in ipairs(castRows) do
                if slot.observed and not slot.pinned then row=slot;break end
            end
            if not row then
                for _, slot in ipairs(castRows) do
                    if not slot.observed then row=slot;break end
                end
            end
        end
        if not row then return false,"suppressed" end -- All four slots are pinned.
    end
    local observed=matching and matching.observed
    if token and row.dismissedToken==token then return false,"suppressed" end
    row.dismissedToken=nil;row.dismissedID=nil
    clear(row)
    if not pcall(row.id.SetText, row.id, id) then return end
    -- Never concatenate, compare, measure or read back these potentially secret fields.
    pcall(row.name.SetText, row.name, name)
    pcall(row.effect.SetText, row.effect, effect)
    caster = candidate and candidate.name or caster
    if not row.normalColours then
        row.normalColours={id={1,1,1},name={1,1,1},effect={1,1,1},caster={0.7,0.7,0.7}}
    end
    row.restrictedFields={id=not public(id),name=not public(name),effect=not public(effect),caster=not public(caster)}
    restrictedColours(row)
    row.hasCaster=not public(caster) or (type(caster)=="string" and caster~="" and caster~="Unknown")
    row.casterLabel:SetShown(row.hasCaster);row.caster:SetShown(row.hasCaster)
    if row.hasCaster then
        local shown=pcall(row.caster.SetText,row.caster,caster)
        if not shown then row.hasCaster=false;row.casterLabel:Hide();row.caster:Hide() end
    end
    row.rawID=id;row.rawName=name;row.token=token
    showCandidate(row, candidate)
    if isCast then
        if not matching then castSerial=castSerial+1;row.serial=castSerial end
        row.castTitle=index==2 and Tr("Enemy instant cast") or Tr("Enemy cast")
        if token then
            castTokens[token]=validID(id) and id or true
            if not duplicate then
                castTokenOrder[#castTokenOrder+1]=token
                if #castTokenOrder>32 then castTokens[table.remove(castTokenOrder,1)]=nil end
            end
        end
    end
    row.observed = observed or GetTime()
    row.body:Show()
    layout()
    updateFade(0)
    return true
end
local function castToken(guid, bar)
    if public(guid) and type(guid)=="string" and validID(bar) then
        return "cast:" .. guid .. ":" .. bar
    end
end
-- LOC owns its event/deduplication path. Keep a separate row so an unrelated
-- harmful aura or the window's event order cannot overwrite the LOC evidence.
function window:ObserveLossOfControl(id, name, effect, caster, token, candidate)
    if not db or db.displaySpellIDWindow == false or paused() then return false end
    if not validID(id) then return false end
    local shown, reason = present(5, id, name or Tr("Name unavailable"), effect, caster, token, candidate)
    return shown or reason == "suppressed"
end
local function auraField(aura, key) return aura[key] end
local function savePlayerDebuff(scan, key, added, instance, id, name, caster, guid)
    local log = ns.BestiaryCombatLog
    if not log then return end
    -- A public instance also joins the control-effect observer. Without one,
    -- match readable spells from the scan and the event by caster and count.
    local logKey
    if public(instance) and type(instance) == "number" then
        logKey = "aura:player:" .. instance
    elseif validID(id) or public(name) and type(name) == "string" and name ~= "" then
        local spell = validID(id) and ("id:" .. id) or ("name:" .. name)
        local group = (guid or "") .. ":" .. spell
        local counts = added and scan.added or scan.enumerated
        counts[group] = (counts[group] or 0) + 1
        key = group .. ":" .. counts[group]
    end
    local row = scan.rows[key] or (logKey or not added) and playerDebuffs[key]
    if not row or logKey and (validID(id) and row.spellID ~= id
        or not row.spellName and public(name) and type(name) == "string" and name ~= ""
        or guid and not row.creatureID or not row.creature and public(caster) and type(caster) == "string") then
        row = log:Record(caster, id, name, logKey, guid, "debuff")
    end
    scan.rows[key] = row
end
local function checkWatchedBuff(targetGUID, accept)
    local watch = watchedBuff
    local lookup = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(lookup) ~= "function" then return end
    local ok, aura = pcall(lookup, "target", watch.name, "HELPFUL")
    if not ok or not accessibleTable(aura) then
        watch.status = ok and "no readable match on this target" or "named aura query unavailable"
        return
    end
    local guid = read(UnitGUID, "target")
    if not public(targetGUID) or type(targetGUID) ~= "string" or not targetGUID:match("^Creature%-")
        or not public(guid) or guid ~= targetGUID then return end
    watch.status = "match returned without eligible, readable evidence"
    accept(aura, "watch", true, true)
end
local function scanAuras(unit, updates, forceDisplay, watchOnly)
    if unit == "target" and not npcTarget() then
        seen.target = {}
        auraStatus.target = "target excluded (absent, player, player-controlled or identity unavailable)"
        if watchedBuff then watchedBuff.status = "waiting for an identifiable NPC target" end
        return
    end
    local C_UnitAuras = C_UnitAuras or {}
    local targetGUID = read(UnitGUID, "target")
    local updated = {}
    local changed = accessibleTable(updates) and read(auraField, updates, "updatedAuraInstanceIDs")
    if accessibleTable(changed) then
        for _, id in ipairs(changed) do
            if public(id) and type(id) == "number" then updated[id] = true end
        end
    end
    local current = {}
    local debuffScan = unit == "player" and {rows={}, enumerated={}, added={}} or nil
    local filter = unit == "player" and "HARMFUL" or "HELPFUL"
    local returned, displayed, unchanged, additions = 0, 0, 0, 0
    local problem
    local path = "index"
    local slotFailure
    local unmatchedSlots
    local function failure(label, errorValue)
        if public(errorValue) and type(errorValue) == "string" then
            return label .. ": " .. errorValue:gsub("[\r\n]", " "):gsub("|", ""):sub(1, 240)
        end
        return label .. " (error text unavailable)"
    end
    local function accept(aura, key, added, named)
        returned = returned + 1
        if not public(aura) or type(aura) ~= "table" then
            problem = "aura table unavailable"
            return
        end
        -- issecrettable also flags accessible tables whose fields produce secrets.
        -- Check access permission instead; text fields still go only to SetText.
        if not accessibleTable(aura) then problem = "aura table access denied"; return end
        local ok, spellID = pcall(auraField, aura, "spellId")
        if not ok then
            problem = "aura field access failed"
            if unit ~= "player" then return end
            spellID = nil
        end
        if named and not validID(spellID) then return end
        local instance = read(auraField, aura, "auraInstanceID")
        local name = read(auraField, aura, "name")
        local effect = read(auraField, aura, "dispelName")
        local source = read(auraField, aura, "sourceUnit")
        local caster, sourceGUID
        if unit == "player" then
            sourceGUID = npcGUID(source)
            if sourceGUID and source == "target" and (not public(targetGUID) or sourceGUID ~= targetGUID) then sourceGUID = nil end
            if sourceGUID then
                caster = read(UnitName, source)
                local guid = read(UnitGUID, source)
                if not public(guid) or guid ~= sourceGUID then caster, sourceGUID = nil, nil end
            end
        elseif not public(source) then
            -- The helpful aura and its recipient are still observed when the ID or caster is restricted.
            source = nil
        elseif source ~= nil and not npcGUID(source) then
            if type(source) ~= "string" or source == "" or source == "player" or source == "pet" or source == "vehicle" then return end
            local guid = read(UnitGUID, source)
            local player, controlled = read(UnitIsPlayer, source), read(UnitPlayerControlled, source)
            if public(guid) and guid ~= nil or public(player) and player == true or public(controlled) and controlled == true then return end
            source = nil -- A source token can disappear between the aura update and the lookup.
        end
        -- Public slots track enumeration even when auraInstanceID is secret.
        -- Use public instance identity when available to distinguish slot reuse.
        local identity = true
        local hasInstance = public(instance) and type(instance) == "number"
        if hasInstance then
            identity = instance
            key = "instance:" .. instance
            if unit == "target" and not validID(spellID) then
                -- Revisit this buff when its ID first becomes readable. Keep any earlier readable observation.
                identity = current[key] or seen.target[key] or true
            end
        else
            key = path .. ":" .. key
            if validID(spellID) then identity = spellID end
            if identity == true and public(name) and type(name) == "string" then identity = name end
            if not added and unmatchedSlots and (unmatchedSlots[identity] or 0) > 0 then
                unmatchedSlots[identity] = unmatchedSlots[identity] - 1
                unchanged = unchanged + 1
                return
            end
        end
        if debuffScan then
            savePlayerDebuff(debuffScan, key, added, instance, spellID, name, caster, sourceGUID)
            if not sourceGUID then
                if not hasInstance then current[key] = identity end
                return
            end
        end
        current[key] = identity
        local matchesWatch = unit == "target" and watchedBuff and validID(spellID)
            and (named or public(name) and name == watchedBuff.name)
        local fresh = added or seen[unit][key] ~= identity or matchesWatch
        if fresh or forceDisplay or (hasInstance and updated[instance]) then
            local candidate
            if unit == "target" then
                caster = source and read(UnitName, source)
                candidate=candidateFor("target", spellID, "buff", targetGUID,
                    Tr("This buff was observed on this creature. Another unit may have cast it."), "Target:")
                if candidate and public(caster) and type(caster) == "string" and caster ~= "" then candidate.casterName=caster end
            else
                candidate=candidateFor(source, spellID, "debuff", sourceGUID,
                    Tr("This creature was identified as the source of the debuff on you."), "Cast by:")
                if not candidate then
                    candidate=candidateFor("target", spellID, "debuff", targetGUID,
                        Tr("Your target when this debuff was detected. The caster is unverified."), "Target:")
                end
            end
            if unit == "target" and ns.BestiaryCombatLog and fresh and not suppressed(candidate) then
                local logKey
                if hasInstance then
                    logKey = "aura:target:" .. instance
                    if public(targetGUID) and type(targetGUID) == "string" then
                        logKey = logKey .. ":" .. targetGUID
                    end
                end
                local entry = ns.BestiaryCombatLog:Record(read(UnitName, "target"), spellID, name, logKey, targetGUID, "buff")
                if matchesWatch and entry then
                    local watch = watchedBuff
                    stopBuffWatch()
                    local recipient = entry.creature or string.format(Tr("NPC %s"), entry.creatureID or "?")
                    local message = string.format(Tr("Buff on %s — %s (spell ID %s) saved."), recipient, watch.name, spellID)
                    watch.say(message)
                    local combatTab = COMBATLOG or ChatFrame2
                    if combatTab and combatTab ~= DEFAULT_CHAT_FRAME then
                        read(combatTab.AddMessage, combatTab, "|cff80d0ffFFB:|r " .. message)
                    end
                end
            end
            local shown,reason=present(unit == "player" and 3 or 4, spellID, name, effect,caster,"aura:"..unit..":"..key,candidate)
            if shown then
                displayed = displayed + 1
            elseif reason=="locked" then
                unchanged=unchanged+1
                current[key]=nil -- Allow the still-present aura after unlocking.
            elseif reason=="suppressed" then unchanged=unchanged+1
            else
                problem = "aura ID absent or SetText rejected"
                current[key] = nil -- Retry on the next observation.
            end
        else unchanged = unchanged + 1 end
    end
    if watchOnly then
        checkWatchedBuff(targetGUID, accept)
        -- Preserve normal enumeration state. The same public instance shares a saved row.
        for key, identity in pairs(current) do seen.target[key] = identity end
        return
    end
    local completed = true
    if type(C_UnitAuras.GetAuraSlots) == "function" and type(C_UnitAuras.GetAuraDataBySlot) == "function" then
        path = "slots"
        local function pack(...) return { n = select("#", ...), ... } end
        local token
        completed = false
        for page = 1, 16 do
            local result = pack(pcall(C_UnitAuras.GetAuraSlots, unit, filter, 32, token))
            if not result[1] then
                slotFailure = failure("aura slot query failed", result[2])
                problem = slotFailure
                break
            end
            for index = 3, result.n do
                local slot = result[index]
                if public(slot) and type(slot) == "number" then
                    accept(read(C_UnitAuras.GetAuraDataBySlot, unit, slot), slot)
                else problem = "aura slot unavailable" end
            end
            token = result[2]
            if not public(token) then problem = "aura continuation unavailable"; break end
            if token == nil then completed = true; break end
        end
        if not completed and not problem then problem = "aura page limit reached" end
    else completed = false end
    -- Enumerating slots does not guarantee their aura data was readable. A nil
    -- or inaccessible slot result must not prevent the indexed fallback.
    if path == "slots" and problem then slotFailure = slotFailure or problem end
    if not completed or problem then
        path = slotFailure and "index fallback" or "index"
        completed = false
        if type(C_UnitAuras.GetAuraDataByIndex) == "function" then
            -- Keep slot-only observations. For auras without a public instance,
            -- consume only as many matching index results as slots already supplied.
            if slotFailure then
                for key, identity in pairs(current) do
                    if key:match("^slots:") then
                        unmatchedSlots = unmatchedSlots or {}
                        unmatchedSlots[identity] = (unmatchedSlots[identity] or 0) + 1
                    end
                end
            end
            problem = nil
            for index = 1, 255 do
                local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
                if not ok then problem = failure("aura index query failed", aura); break end
                if public(aura) and aura == nil then completed = true; break end
                accept(aura, index)
            end
            if not completed and not problem then problem = "aura index limit reached" end
        else problem = "aura index API unavailable" end
    end
    -- The event can carry a short-lived aura which enumeration no longer
    -- returns (or cannot read). Give additions precedence over the full scan.
    -- Polarity must be public; never mistake a player buff for a debuff.
    local eventStatus = "no additions"
    -- An update can identify just one changed instance, even when a full scan missed it.
    if type(C_UnitAuras.GetAuraDataByAuraInstanceID) == "function" then
        for id in pairs(updated) do
            local observed = current["instance:" .. id]
            local debuff = debuffScan and debuffScan.rows["instance:" .. id]
            if not observed or unit == "target" and observed ~= id
                or debuff and (not debuff.spellID or not debuff.spellName or not debuff.creatureID) then
                local aura = read(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, id)
                if accessibleTable(aura) then
                    local polarity = read(auraField, aura, unit == "target" and "isHelpful" or "isHarmful")
                    local instance = read(auraField, aura, "auraInstanceID")
                    if public(polarity) and polarity == true and public(instance) and instance == id then
                        accept(aura, "instance:" .. id)
                    end
                end
            end
        end
    end
    local addedAuras = accessibleTable(updates) and read(auraField, updates, "addedAuras")
    if accessibleTable(addedAuras) then
        eventStatus = "accessible additions"
        auraEventSerial = auraEventSerial + 1
        for index, aura in ipairs(addedAuras) do
            local polarity = accessibleTable(aura) and read(function()
                if unit == "player" then return aura.isHarmful end
                return aura.isHelpful
            end)
            if public(polarity) and polarity == true then
                additions = additions + 1
                accept(aura, "event:" .. auraEventSerial .. ":" .. index, true)
            elseif not public(polarity) then
                eventStatus = "addition polarity restricted"
            end
        end
    elseif not public(updates) or updates ~= nil then
        eventStatus = "addition data unavailable"
    end
    if unit == "target" and watchedBuff then checkWatchedBuff(targetGUID, accept) end
    if debuffScan then playerDebuffs = debuffScan.rows end
    if completed then seen[unit] = current end
    auraStatus[unit] = "path=" .. path .. "; returned=" .. returned .. "; displayed=" .. displayed .. "; unchanged=" .. unchanged
        .. "; event additions=" .. additions
        .. "; " .. eventStatus
        .. (slotFailure and ("; " .. slotFailure) or "")
        .. (problem and problem ~= slotFailure and ("; " .. problem) or "")
end

function window:WatchBuff(name, say)
    if not db or paused() then say(Tr("Enable the Bestiary to watch a buff.")); return end
    if name == "" then
        say(watchedBuff and string.format(Tr("Watching %s: %s."), watchedBuff.name, watchedBuff.status)
            or Tr("Use /fieldbook watchbuff followed by the buff's name as it appears in game."))
        return
    end
    if name:lower() == "off" then stopBuffWatch(); say(Tr("Buff watch stopped.")); return end
    if #name > 150 or name:find("[|%c]") then say(Tr("Enter the plain in-game buff name.")); return end
    if not ns.BestiaryCombatLog then say(Tr("The Bestiary combat log is unavailable.")); return end
    stopBuffWatch()
    watchedBuff = {name=name, say=say, status="waiting for a readable match"}
    if not C_UnitAuras or type(C_UnitAuras.GetAuraDataBySpellName) ~= "function" then
        watchedBuff.status = "listening for target aura updates (named lookup unavailable)"
        say(string.format(Tr("Watching target aura updates for %s. /fieldbook watchbuff off cancels."), name))
        scanAuras("target")
        return
    end
    local elapsed = 0
    events:SetScript("OnUpdate", function(_, delta)
        if paused() then stopBuffWatch(); return end
        elapsed = elapsed + delta
        if elapsed < 1 then return end
        elapsed = 0
        scanAuras("target", nil, false, true)
    end)
    say(string.format(Tr("Watching target NPCs for %s until its ID is saved. /fieldbook watchbuff off cancels."), name))
    scanAuras("target", nil, false, true)
end

local function observeCast()
    if not enemyTarget() then return end
    local guid = read(UnitGUID, "target")
    local ok, name, _, _, _, _, _, _, _, id, bar = pcall(UnitCastingInfo, "target")
    if ok and (not public(name) or name ~= nil) then
        if public(bar) and type(bar) == "number" and not castBars[bar] then
            castBars[bar] = true; castBarOrder[#castBarOrder + 1] = bar
            if #castBarOrder > 32 then castBars[table.remove(castBarOrder, 1)] = nil end
        end
        local candidate=candidateFor("target", id, "cast", guid, Tr("This creature was observed casting the spell."), "Cast by:")
        present(1, id, name,nil,read(UnitName,"target"),castToken(guid,bar),candidate,guid)
        return true
    end
    local channelOK, channelName, _, _, _, _, _, _, channelID, _, _, channelBar = pcall(UnitChannelInfo, "target")
    if channelOK and (not public(channelName) or channelName ~= nil) then
        if public(channelBar) and type(channelBar) == "number" and not castBars[channelBar] then
            castBars[channelBar] = true; castBarOrder[#castBarOrder + 1] = channelBar
            if #castBarOrder > 32 then castBars[table.remove(castBarOrder, 1)] = nil end
        end
        local candidate=candidateFor("target", channelID, "cast", guid, Tr("This creature was observed channeling the spell."), "Cast by:")
        present(1, channelID, channelName,nil,read(UnitName,"target"),castToken(guid,channelBar),candidate,guid)
        return true
    end
end
events:SetScript("OnEvent", function(_, event, unit, second, id, bar)
    if paused() then return end
    if not db or db.displaySpellIDWindow == false and not ns.BestiaryCombatLog then return end
    if event == "UNIT_PORTRAIT_UPDATE" then
        if not public(unit) or type(unit)~="string" then return end
        for _,row in ipairs(rows) do
            if row.observed and row.portraitPending and row.candidate
                and unit==(row.candidate.unit or "target") then loadPortrait(row) end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        updateTargetSuppression();updateFade(0)
        seen.target = {}; castBars = {}; castBarOrder = {}
        scanAuras("target"); observeCast()
    elseif event == "PLAYER_ENTERING_WORLD" then
        updateTargetSuppression();updateFade(0)
        seen = { player = {}, target = {} }; castBars = {}; castBarOrder = {}
        scanAuras("player"); scanAuras("target"); observeCast()
    elseif event == "PLAYER_REGEN_ENABLED" then
        scanAuras("player"); scanAuras("target")
    elseif event == "UNIT_AURA" then
        if public(unit) and unit == "player" then
            playerAuraEvents = playerAuraEvents + 1
            scanAuras("player", second)
            lastPlayerAuraEvent = auraStatus.player
        elseif targetUnit(unit) then
            targetAuraEvents = targetAuraEvents + 1
            scanAuras("target", second)
            lastTargetAuraEvent = auraStatus.target
        end
    elseif targetUnit(unit) and enemyTarget() then
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            local guid = read(UnitGUID, "target")
            if public(bar) and type(bar) == "number" and castBars[bar] then return end
            if observeCast() then return end -- Channels may report success as they begin.
            local info = C_Spell and read(C_Spell.GetSpellInfo, id)
            local instant = readableTable(info) and public(info.castTime) and info.castTime == 0
            local name = C_Spell and read(C_Spell.GetSpellName, id)
            -- Unclassified successes remain casts; SENT alone never proves an instant succeeded.
            local candidate=candidateFor("target", id, "cast", guid, Tr("This creature was observed casting the spell."), "Cast by:")
            present(instant and 2 or 1, id, name, instant and nil or Tr("Succeeded"),read(UnitName,"target"),castToken(guid,bar),candidate,guid)
            if ns.BestiaryCombatLog then ns.BestiaryCombatLog:Idle(guid) end
        else observeCast() end
    end
end)
function window:ApplySettings()
    if not db then return end
    setup()
    for _,row in ipairs(rows) do restrictedColours(row) end
    if ns.AuraTooltipSnapshot then ns.AuraTooltipSnapshot:ApplySettings() end
    panel:StopMovingOrSizing()
    panel:SetMovable(not db.spellIDWindowLocked)
    panel.afbPinned=db.spellIDWindowLocked
    panel:EnableMouse(not db.spellIDWindowLocked)
    updateTargetSuppression()
    background:SetColorTexture(0, 0, 0, db.spellIDWindowAlpha)
    events:UnregisterAllEvents()
    local display = db.displaySpellIDWindow ~= false
    local redisplay = display and wasDisplayed == false
    wasDisplayed = display
    if db.displaySpellIDWindow == false or paused() then
        panel:Hide()
        for _, row in ipairs(rows) do clear(row) end
        castTokens,castTokenOrder={},{};castSerial=0
        castBars = {}; castBarOrder = {}
        if paused() or not ns.BestiaryCombatLog then
            stopBuffWatch()
            seen = { player = {}, target = {} }
            return
        end
    end
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("UNIT_PORTRAIT_UPDATE")
    events:RegisterUnitEvent("UNIT_AURA", "player", "target")
    events:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_EMPOWER_START" }) do
        events:RegisterUnitEvent(event, "target")
    end
    panel:SetShown(display)
    scanAuras("player", nil, redisplay); scanAuras("target", nil, redisplay)
    updateFade(0)
end
function window:AnchorToBook(book)
    if panel and book and not customPosition then
        panel:ClearAllPoints()
        panel:SetPoint("BOTTOMRIGHT",book,"BOTTOMLEFT",-6,0)
    end
end

function window:Initialize(settings)
    stopBuffWatch()
    playerDebuffs = {}
    db = settings
    db.spellIDWindowBlacklist=nil -- Retired: restricted IDs cannot be filtered reliably.
    db.displaySpellIDWindow = db.displaySpellIDWindow ~= false
    db.spellIDWindowLocked = db.spellIDWindowLocked == true
    db.spellIDWindowIndefinite = db.spellIDWindowIndefinite == true
    db.spellIDWindowAlpha = math.max(0, math.min(1, tonumber(db.spellIDWindowAlpha) or 0.35))
    setup()
    for _, row in ipairs(rows) do clear(row);row.dismissedToken=nil;row.dismissedID=nil end
    castTokens,castTokenOrder={},{};castSerial=0
    seen = { player = {}, target = {} }; castBars = {}; castBarOrder = {}
    panel:ClearAllPoints()
    local position = db.spellIDWindowPosition
    customPosition = false
    local points = { TOP=true, BOTTOM=true, LEFT=true, RIGHT=true, CENTER=true,
        TOPLEFT=true, TOPRIGHT=true, BOTTOMLEFT=true, BOTTOMRIGHT=true }
    if type(position) == "table" and points[position.point] and points[position.relativePoint]
        and type(position.x) == "number" and type(position.y) == "number" then
        local point,relativePoint,x,y=bottomAnchor(position.point,position.relativePoint,position.x,position.y,286)
        panel:SetPoint(point, UIParent, relativePoint,x,y)
        db.spellIDWindowPosition={point=point,relativePoint=relativePoint,x=x,y=y}
        customPosition = true
    else
        panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 30, 100)
        self:AnchorToBook(ForeverFieldbookBestiary)
    end
    if ns.AuraTooltipSnapshot then
        ns.AuraTooltipSnapshot:Initialize(db, panel, function(unit, kind)
            if unit == "player" and kind == "debuff" then return Tr(Tr("Debuff on you")) end
            if kind == "buff" and targetUnit(unit) and npcTarget() then return Tr(Tr("Buff on target")) end
        end)
    end
    self:ApplySettings()
    if db.displaySpellIDWindow and not paused() then observeCast() end
end

function window:Report(say)
    say("ID window player debuffs: " .. auraStatus.player)
    say("ID window player UNIT_AURA events=" .. playerAuraEvents .. "; last event: " .. lastPlayerAuraEvent)
    say("ID window enabled=" .. tostring(db and db.displaySpellIDWindow ~= false))
    say("ID window target buffs: " .. auraStatus.target)
    say("Target UNIT_AURA events=" .. targetAuraEvents .. "; last event: " .. lastTargetAuraEvent)
    if watchedBuff then say("Named buff watch: " .. watchedBuff.name .. " — " .. watchedBuff.status .. ".") end
    if ns.AuraTooltipSnapshot then ns.AuraTooltipSnapshot:Report(say) end
end
