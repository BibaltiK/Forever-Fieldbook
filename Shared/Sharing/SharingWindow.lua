local _, ns = ...
local Tr=ns.Tr
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end
local schema=ns.SharingReport

function ns.CreateSharingWindow(journal,engine,getBook)
    local controller={}
    local composer,receiver,names,captured,candidates,chosen,transaction,incoming
    local refreshing=false
    local outcomes={offered=Tr("Checking compatibility"),preflight=Tr("Checking compatibility"),offering=Tr("Awaiting acceptance"),
        accepted=Tr("Awaiting receipt"),committed=Tr("Awaiting receipt"),complete=Tr("Delivered"),received=Tr("Delivered"),
        declined=Tr("Declined"),failed=Tr("Failed"),cancelled=Tr("Cancelled"),unknown=Tr("Delivery unknown"),
        ["delivery unknown"]=Tr("Delivery unknown"),retrying=Tr("Retrying receipt"),unresolved=Tr("Delivery unresolved")}
    local function dateText(value)
        return date and date("%d %b %Y %H:%M",value) or tostring(value)
    end
    local function outcomeText(item)
        return string.format(Tr("%s • %s knowledge spent"),outcomes[item.stage] or Tr("Delivery unknown"),item.knowledge)
    end
    local function applyAppearance(frame)
        if not frame then return end
        local dark=journal:GetDarkMode()
        local brightness=journal:GetBackgroundBrightness()*(dark and 0.34 or 1)
        frame.paper:SetDesaturated(dark)
        frame.paper:SetVertexColor(0.504*brightness,0.504*brightness,(dark and 0.504 or 0.48888)*brightness)
    end
    local function label(parent,text,x,y,width,font)
        local value=parent:CreateFontString(nil,"OVERLAY",textFont(font or "GameFontHighlightSmall"))
        value:SetPoint("TOPLEFT",x,y); value:SetWidth(width); value:SetJustifyH("LEFT")
        value:SetWordWrap(true); value:SetText(text)
        return value
    end
    local function button(parent,text,x,y,width,callback)
        local value=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate"); if ns.TextSize then ns.TextSize:StyleControl(value) end
        value:SetPoint("TOPLEFT",x,y); value:SetSize(width,24); value:SetText(text)
        value:SetScript("OnClick",callback)
        return value
    end
    local function window(name,title,height,width)
        width=width or 520
        local frame=CreateFrame("Frame",name,UIParent,"BackdropTemplate")
        frame:SetSize(width,height); frame:SetPoint("CENTER",getBook and getBook() or UIParent,"CENTER")
        frame:SetFrameStrata("DIALOG"); frame:SetClampedToScreen(true)
        frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
        frame:SetScript("OnDragStart",frame.StartMoving); frame:SetScript("OnDragStop",frame.StopMovingOrSizing)
        frame:SetBackdrop({edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=24})
        frame.paper=frame:CreateTexture(nil,"BACKGROUND")
        frame.paper:SetPoint("TOPLEFT",6,-6); frame.paper:SetPoint("BOTTOMRIGHT",-6,6)
        frame.paper:SetTexture("Interface\\AddOns\\Forever-Fieldbook\\Artwork\\ParchmentBook.png")
        applyAppearance(frame)
        label(frame,title,22,-22,width-70,"GameFontNormalLarge")
        frame.close=CreateFrame("Button",nil,frame,"UIPanelCloseButton")
        frame.close:SetSize(24,24); frame.close:SetPoint("TOPRIGHT",-3,-3)
        frame.close:SetScript("OnClick",function() frame:Hide() end)
        if UIParent.GetWidth and UIParent.GetHeight then
            frame:SetScale(math.min(1,(UIParent:GetWidth()-30)/(width*1.5),(UIParent:GetHeight()-30)/(height*1.5)))
        end
        if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]=name end
        if ns.UIScale then ns.UIScale:Register(frame) end
        frame:Hide()
        return frame
    end
    local function scroll(parent,x,y,width,height)
        local area=CreateFrame("ScrollFrame",nil,parent,"UIPanelScrollFrameTemplate")
        area:SetPoint("TOPLEFT",x,y); area:SetSize(width,height)
        local body=CreateFrame("Frame",nil,area)
        body:SetSize(width-6,height); area:SetScrollChild(body)
        ns.AutoHideScrollBar(area)
        return area,body
    end
    local comparison=engine.comparison and ns.CreateComparisonWindow and ns.CreateComparisonWindow(
        journal,engine,{window=window,label=label,button=button,scroll=scroll,appearance=applyAppearance})
    if comparison then
        function controller:OpenComparison() comparison:Open() end
        function controller:SetComparisonVisibilityCallback(fn) comparison:SetVisibilityCallback(fn) end
    end
    local function basicDetails(value)
        if not value then return "" end
        local level=value.levelMin and (value.levelMin .. (value.levelMax~=value.levelMin and ("–" .. value.levelMax) or "")) or Tr("unknown")
        return string.format(Tr("%s • Level %s\nLocations: %s"),Tr(value.category),level,
            #value.locations>0 and table.concat(value.locations,", ") or Tr("not recorded"))
    end
    local function basicText(value)
        if not value then return "" end
        return "|cffffd124" .. value.name .. "|r |cff999999[#" .. value.creatureID .. "]|r\n" .. basicDetails(value)
    end
    local function place(widget,x,y)
        widget:ClearAllPoints(); widget:SetPoint("TOPLEFT",x,-y)
    end
    local function layoutComposer()
        -- Keep short reports compact; long names, locations and rumour lists
        -- retain bounded scrolling areas instead of pushing controls off-screen.
        local headingHeight=composer.basic:GetStringHeight()
        place(composer.details,0,headingHeight+6)
        local basicHeight=headingHeight+6+composer.details:GetStringHeight()+6
        composer.basicBody:SetHeight(basicHeight)
        composer.basicArea:SetHeight(math.min(112,basicHeight))
        local basicTop=148+composer.lastSent:GetStringHeight()+12
        place(composer.basicArea,24,basicTop)
        local y=basicTop+composer.basicArea:GetHeight()+16
        place(composer.rumourHeading,24,y)
        y=y+composer.rumourHeading:GetStringHeight()+12
        place(composer.rumourArea,24,y)
        local rumourHeight=math.min(166,composer.rumourBody:GetHeight())
        composer.rumourArea:SetHeight(rumourHeight)
        y=y+rumourHeight+18
        place(composer.cost,24,y)
        y=y+composer.cost:GetStringHeight()+12
        place(composer.balance,24,y)
        y=y+composer.balance:GetStringHeight()+16
        place(composer.status,24,y)
        y=y+composer.status:GetStringHeight()+18
        if composer.resolve:IsShown() then
            place(composer.resolve,24,y); y=y+30
        end
        place(composer.send,24,y); place(composer.retry,160,y); place(composer.cancel,324,y)
        composer:SetHeight(y+48)
    end
    local function countChosen()
        local n=0
        for _,enabled in pairs(chosen or {}) do if enabled then n=n+1 end end
        return n
    end
    local function busy()
        return transaction and (transaction.stage=="preflight" or transaction.stage=="offering" or
            transaction.stage=="committed" or transaction.stage=="unknown")
    end
    local function buildComposer()
        if composer then return end
        composer=window("ForeverFieldbookShare",Tr("Share one creature"),650,460)
        composer.afbPreferBookEdge=true
        local book=getBook and getBook()
        if book then
            composer:ClearAllPoints()
            composer:SetPoint("BOTTOMLEFT",book,"BOTTOMRIGHT",6,0)
        end
        label(composer,Tr("Recipient character (include surname)"),24,-60,260)
        composer.recipient=CreateFrame("EditBox",nil,composer,"InputBoxTemplate"); if ns.TextSize then ns.TextSize:StyleControl(composer.recipient) end
        composer.recipient:SetPoint("TOPLEFT",30,-82); composer.recipient:SetSize(390,24)
        composer.recipient:SetAutoFocus(false); composer.recipient:SetMaxLetters(100)
        composer.recipient:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
        -- Some chat-name handlers bypass InsertLink or change keyboard focus
        -- before calling it. Handle the player link before native processing;
        -- retain the insertion hooks for callers that insert a name directly.
        local function insertRecipient(text)
            if not composer:IsShown() or busy() or not composer.recipient:IsEnabled()
                or not composer.recipient:HasFocus() or not IsShiftKeyDown or not IsShiftKeyDown() then return end
            if not schema.Public(text) or type(text)~="string" then return end
            local name=schema.Character(text) or schema.Character(text:match("|Hplayer:([^:|]+)"))
            if not name then return end
            if composer.recipient:GetText()~=name then composer.recipient:SetText(name) end
            return true
        end
        if type(SetItemRef)=="function" then
            local originalSetItemRef=SetItemRef
            SetItemRef=function(link,text,button,...)
                if button=="LeftButton" and schema.Public(link) and type(link)=="string" then
                    local name=link:match("^player:([^:|]+)")
                    if name and insertRecipient(name) then return end
                end
                return originalSetItemRef(link,text,button,...)
            end
        end
        if hooksecurefunc then
            if ChatFrameUtil and type(ChatFrameUtil.InsertLink)=="function" then
                hooksecurefunc(ChatFrameUtil,"InsertLink",insertRecipient)
            end
            if type(ChatEdit_InsertLink)=="function" then hooksecurefunc("ChatEdit_InsertLink",insertRecipient) end
        end
        composer.recipient:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText(Tr("Click here, then Shift-click a character name in chat."))
            GameTooltip:Show()
        end)
        composer.recipient:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        composer.names=button(composer,Tr("Names & history"),24,-112,156,function() controller:OpenDirectory() end)
        composer.saveName=button(composer,Tr("Save name"),190,-112,120,function()
            local ok,err=engine:SaveRecipient(composer.recipient:GetText())
            composer.notice=ok and Tr("Recipient saved in your address book.") or err
            controller:Refresh()
        end)
        composer.lastSent=label(composer,"",24,-148,390)
        composer.basicArea,composer.basicBody=scroll(composer,24,-124,390,88)
        composer.basic=label(composer.basicBody,"",0,0,376,"GameFontNormalLarge")
        composer.basic:SetTextColor(1,0.82,0.14)
        composer.details=label(composer.basicBody,"",0,-28,376)
        composer.details:SetTextColor(0.75,0.8,0.8)
        composer.rumourHeading=label(composer,Tr("Optional rumours — 1 base knowledge each; rank multiplier applies"),24,-230,400,"GameFontNormal")
        composer.rumourArea,composer.rumourBody=scroll(composer,24,-255,390,166)
        composer.rows={}
        composer.empty=label(composer.rumourBody,Tr("No eligible ability or trait records. Basic information can still be shared."),0,0,360)
        composer.cost=label(composer,"",24,-440,410,"GameFontNormal")
        composer.balance=label(composer,"",24,-466,410)
        composer.status=label(composer,"",24,-504,410)
        composer.send=button(composer,Tr("Send offer"),24,-594,125,function()
            if busy() then return end
            local claims={}
            for index,claim in ipairs(candidates or {}) do if chosen[index] then claims[#claims+1]=claim end end
            local tx,err=engine:Start(captured,composer.recipient:GetText(),claims)
            if tx then transaction=tx else composer.notice=err end
            controller:Refresh()
        end)
        composer.retry=button(composer,Tr("Retry status"),160,-594,125,function()
            local ok,err=engine:Retry()
            composer.notice=ok and nil or err
            controller:Refresh()
        end)
        composer.cancel=button(composer,Tr("Cancel"),324,-594,112,function() composer:Hide() end)
        composer.resolve=button(composer,Tr("Close unresolved report"),24,-568,230,function()
            engine:CloseUnknown(); controller:Refresh()
        end)
        composer.inbox=button(composer,Tr("Incoming reports"),296,-60,140,function() controller:OpenIncoming() end)
        composer:SetScript("OnHide",function()
            composer.recipient:ClearFocus(); composer:StopMovingOrSizing()
            if names then names:Hide() end
            if transaction and transaction==engine:GetOutgoing() and not transaction.spent then engine:Cancel() end
        end)
        composer:HookScript("OnShow",function() if controller.visibilityCallback then controller.visibilityCallback(true) end end)
        composer:HookScript("OnHide",function() if controller.visibilityCallback then controller.visibilityCallback(false) end end)
        composer.recipient:SetScript("OnTextChanged",function()
            composer.notice=nil
            controller:Refresh()
        end)
        if ns.WindowPositions then ns.WindowPositions:Register(composer,"ForeverFieldbookShare") end
    end
    local function buildDirectory()
        if names then return end
        names=window("ForeverFieldbookRecipients",Tr("Names & sent history"),460,460)
        names:ClearAllPoints();names:SetPoint("TOPRIGHT",composer,"TOPLEFT",-6,0)
        names.tab="saved";names.rows={};names.tabs={}
        for i,spec in ipairs({{"saved",Tr("Saved names")},{"recent",Tr("Recent names")},{"history",Tr("Sent history")}}) do
            local tab=spec[1]
            names.tabs[tab]=button(names,spec[2],24+(i-1)*136,-58,128,function()
                names.tab=tab;names.notice=nil;names.area:SetVerticalScroll(0);controller:Refresh()
            end)
        end
        names.area,names.body=scroll(names,24,-100,390,260)
        names.empty=label(names.body,"",0,0,370)
        names.status=label(names,"",24,-374,410)
        names.done=button(names,Tr("Done"),324,-416,112,function() names:Hide() end)
        names:SetScript("OnHide",function() names:StopMovingOrSizing() end)
        if ns.WindowPositions then ns.WindowPositions:Register(names,"ForeverFieldbookRecipients") end
    end
    local function refreshDirectory()
        if not names or not names:IsShown() then return end
        local history=names.tab=="history"
        local saved=names.tab=="saved"
        local items=history and engine:GetSentHistory() or (saved and engine:GetSavedRecipients() or engine:GetRecentRecipients())
        for tab,control in pairs(names.tabs) do control:SetEnabled(tab~=names.tab) end
        names.empty:SetShown(#items==0)
        names.empty:SetText(history and Tr("No sent reports yet. New offers and their outcomes will appear here.")
            or (saved and Tr("No saved names. Enter a recipient in Share, then choose Save name.")
                or Tr("No recent recipients. Names appear here when you start an offer.")))
        local y=0
        for i,item in ipairs(items) do
            local row=names.rows[i]
            if not row then
                row=CreateFrame("Frame",nil,names.body);row:SetWidth(376)
                row.text=label(row,"",0,0,264)
                row.use=button(row,Tr("Use name"),282,0,88,function()
                    if busy() then return end
                    composer.recipient:SetText(row.recipient);composer.recipient:ClearFocus();names:Hide()
                end)
                row.save=button(row,"",282,-30,88,function()
                    local ok,err
                    if names.tab=="saved" then ok=engine:RemoveRecipient(row.recipient)
                    else ok,err=engine:SaveRecipient(row.recipient) end
                    names.notice=ok and (names.tab=="saved" and Tr("Name removed.") or Tr("Name saved.")) or err
                    controller:Refresh()
                end)
                names.rows[i]=row
            end
            row.recipient=history and item.recipient or item
            local text=row.recipient
            if history then
                text=text .. "\n" .. item.name .. (item.beastLore and (" • " .. Tr("Beast Lore")) or (" • " .. string.format(Tr("%s rumour(s)"),item.rumours)))
                    .. "\n" .. dateText(item.created) .. "\n" .. outcomeText(item)
            end
            row.text:SetText(text)
            row.save:SetText(saved and Tr("Remove") or Tr("Save"))
            row.save:SetEnabled(saved or not engine:IsSavedRecipient(row.recipient))
            row.use:SetEnabled(not busy())
            local height=math.max(60,row.text:GetStringHeight()+12)
            place(row,0,y);row:SetHeight(height);row:Show();y=y+height+8
        end
        for i=#items+1,#names.rows do names.rows[i]:Hide() end
        names.body:SetHeight(math.max(260,y,names.empty:GetStringHeight()+8))
        names.area:UpdateScrollChildRect();names.area:RefreshScrollBar()
        names.status:SetText(names.notice or (history and Tr("Latest 100 reports, newest first. Only Delivered confirms receipt.")
            or (saved and string.format(Tr("%s / 50 saved names. Removing a name preserves its sent history."),#items)
                or Tr("Latest 20 recipients, newest first. Save common names for easy reuse."))))
        local footerTop=374+names.status:GetStringHeight()+14
        place(names.done,324,footerTop);names:SetHeight(footerTop+48)
    end
    local function buildReceiver()
        if receiver then return end
        receiver=window("ForeverFieldbookReceive",Tr("Creature report offered"),570)
        receiver.from=label(receiver,"",24,-62,465,"GameFontNormal")
        receiver.area,receiver.body=scroll(receiver,24,-96,450,305)
        receiver.preview=label(receiver.body,"",0,0,436)
        receiver.status=label(receiver,"",24,-423,465)
        receiver.status:SetHeight(65)
        receiver.accept=button(receiver,Tr("Accept — free"),24,-518,145,function()
            local ok,err=engine:Accept(incoming)
            receiver.notice=ok and nil or err
            controller:Refresh()
        end)
        receiver.decline=button(receiver,Tr("Decline"),345,-518,145,function()
            engine:Decline(incoming); controller:Refresh()
        end)
        receiver:SetScript("OnHide",function()
            receiver:StopMovingOrSizing()
            if incoming and incoming.state=="pending" then engine:Decline(incoming) end
        end)
        if ns.WindowPositions then ns.WindowPositions:Register(receiver,"ForeverFieldbookReceive") end
    end
    function controller:Refresh()
        if refreshing then return end
        refreshing=true
        applyAppearance(composer);applyAppearance(receiver);applyAppearance(names)
        local list={}
        for _,item in ipairs(engine:GetIncoming()) do
            if not (item.comparison and item.state=="accepted") then list[#list+1]=item end
        end
        if composer then
            local n=countChosen()
            local isLore=captured and captured.beastLore~=nil
            local cost=busy() and transaction.cost or (isLore and 0 or math.floor((1+n)*journal:GetKnowledgeMultiplier(captured and captured.creatureID)))
            local basicCost=busy() and (transaction.basicCost or 1) or (isLore and 0 or 1)
            local available,earned,spent,reserved=journal:GetSharingBalance()
            composer.cost:SetText(string.format(Tr("Rumours: %s   •   Basic info: %s   •   Total cost: %s knowledge"),n,basicCost,cost) ..
                (busy() and transaction.spent and "" or Tr(" (maximum)")))
            composer.balance:SetText(string.format(Tr("Available: %s   Earned: %s   Spent: %s   Reserved: %s"),available,earned,spent,reserved) ..
                (busy() and "" or (available>=cost and string.format(Tr("\nBalance after sending: %s"),available-cost) or Tr("\nInsufficient available knowledge."))))
            composer.recipient:SetEnabled(not busy())
            local ready,unavailable=engine:Available()
            local blocked,restriction=engine:Blocked()
            local recipient=composer.recipient:GetText()
            local validRecipient,recipientError=engine:ValidateRecipient(recipient)
            local saved=engine:IsSavedRecipient(recipient)
            composer.saveName:SetEnabled(validRecipient~=nil and not saved)
            composer.saveName:SetText(saved and Tr("Name saved") or Tr("Save name"))
            local previous
            for _,item in ipairs(engine:GetSentHistory()) do
                if captured and item.creatureID==captured.creatureID and
                    (recipient=="" or schema.SameCharacter(item.recipient,recipient)) then previous=item;break end
            end
            composer.lastSent:SetText(previous and string.format(Tr("Last report to %s • %s"),previous.recipient,dateText(previous.created))
                .. "\n" .. outcomeText(previous) or Tr("No previous reports for this creature and recipient."))
            local disabled
            if not captured then disabled=composer.notice or Tr("Select a creature with valid basic information.")
            elseif busy() or engine:HasActiveOutgoing() then disabled=transaction and transaction.message or Tr("An outgoing report is already active. Reopen Share to view its status.")
            elseif not ready then disabled=unavailable or Tr("Addon messaging is unavailable.")
            elseif blocked then disabled=restriction or Tr("Sharing is available outside combat and messaging restrictions.")
            elseif recipient~="" and recipientError then disabled=recipientError
            elseif available<cost then disabled=string.format(Tr("Insufficient knowledge: this report needs %s available knowledge; you have %s."),cost,available) end
            composer.send:SetEnabled(disabled==nil)
            composer.retry:SetShown(transaction and transaction.spent and transaction.stage=="unknown" or false)
            composer.retry:SetEnabled(engine:CanRetry()==true and not engine:Blocked())
            composer.resolve:SetShown(transaction and transaction.stage=="unknown" and not engine:CanRetry() or false)
            composer.cancel:SetText(busy() and not transaction.spent and Tr("Cancel offer") or Tr("Close"))
            local status=disabled or composer.notice or (transaction and transaction.message)
                or Tr("Reserve on Send. Spend only after acceptance. A missing acknowledgement leaves delivery unknown.")
            local remaining=engine:GetPreflightSecondsRemaining()
            if remaining then
                status=string.format(Tr("Checking compatibility with %s (%ss remaining). Knowledge reserved; none spent."),engine:GetOutgoing().recipient,remaining)
            end
            if transaction and transaction.basicInfoWaived then
                status=string.format(Tr("%s Basic information already known by %s; its basic-information cost was waived. This report cost %s knowledge."),
                    status,transaction.recipient,transaction.cost)
            end
            composer.status:SetText(status)
            composer.inbox:SetShown(#list>0)
            for index,row in ipairs(composer.rows) do
                row:SetChecked(chosen and chosen[index]==true)
                row:SetEnabled(not busy())
            end
            layoutComposer()
        end
        local exists,pending=false,nil
        for _,item in ipairs(list) do
            if incoming==item then exists=true end
            if not pending and item.state=="pending" then pending=item end
        end
        if pending and (not incoming or incoming.state~="pending") then exists=false end
        if not exists then
            incoming=pending or list[1]
            if incoming then
                buildReceiver(); receiver.notice=nil; receiver.area:SetVerticalScroll(0); receiver:Show()
            elseif receiver then receiver:Hide() end
        end
        if incoming and receiver then
            local value=incoming.report
            local preview,err=journal:PreviewReport(value,incoming.sender)
            receiver.from:SetText(string.format(Tr("Offered by %s"),incoming.sender))
            local lines={basicText(value),"",string.format(Tr("%s unverified rumour(s):"),#value.rumours)}
            if value.beastLore then
                lines={basicText(value),"",Tr("Known Beast Lore — Locked and verified"),schema.LoreText(value.beastLore),
                    "",Tr("Free transfer: 0 Knowledge. Receiving earns no Knowledge."),
                    string.format(Tr("Accept to store this read-only client observation from %s. Your own Beast Lore observations take precedence."),incoming.sender)}
            end
            for _,claim in ipairs(value.rumours) do
                local text=string.format(Tr("%s\nReported by %s"),schema.ClaimText(claim),incoming.sender)
                if journal:WasRumourRejected(value.creatureID,claim) then text=text .. "\n|cffffb347"..Tr("Previously rejected").."|r" end
                if journal:IsRumourKnown(value.creatureID,claim) then text=text .. "\n"..Tr("Already in your journal") end
                lines[#lines+1]=text
            end
            if not value.beastLore then
                if #value.rumours==0 then lines[#lines+1]=Tr("Basic information only.") end
                lines[#lines+1]="\n" .. (preview and (preview.newInformation and Tr("Adds new information or a separately attributed claim.")
                    or Tr("No new creature information or rumours; this records the offering source.")) or err)
                if preview and preview.conflict then lines[#lines+1]=Tr("Names/types differ. Your local information wins; the report stays separate.") end
                if preview and preview.locked then lines[#lines+1]=Tr("Locked page: local metadata and traits stay locked. See received basics and rumours in Rumours.") end
                if preview and not preview.newBasic then lines[#lines+1]=Tr("You already have the basic information; the sender's basic-information cost will be waived before applying the rank multiplier.") end
                lines[#lines+1]="\n"..Tr("The character offering this report is identified by the addon-message sender. Its claims remain unverified. Receiving earns no knowledge.")
            end
            receiver.preview:SetText(table.concat(lines,"\n"))
            receiver.body:SetHeight(math.max(305,(receiver.preview:GetStringHeight() or 305)+16))
            local pending=incoming.state=="pending"
            receiver.accept:SetEnabled(pending and preview~=nil and not engine:Blocked())
            receiver.decline:SetEnabled(pending)
            receiver.status:SetText(receiver.notice or (pending and Tr("Accept to add this report. Declining or closing this offer is free.")
                or Tr("Accepted; waiting for the sender's commit. You can close this window. No information is imported yet.")))
        end
        refreshDirectory()
        refreshing=false
    end
    function controller:OpenDirectory()
        buildDirectory()
        composer.recipient:ClearFocus()
        names:Show();self:Refresh()
    end
    function controller:OpenIncoming()
        incoming=nil; self:Refresh()
        if receiver and incoming then receiver:Show() end
    end
    function controller:Hide()
        if composer then composer:Hide() end
        if comparison then comparison:Hide() end
    end
    function controller:Open(id)
        buildComposer()
        transaction=engine:GetOutgoing()
        if busy() then
            composer.notice=nil
            captured=schema.Decode(transaction.payload)
            candidates=captured.rumours; chosen={}
            for i=1,#candidates do chosen[i]=true end
            composer.recipient:SetText(transaction.recipient)
        else
            transaction=nil
            local result,choices=schema.Capture(journal,id)
            captured,candidates,chosen=result,result and choices or {},{}
            if result then composer.notice=nil else composer.notice=choices end
        end
        composer.rumourHeading:SetText(captured and captured.beastLore and Tr("Known Beast Lore — Locked and verified • Free") or Tr("Optional rumours — 1 base knowledge each; rank multiplier applies"))
        composer.basic:SetText(captured and (captured.name .. " |cff999999[#" .. captured.creatureID .. "]|r") or Tr("Unable to share this entry."))
        composer.details:SetText(basicDetails(captured))
        composer.basicArea:SetVerticalScroll(0); composer.rumourArea:SetVerticalScroll(0)
        composer.empty:SetShown(#candidates==0)
        composer.empty:SetText(captured and captured.beastLore and schema.LoreText(captured.beastLore) or Tr("No eligible ability or trait records. Basic information can still be shared."))
        local y,rowHeight=0,0
        local columnGap=8
        local columnWidth=(composer.rumourBody:GetWidth()-columnGap)/2
        for index,claim in ipairs(candidates) do
            local row=composer.rows[index]
            if not row then
                row=CreateFrame("CheckButton",nil,composer.rumourBody,"UICheckButtonTemplate")
                row:SetSize(24,24)
                -- Align the check mark with the first line's centre, including
                -- when a longer claim wraps onto additional lines.
                row.text=label(row,"",28,-8,columnWidth-28)
                composer.rows[index]=row
                row:SetScript("OnClick",function(self)
                    if busy() then return end
                    chosen[index]=not chosen[index]
                    composer.notice=nil; controller:Refresh()
                end)
            end
            local column=(index-1)%2
            row:ClearAllPoints(); row:SetPoint("TOPLEFT",column*(columnWidth+columnGap),-y)
            row.text:SetText(schema.ClaimText(claim))
            rowHeight=math.max(rowHeight,30,(row.text:GetStringHeight() or 26)+16)
            if column==1 or index==#candidates then y=y+rowHeight; rowHeight=0 end
            row:Show()
        end
        for i=#candidates+1,#composer.rows do composer.rows[i]:Hide() end
        composer.rumourBody:SetHeight(#candidates==0 and composer.empty:GetStringHeight()+8 or math.max(30,y))
        composer:Show(); self:Refresh()
    end
    engine:SetChangedCallback(function(reason)
        if reason=="reset" then
            captured,candidates,chosen,transaction,incoming=nil,{}, {},nil,nil
            if composer then composer.notice=Tr("Journal reset; reopen Share to select a creature."); composer:Hide() end
            if receiver then receiver:Hide() end
            if comparison then comparison:Hide() end
        end
        controller:Refresh()
    end)
    -- Refresh controls as combat state and personal earnings change, even if
    -- the book is closed while the composer or receipt window remains open.
    local updater=CreateFrame("Frame")
    local elapsed=0
    updater:SetScript("OnUpdate",function(_,delta)
        elapsed=elapsed+delta
        if elapsed>=1 then elapsed=0; controller:Refresh() end
    end)
    function controller:SetVisibilityCallback(callback)
        self.visibilityCallback=callback
        callback(composer~=nil and composer:IsShown())
    end
    return controller
end
