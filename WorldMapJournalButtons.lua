local _,ns=...
local Tr=ns.Tr

local SIZE,GAP=30,4

-- Find a gap down the left edge in viewport units. Addons can parent their
-- controls to the map, the viewport, or a full-size overlay at another scale.
-- Skip the scrolling canvas entirely: its children are geographic pins.
local function freeSlots(map,viewport,ownButtons,count)
    local offsets={}
    local left,bottom,width,height=viewport:GetRect()
    if not left or width<SIZE+2*GAP or height<SIZE+2*GAP then return offsets end
    local top,scale=bottom+height,viewport:GetEffectiveScale()
    local canvas=map:GetCanvas()
    local intervals={}
    local function collect(parent,depth)
        for _,frame in ipairs({parent:GetChildren()}) do
            if frame~=canvas and not ownButtons[frame] and not frame:IsForbidden() and frame:IsShown() then
                local ok,x,y,w,h=pcall(frame.GetRect,frame)
                if ok and (not canaccessallvalues or canaccessallvalues(x,y,w,h)) and x and w>0 and h>0 then
                    local ratio=frame:GetEffectiveScale()/scale
                    x,y,w,h=x*ratio,y*ratio,w*ratio,h*ratio
                    if x<left+SIZE+2*GAP and x+w>left and y<top and y+h>bottom then
                        if frame==viewport or (w>=width-2*GAP and h>=height-2*GAP) then
                            if depth<3 then collect(frame,depth+1) end
                        else
                            -- OneForAll anchors its button to the lowest shortcut.
                            -- Moving to avoid that button would move it along with us.
                            local readable,_,relativeTo=pcall(frame.GetPoint,frame)
                            if not (readable and (not canaccessallvalues or canaccessallvalues(relativeTo)) and ownButtons[relativeTo]) then
                                intervals[#intervals+1]={top-y-h,top-y}
                            end
                        end
                    end
                end
            end
        end
    end
    collect(map,0)
    table.sort(intervals,function(a,b) return a[1]<b[1] end)
    local offset=GAP
    local function fillUntil(limit)
        while #offsets<count and offset+SIZE+GAP<=limit do
            offsets[#offsets+1]=offset
            offset=offset+SIZE+GAP
        end
    end
    for _,occupied in ipairs(intervals) do
        fillUntil(occupied[1])
        if #offsets==count then return offsets end
        offset=math.max(offset,occupied[2]+GAP)
    end
    fillUntil(height)
    return offsets
end

function ns.InitializeWorldMapJournalButtons(journal,shell)
    local map,viewport,layout,zone
    local ownButtons,active={},{}
    local shortcuts={
        {section="bestiary",name="ForeverFieldbookWorldMapBestiaryButton",subjects="creatures",setting=journal.GetWorldMapBestiaryButton},
        {section="merchants",name="ForeverFieldbookWorldMapMerchantButton",subjects="merchants and services",setting=journal.GetWorldMapMerchantButton},
    }
    local function enabled(shortcut)
        return not ns.InitializationBlocked and shell:IsSectionEnabled(shortcut.section) and shortcut.setting(journal)
    end
    local function currentZone()
        return ns.CreatureLocations.BrowsedZoneName(map:GetMapID())
    end
    local function showingZone(shortcut,name)
        return shell:IsSectionShown(shortcut.section) and shell.sections[shortcut.section].definition.getFilteredZone()==name
    end
    local function hideTooltip(button)
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end
    local function tooltip(button)
        local shortcut=ownButtons[button]
        if not zone or not shortcut then return end
        GameTooltip:SetOwner(button,"ANCHOR_RIGHT")
        GameTooltip:SetText(string.format(Tr("Forever Fieldbook • %s"),Tr(shell.sections[shortcut.section].definition.title)))
        if showingZone(shortcut,zone) then
            GameTooltip:AddLine(string.format(Tr("Already showing %s. Click to close Forever Fieldbook."),zone),1,1,1,true)
        else
            GameTooltip:AddLine(string.format(Tr("Click to see %s recorded in %s."),Tr(shortcut.subjects),zone),1,1,1,true)
        end
        GameTooltip:Show()
    end
    local function place()
        local offsets=freeSlots(map,viewport,ownButtons,#active)
        for i,button in ipairs(active) do
            local offset=offsets[i]
            if offset and offset~=button.lastTop then
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT",viewport,"TOPLEFT",GAP,-offset)
            end
            button.lastTop=offset
            button:SetShown(offset~=nil)
        end
    end
    local function refresh()
        if not layout then return end
        zone=map:IsShown() and currentZone() or nil
        active={}
        for _,shortcut in ipairs(shortcuts) do
            local button=shortcut.button
            if button then
                if zone and enabled(shortcut) then active[#active+1]=button else button:Hide() end
            end
        end
        layout:SetShown(#active>0)
        if #active>0 then
            place()
            for _,button in ipairs(active) do
                if button:IsShown() and GameTooltip:IsOwned(button) then tooltip(button) end
            end
        end
    end
    ns.RefreshWorldMapJournalButtons=refresh
    local function createButton(shortcut)
        local button=CreateFrame("Button",shortcut.name,viewport)
        ownButtons[button]=shortcut
        shortcut.button=button
        button:SetSize(SIZE,SIZE)
        button:SetFrameStrata("HIGH")
        button:RegisterForClicks("LeftButtonUp")
        local icon=button:CreateTexture(nil,"ARTWORK")
        icon:SetSize(21,21)
        icon:SetPoint("CENTER")
        icon:SetTexture(shell.sections[shortcut.section].definition.icon)
        local mask=button:CreateMaskTexture()
        mask:SetAllPoints(icon)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
        icon:AddMaskTexture(mask)
        local border=button:CreateTexture(nil,"OVERLAY")
        border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        border:SetPoint("TOPLEFT")
        border:SetSize(51,51)
        button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
        button:SetScript("OnEnter",tooltip)
        button:SetScript("OnLeave",hideTooltip)
        button:SetScript("OnHide",hideTooltip)
        button:SetScript("OnClick",function()
            local name=enabled(shortcut) and currentZone()
            if not name then return end
            if showingZone(shortcut,name) then
                hideTooltip(button)
                shell:Hide()
                return
            end
            if not shell:ShowSection(shortcut.section,{zone=name}) then return end
            if journal:GetCloseMapOnJournalOpen() then
                HideUIPanel(map)
            else
                hideTooltip(button)
                shell:GetFrame():Raise()
            end
        end)
    end
    local loader=CreateFrame("Frame")
    local function attach()
        map=WorldMapFrame
        if not map or not map.ScrollContainer then return end
        loader:UnregisterEvent("ADDON_LOADED")
        viewport=map.ScrollContainer
        for _,shortcut in ipairs(shortcuts) do
            if shell.sections[shortcut.section] then
                createButton(shortcut)
                ns.RegisterSectionVisibilityListener(shortcut.section,refresh)
            end
        end
        -- Other addons may move or toggle a control while this map stays open.
        -- Keep checking even when every slot is occupied, so the button returns.
        layout=CreateFrame("Frame",nil,viewport)
        local elapsed=0
        layout:SetScript("OnUpdate",function(_,dt)
            elapsed=elapsed+dt
            if elapsed>=0.5 then elapsed=0;place() end
        end)
        map:HookScript("OnShow",refresh)
        map:HookScript("OnHide",refresh)
        hooksecurefunc(map,"OnMapChanged",refresh)
        refresh()
    end
    loader:RegisterEvent("ADDON_LOADED")
    loader:SetScript("OnEvent",attach)
    attach()
end
