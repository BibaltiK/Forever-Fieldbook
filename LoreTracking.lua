local _, ns = ...
local function paused()
    return ns.InitializationBlocked or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("lore")
end
local L=ns.Lore
local SAVED_MAIL_ITEM_ID=8383 -- Plain Letter, the carried copy of a mail body

-- This adapter follows the Classic ItemTextFrame contract. Availability checks
-- are not proof of Forever compatibility: no hidden-page API is assumed.
local function public(v)
    if type(issecretvalue)=="function" then local ok,secret=pcall(issecretvalue,v);if not ok or secret then return false end end
    return true
end
local function value(fn,...)
    if type(fn)~="function" then return false end
    local ok,v=pcall(fn,...);if ok and public(v) then return true,v end
    return false
end
local function read(fn,...) local ok,v=value(fn,...);if ok then return v end end
local function label(v)
    if public(v) and type(v)=="string" and #v>0 and #v<=240 and not v:find('%c') then return v end
end
local function number(v,low,high) return public(v) and type(v)=="number" and v==v and v%1==0 and v>=low and v<=high end
local function unit(token)
    if read(UnitIsPlayer,token)~=false then return end
    local guid,name=read(UnitGUID,token),label(read(UnitName,token))
    if type(guid)~="string" or not name then return end
    local id=tonumber(guid:match('^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-%x+$'))
    if not number(id,1,2147483647) then return end
    local context={guid=guid,npcID=id,name=name}
    -- The Ledger's existing unit adapter can supply a native tooltip sublabel;
    -- reading it neither creates a contact nor copies inventory/service data.
    local existing=ns.Ledger and read(ns.Ledger.Unit,token)
    if type(existing)=="table" and existing.guid==guid then context.sublabel=label(existing.sublabel) end
    return context
end
local function defaultAdapter()
    local a={}
    function a.Now() return read(GetTime) or L.Now() end
    local function readerItemID(guid)
        if type(guid)=="string" and guid:match("^Item%-") then
            return read(C_Item and C_Item.GetItemIDByGUID or GetItemIDByGUID,guid)
        end
    end
    local function cachedItemInfo(id)
        local fn=C_Item and C_Item.GetItemInfo or GetItemInfo
        if type(fn)~="function" then return end
        local ok,name,link,_,_,_,_,_,_,_,_,_,classID=pcall(fn,id)
        if ok then return name,link,classID end
    end
    -- Item-text events carry no item ID. Prefer the reader's Item GUID on
    -- Forever; older clients can supply the bag slot that was actually used.
    -- A hover or a title lookup alone never establishes an item source.
    local function itemContext(id,title,direct,bagItem)
        if not number(id,1,2147483647) then return end
        local name,link,classID=cachedItemInfo(id)
        if not public(name) or not public(link) then return end
        local catalog=L.ReadableItemTitle(id)
        local locale=read(GetLocale)
        local englishTitle=(locale=="enUS" or locale=="enGB") and catalog
        local otherOpener=title and (a.cursorObject and a.cursorObject.name==title
            or a.softObject and a.softObject.name==title)
        if otherOpener and name~=title then return end
        if name==nil and link==nil then
            local instant=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
            local questItem=false
            if type(instant)=="function" then
                local loaded,instantID,_,_,_,_,instantClass=pcall(instant,id)
                questItem=loaded and public(instantID) and instantID==id and public(instantClass) and instantClass==12
            end
            local matches=direct or title and (title==englishTitle or bagItem and title==bagItem.name)
            if matches and (catalog or questItem) and (title or englishTitle) then
                return {id=id,title=title or englishTitle,questItem=questItem,loreItem=questItem or catalog~=nil}
            end
            return nil,true -- a later sample may have the localized name
        end
        if not label(name) or (not direct and name~=title)
            or type(link)~="string"
            or tonumber(link:match('item:(%d+)'))~=id then return end
        local questItem=public(classID) and classID==12
        return {id=id,title=title or name,questItem=questItem,
            loreItem=questItem or L.IsReadableItem and L.IsReadableItem(id)==true}
    end
    local function english()
        local locale=read(GetLocale)
        return locale=="enUS" or locale=="enGB"
    end
    local function tooltipObject(cursor)
        local kind=Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object
        if not kind or not public(cursor) or type(cursor)~="table" or not public(cursor.type) or cursor.type~=kind then return end
        local id=L.GameObjectID(cursor.guid) or (number(cursor.id,1,2147483647) and cursor.id)
        local lines=cursor.lines
        local first=public(lines) and type(lines)=="table" and lines[1]
        local name=public(first) and type(first)=="table" and label(first.leftText)
        if name and (id or english() and L.IsReadableObjectTitle(name)) then
            return {id=id or nil,name=name}
        end
    end
    local function cursorObject()
        return tooltipObject(read(C_TooltipInfo and C_TooltipInfo.GetWorldCursor))
    end
    function a.BeginSource()
        a.item=nil;a.cursorObject=cursorObject()
        -- Some interactions expose the opener only at BEGIN. Keep it as a
        -- candidate and corroborate its name against the eventual ready page.
        local guidOK,guid=value(UnitGUID,"npc")
        a.beganWithoutOpener=guidOK and guid==nil
        a.openingItem=readerItemID(guid)
        local objectID=L.GameObjectID(guid)
        a.openingObject=objectID and {id=objectID,name=label(read(UnitName,"npc"))
            or english() and L.ReadableObjectTitle(objectID)} or nil
        if not a.cursorObject and a.hovered then
            local age=a.Now()-a.hovered.at
            if age>=0 and age<=2 then a.cursorObject=a.hovered end
        end
        a.hovered=nil
        local id=L.GameObjectID(read(UnitGUID,"softinteract"))
        local name=id and (label(read(UnitName,"softinteract")) or english() and L.ReadableObjectTitle(id))
        a.softObject=id and name and {id=id,name=name} or nil
    end
    function a.EndSource()
        a.item=nil;a.usedItem=nil;a.openingItem=nil;a.openingObject=nil
        a.cursorObject=nil;a.softObject=nil;a.hovered=nil;a.beganWithoutOpener=nil
    end
    function a.EndDialogue() a.usedItem=nil end
    local function rememberBag(bag,slot,requireReadable)
        if paused() or not number(bag,-4,255) or not number(slot,1,255) then return end
        local info=read(C_Container and C_Container.GetContainerItemInfo,bag,slot)
        local id=type(info)=="table" and info.itemID
        if not number(id,1,2147483647) then
            id=read(C_Container and C_Container.GetContainerItemID or GetContainerItemID,bag,slot)
        end
        local readable=type(info)=="table" and public(info.isReadable) and info.isReadable==true
        if requireReadable and not readable then return end
        a.item=nil;a.hovered=nil;a.openingItem=nil;a.openingObject=nil
        a.usedItem=number(id,1,2147483647) and {id=id,at=a.Now(),readable=readable,
            name=type(info)=="table" and label(info.itemName) or nil} or nil
    end
    local function rememberObject(object)
        a.hovered=object
        if object then object.at=a.Now() end
    end
    function a.RightClick(button)
        if not public(button) or button~="RightButton" then return end
        a.usedItem=nil
        local foci=read(GetMouseFoci)
        local focus
        if type(foci)=="table" then
            -- A world click may have no mouse-enabled frame. UI controls
            -- take precedence even if a root frame appears first.
            for _,frame in ipairs(foci) do
                if not public(frame) then return end
                if frame~=WorldFrame and frame~=UIParent then focus=frame;break end
            end
        else
            focus=read(GetMouseFocus)
            if not public(focus) or not focus then return end
        end
        if not focus or focus==WorldFrame or focus==UIParent then
            local object=cursorObject()
            if object then rememberObject(object) end
            return
        end
        if read(focus.IsForbidden,focus) then return end
        if type(focus.GetBagID)=="function" then
            rememberBag(read(focus.GetBagID,focus),read(focus.GetID,focus),true)
        end
    end
    function a.HookSource()
        local kind=Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object
        if kind and TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall)=="function" then
            pcall(TooltipDataProcessor.AddTooltipPostCall,kind,function(tooltip,data)
                if tooltip~=GameTooltip or paused() then return end
                rememberObject(tooltipObject(data) or cursorObject())
            end)
        end
        if type(hooksecurefunc)~="function" then return end
        local function used(bag,slot)
            rememberBag(bag,slot,false)
        end
        if C_Container and type(C_Container.UseContainerItem)=="function" then
            pcall(hooksecurefunc,C_Container,"UseContainerItem",used)
        end
        if type(UseContainerItem)=="function" then pcall(hooksecurefunc,"UseContainerItem",used) end
    end
    local function sourceItem(title,guid,guidOK)
        local id=readerItemID(guid)
        if not id and (guid~=nil or not guidOK and type(UnitGUID)=="function") then return end
        local item,pending=itemContext(id,title,true)
        if number(id,1,2147483647) and not item then return nil,pending end
        if not item and a.item and a.item.title==title then return a.item end
        local used=a.usedItem
        if used then
            local age=a.Now()-used.at
            if age<0 or age>10 then a.usedItem=nil
            elseif not item then item,pending=itemContext(used.id,title,false,used) end
        end
        if not item and guidOK and guid==nil and not a.usedItem then
            item,pending=itemContext(a.openingItem,title)
        end
        if item then a.item=item end
        return item,pending
    end
    function a.After(delay,fn)
        if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(delay,fn);return true end
        return false
    end
    function a.IsOpen() return ItemTextFrame and read(ItemTextFrame.IsShown,ItemTextFrame) end
    function a.UsesReplacementReader()
        -- DialogueUI takes over the native events before its reader is visible.
        return ItemTextFrame and read(ItemTextFrame.IsEventRegistered,ItemTextFrame,"ITEM_TEXT_READY")==false
    end
    function a.Scroll() return ItemTextScrollFrame and read(ItemTextScrollFrame.GetVerticalScroll,ItemTextScrollFrame) end
    function a.RestoreScroll(n)
        if type(n)=="number" and ItemTextScrollFrame then
            local max=read(ItemTextScrollFrame.GetVerticalScrollRange,ItemTextScrollFrame)
            if type(max)=="number" then n=math.max(0,math.min(n,max)) end
            read(ItemTextScrollFrame.SetVerticalScroll,ItemTextScrollFrame,n)
        end
    end
    function a.Read()
        local creatorOK,creator=value(ItemTextGetCreator)
        local nextOK,hasNext=value(ItemTextHasNextPage)
        local raw=read(ItemTextGetText)
        local page=read(ItemTextGetPage)
        local title=label(read(ItemTextGetItem))
        local guidOK,guid=value(UnitGUID,"npc")
        local objectID=L.GameObjectID(guid)
        local item,matchedObject,pending
        if objectID then
            title=title or label(read(UnitName,"npc"))
            if not title then
                local locale=read(GetLocale)
                if locale=="enUS" or locale=="enGB" then title=L.ReadableObjectTitle(objectID) end
            end
            a.openingItem=nil
            a.openingObject={id=objectID,name=title}
        else
            item,pending=sourceItem(title,guid,guidOK)
            title=title or (item and item.title)
            -- A cursor object is only corroboration for an opened, matching
            -- reader. An item opener or named author overrides that hint.
            local candidate=a.openingObject
            if not candidate or candidate.name~=title then candidate=a.cursorObject end
            if not candidate or candidate.name~=title then candidate=a.softObject end
            if guidOK and guid==nil and not item and not a.openingItem and not a.usedItem
                and (creator==nil or creator==false or creator=="") then
                if candidate and candidate.name and candidate.name==title then
                    objectID=candidate.id;matchedObject=true
                elseif a.beganWithoutOpener and not a.cursorObject and not a.softObject
                    and type(ItemTextGetCreator)~="function" and english() and L.IsReadableObjectTitle(title)
                    and (hasNext==true or hasNext==1 or number(page,2,1000000)) then
                    -- A catalogued heading on a multi-page reader distinguishes
                    -- a world book from a personal letter even after the hover is gone.
                    -- No particular object ID was observed.
                    matchedObject=true
                end
            end
        end
        return {title=title,raw=type(raw)=="string" and raw or nil,
            page=number(page,0,1000000) and page or nil,
            hasNext=hasNext==true or hasNext==1,
            nextKnown=nextOK and (hasNext==nil or type(hasNext)=="boolean" or hasNext==1),
            creator=label(creator),creatorKnown=creatorOK and (creator==nil or creator==false or type(creator)=="string"),
            playerAuthored=creatorOK and type(creator)=="string" and creator~="",
            identity=objectID and "gameobject:"..objectID or item and "item:"..item.id,
            questItem=item and item.questItem,savedMail=item and item.id==SAVED_MAIL_ITEM_ID,
            sourcePending=pending or (guidOK and guid==nil and not item and not matchedObject and not creatorOK),
            gameWriting=objectID~=nil or matchedObject or item and (item.loreItem or type(ItemTextGetCreator)~="function"),
            sourceKind="readable",material=label(read(ItemTextGetMaterial)),locale=read(GetLocale) or "unknown"}
    end
    function a.CanTraverse()
        return a.IsOpen()==true and type(ItemTextNextPage)=="function" and type(ItemTextPrevPage)=="function"
            and type(hooksecurefunc)=="function" and C_Timer and type(C_Timer.After)=="function"
    end
    function a.Navigate(direction)
        local fn=direction=="next" and ItemTextNextPage or ItemTextPrevPage
        if type(fn)~="function" then return false end
        return pcall(fn)
    end
    function a.HookNavigation(callback)
        if type(hooksecurefunc)~="function" then return false end
        local ok1,ok2=false,false
        if type(ItemTextNextPage)=="function" then ok1=pcall(hooksecurefunc,"ItemTextNextPage",function() callback("next") end) end
        if type(ItemTextPrevPage)=="function" then ok2=pcall(hooksecurefunc,"ItemTextPrevPage",function() callback("previous") end) end
        return ok1 and ok2
    end
    function a.HookScroll(callback)
        if ItemTextScrollFrame and not a.scrollHooked and type(ItemTextScrollFrame.HookScript)=="function" then
            a.scrollHooked=true;pcall(ItemTextScrollFrame.HookScript,ItemTextScrollFrame,"OnMouseWheel",callback)
        end
        local bar=ItemTextScrollFrameScrollBar
        if bar and not a.barHooked and type(bar.HookScript)=="function" then
            a.barHooked=true;pcall(bar.HookScript,bar,"OnMouseDown",callback)
        end
    end
    function a.Progress(text)
        if not a.progress and ItemTextFrame and type(ItemTextFrame.CreateFontString)=="function" then
            a.progress=ItemTextFrame:CreateFontString(nil,"OVERLAY","GameFontDisableSmall")
            a.progress:SetPoint("BOTTOM",ItemTextFrame,"BOTTOM",0,9);a.progress:SetWidth(250)
        end
        if a.progress then a.progress:SetText(text or "");a.progress:SetShown(text~=nil) end
    end
    function a.IsMail()
        return (MailFrame and read(MailFrame.IsShown,MailFrame)==true)
            or (OpenMailFrame and read(OpenMailFrame.IsShown,OpenMailFrame)==true) or false
    end
    function a.Unit(token) return unit(token) end
    function a.Dialogue(kind)
        local fn=kind=="gossip" and (C_GossipInfo and C_GossipInfo.GetText or GetGossipText)
            or kind=="quest-greeting" and GetGreetingText or kind=="quest-detail" and GetQuestText or kind=="quest-progress" and GetProgressText
            or kind=="quest-complete" and GetRewardText
        local raw=read(fn)
        if kind=="gossip" and (type(raw)~="string" or raw=="") then raw=read(GetGossipText) end
        if type(raw)~="string" or raw=="" then return end
        local d={raw=raw,speaker=unit("npc"),sourceTitle=kind~="gossip" and label(read(GetTitleText)) or nil}
        if not d.speaker and read(UnitIsPlayer,"npc")~=true then
            local guidOK,guid=value(UnitGUID,"npc")
            local title=label(read(UnitName,"npc"))
            local frame=QuestFrame
            if kind=="gossip" then frame=GossipFrame end
            local nameFrame=frame and frame.NameFrame and frame.NameFrame.Name
            if not nameFrame then
                if kind=="gossip" then nameFrame=GossipFrameNpcNameText else nameFrame=QuestFrameNpcNameText end
            end
            title=title or (nameFrame and label(read(nameFrame.GetText,nameFrame)))
            local objectID=L.GameObjectID(guid)
            local catalogTitle=L.ReadableObjectTitle(objectID)
            if guidOK and guid==nil then
                local cursor=cursorObject()
                if cursor and cursor.name==title then objectID=cursor.id;catalogTitle=L.ReadableObjectTitle(objectID) end
            end
            if guidOK and guid==nil and not objectID and a.usedItem and title then
                local age=a.Now()-a.usedItem.at
                local item=age>=0 and age<=10 and itemContext(a.usedItem.id,title,false,a.usedItem)
                if item and item.id~=SAVED_MAIL_ITEM_ID and (item.loreItem or a.usedItem.readable) then
                    d.writing=true;d.sourceTitle=title;d.identity="item:"..item.id
                    return d
                end
            end
            title=title or (english() and catalogTitle)
            if title and (objectID
                or guidOK and guid==nil and english() and L.IsReadableObjectTitle(title)) then
                d.writing=true;d.sourceTitle=title
                d.identity=objectID and "gameobject:"..objectID or "gossip-book:"..title
            elseif type(guid)=="string" and guid:match("^Item%-") then
                local id=readerItemID(guid)
                if number(id,1,2147483647) and id~=SAVED_MAIL_ITEM_ID then
                    -- The panel itself identifies the item that supplied this text.
                    local name=label(read(C_Item and C_Item.GetItemInfo or GetItemInfo,id)) or title
                        or (english() and L.ReadableItemTitle(id))
                    if name then d.writing=true;d.sourceTitle=name;d.identity="item:"..id end
                end
            end
        end
        return d
    end
    return a
end

-- An injected adapter uses the same interface and exists for deterministic
-- lifecycle tests, not to infer support from mocks. Only event-ready text is read.
function ns.CreateLoreTracking(journal,settings,adapter)
    settings=settings or {};if settings.autoArchiveLore==nil then settings.autoArchiveLore=true end
    if settings.loreOnlyOpenedPages==nil then settings.loreOnlyOpenedPages=true end
    local a=adapter or defaultAdapter()
    local t={journal=journal,settings=settings,status=journal.consolidationNotice or "Open a readable source to preserve its displayed pages."}
    local serial=0
    local function changed()
        if t.onChange then t.onChange() end
        if t.onStatus then t.onStatus(t.status) end
    end
    local function status(text,s,code,reason)
        if s and s.consolidationNotice then text=text..' '..s.consolidationNotice end
        t.status=text
        if s and s.entryID then journal:SetCaptureStatus(s.entryID,code or "partial",reason) end
        if a.Progress then a.Progress(s and (s.traversing or s.restoring) and text or nil) end
        changed()
    end
    local function alive(s) return not paused() and t.active==s and not s.closed end
    local function release(s)
        s.closed=true
        if t.active==s then t.active=nil end
        if journal.EndCapture then journal:EndCapture(s.sessionID) end
    end
    if ns.RegisterSectionVisibilityListener then
        ns.RegisterSectionVisibilityListener("lore",function()
            serial=serial+1
            t.dialogueToken=nil;t.dialogue=nil;t.mailOpen=false
            if t.active then release(t.active);t.active=nil end
            if a.EndSource then a.EndSource() end
            if a.Progress then a.Progress(nil) end
        end)
    end
    local function after(s,delay,fn)
        return a.After and a.After(delay,function() if alive(s) then fn() end end)==true
    end
    local function allowed(s)
        return settings.autoArchiveLore==true and not s.excluded and not journal.readOnly
    end
    local function finish(s,reason,code)
        if not alive(s) then return end
        s.traversing=false;s.restoring=false;s.queue=nil;s.generation=s.generation+1
        if s.pending then s.pending.cancelled=true end
        status(reason or "Capture interrupted.",s,code or "interrupted",reason)
    end
    local function same(s,v)
        return v and (not s.title or v.title==s.title) and (not s.material or v.material==s.material)
            and (not s.identity or v.identity==s.identity)
            and (not s.locale or v.locale==s.locale) and (not s.creatorKnown or (v.creatorKnown and v.creator==s.creator))
    end
    local function snapshot(s)
        if not alive(s) then return end
        -- A replacement reader may hide ItemTextFrame for the entire native
        -- BEGIN/READY interaction. Only navigation needs the stock controls.
        if (s.traversing or s.restoring) and a.IsOpen and a.IsOpen()==false then
            finish(s,"Capture interrupted: the reader is no longer available.");return
        end
        local v=a.Read and a.Read()
        if not same(s,v) then finish(s,"Capture interrupted: the readable source changed.");release(s);return end
        return v
    end
    local function pageNumber(v)
        if number(v.page,1,1000000) then return v.page end
        -- Classic displays page <= 1 without a number for one-page sources.
        -- Only the explicit single-page case can safely normalize zero to one.
        if v.page==0 and v.nextKnown and v.hasNext==false then return 1 end
    end
    local function terminal(v)
        return v.nextKnown==true and v.hasNext==false
    end
    local function exclusionReason(v)
        if t.mailOpen or (a.IsMail and a.IsMail()) then return "personal mail is open." end
        if v.savedMail then return "the item is a saved mail message." end
        if not v.gameWriting then
            if v.playerAuthored then return "the reader identifies a personal author." end
            if not v.creatorKnown then return "the client supplied neither a confirmed game writing nor a readable author check." end
        end
    end
    local advance,ready
    local function request(s,direction,restore)
        if not alive(s) or s.pending or (not s.traversing and not s.restoring) then return end
        if not allowed(s) or settings.loreOnlyOpenedPages~=false then finish(s,"Capture interrupted: automatic traversal was disabled.");return end
        local v=snapshot(s);if not v then return end
        local reason=exclusionReason(v)
        if reason then finish(s,"Automatic capture skipped because "..reason,"unsupported");return end
        if v.page~=s.currentPage or not s.ready then finish(s,"Capture interrupted: the reader changed.");return end
        if s.steps>=768 or a.Now()-s.started>180 then finish(s,"Partial archive: automatic navigation limit reached.","partial");return end
        local delta=direction=="next" and 1 or -1
        s.steps=s.steps+1;s.ready=false;s.generation=s.generation+1
        local p={from=v.page,expected=v.page+delta,at=a.Now(),restore=restore,deadline=a.Now()+6}
        s.pending=p;t.issuing=true
        local ok=a.Navigate and a.Navigate(direction)==true
        t.issuing=false
        if not ok then finish(s,"Capture interrupted: the client declined page navigation.");return end
        local function timeout()
            if s.pending~=p or p.cancelled then return end
            if a.Now()<p.deadline then after(s,p.deadline-a.Now(),timeout);return end
            finish(s,"Partial archive: timed out waiting for the next page.","partial")
        end
        if not after(s,6,timeout) then finish(s,"Automatic full-book capture unavailable: no supported asynchronous timer.","unsupported") end
    end
    local function queue(s,direction,restore)
        if s.queue or s.pending then return end
        local token={};s.queue=token
        if not after(s,0.15,function()
            if s.queue~=token then return end;s.queue=nil;request(s,direction,restore)
        end) then finish(s,"Automatic full-book capture unavailable: no supported asynchronous timer.","unsupported") end
    end
    local function completed(s)
        s.traversing=false
        if s.originalPage and s.currentPage~=s.originalPage and not s.playerControl then
            s.restoring=true;status("Archive captured; restoring the original page…",s,"complete")
            queue(s,s.currentPage>s.originalPage and "previous" or "next",true)
        else
            s.restoring=false
            if not s.playerControl and a.RestoreScroll then a.RestoreScroll(s.originalScroll) end
            status("Complete archive.",s,"complete")
        end
    end
    advance=function(s,v)
        if not alive(s) then return end
        if s.restoring then
            if s.currentPage==s.originalPage then completed(s) else queue(s,s.currentPage>s.originalPage and "previous" or "next",true) end
            return
        end
        if not s.traversing then return end
        if s.phase=="backward" and v.page>1 then queue(s,"previous");return end
        s.phase="forward"
        if terminal(v) then completed(s)
        elseif v.nextKnown and v.hasNext==true then queue(s,"next")
        else finish(s,"Partial archive: the client did not establish whether another page exists.","partial") end
    end
    local function store(s,v,method,atEnd)
        local n=pageNumber(v)
        local context={sessionID=s.sessionID,title=v.title or "Untitled readable source",sourceKind=v.sourceKind or "readable",
            subtype=v.questItem and "Quest item" or nil,
            locale=v.locale or "unknown",identity=v.identity,location=s.location,method=method,
            firstPage=n==1 and 1 or nil,lastPage=atEnd and n or nil}
        local e,err,notice=journal:CapturePage(context,{number=n,sourcePage=v.page,raw=v.raw,method=method,
            personallyViewed=method~="automatic",first=n==1,last=atEnd and n~=nil,
            hasNext=v.nextKnown and v.hasNext or nil})
        if not e then finish(s,"Partial archive: "..(type(err)=="string" and err or "the page could not be preserved."),"partial");return end
        s.entryID=e.id;s.currentPage=v.page;s.consolidationNotice=notice or s.consolidationNotice
        return e
    end
    local function consume(s,v,confirmed,explicit)
        if not alive(s) or not s.ready then return end
        if type(v.raw)~="string" then return end
        local prefetched=s.replacement and s.openedPage~=nil and v.page~=s.openedPage
        if prefetched and not explicit and settings.loreOnlyOpenedPages~=false then return end
        local p=s.pending
        if p and v.page~=p.expected then
            if v.page==p.from then return end -- a duplicate READY cannot complete a request
            t:OnNavigation("unexpected");p=nil
        end
        if p and p.cancelled then s.pending=nil;s.currentPage=v.page;return end
        if p then s.pending=nil end
        local method=(p or prefetched or (s.currentPage==v.page and s.currentMethod=="automatic")) and "automatic" or "displayed"
        s.currentMethod=method
        if s.restoring or (p and p.restore) then s.currentPage=v.page;advance(s,v);return end
        s.excluded=exclusionReason(v)
        if not explicit and not allowed(s) then
            if settings.autoArchiveLore~=true then status("Automatic archiving is turned off.")
            elseif journal.readOnly then status("The Chronicle archive is read-only.")
            elseif s.excluded then status("Automatic capture skipped because "..s.excluded.." Use Capture / retry to save this page.") end
            return
        end
        local e=store(s,v,method,terminal(v) and confirmed)
        if not e then return end
        if not s.originalPage then s.originalPage=v.page;s.originalScroll=a.Scroll and a.Scroll() end
        local summary=journal.WritingSummary and journal:WritingSummary(e)
        if s.traversing then
            status("Archiving… page "..tostring(pageNumber(v) or "unknown").." captured. Keep the reader open.",s,"partial")
            advance(s,v);return
        end
        if not explicit and allowed(s) and settings.loreOnlyOpenedPages==false and not s.playerControl and not s.replacement then
            if summary and summary.complete then status("Complete archive.",s,"complete");return end
            if not pageNumber(v) or v.page==0 or not s.hooks or not a.CanTraverse or not a.CanTraverse() then
                status("Automatic full-book capture unavailable; displayed text preserved.",s,"unsupported","Navigation, pagination or takeover hooks are unavailable.");return
            end
            s.traversing=true;s.phase=v.page>1 and "backward" or "forward";s.started=a.Now();s.steps=0
            status("Archiving… keep the source open; its pages may turn briefly.",s,"partial");advance(s,v)
        elseif summary and summary.complete then status("Complete archive.",s,"complete")
        else status("Partial archive. Pages you open remain available in Lorekeeper's Chronicle.",s,"partial") end
    end
    ready=function(s,explicit)
        if not alive(s) then return end
        local current=a.Read and a.Read();s.readyPage=current and current.page
        s.ready=true;s.generation=s.generation+1
        if s.replacement and current then
            s.openedPage=s.openedPage or current.page
            -- The replacement can request the next page on the next frame.
            -- Preserve the page delivered by READY while its getters describe it.
            if not explicit and current.title and pageNumber(current) and type(current.raw)=="string"
                and current.raw~="" and not current.sourcePending and same(s,current) then
                s.identity=s.identity or current.identity
                consume(s,current,true)
                return
            end
        end
        local generation=s.generation;local retries=0
        local function sample()
            if not s.ready or generation~=s.generation then return end
            local v=snapshot(s);if not v then return end
            if s.replacement and s.readyPage~=nil and v.page~=s.readyPage then return end
            if not explicit and settings.autoArchiveLore==true and v.sourcePending and retries<12 then
                retries=retries+1
                if after(s,0.25,sample) then return end
            end
            -- Bag-use post-hooks may run after synchronous READY delivery.
            -- Bind their confirmed identity before the second sample too.
            if not s.identity and v.identity then s.identity=v.identity end
            if v.raw=="" and retries<2 then
                retries=retries+1
                if after(s,0.25,sample) then return end
            end
            if type(v.raw)~="string" then
                retries=retries+1
                if retries<=12 and after(s,0.25,sample) then return end
                finish(s,"Partial archive: text did not become available.","partial");return
            end
            local function confirm()
                if not s.ready or generation~=s.generation then return end
                local fresh=snapshot(s);if not fresh then return end
                if fresh.page~=v.page or fresh.raw~=v.raw or fresh.nextKnown~=v.nextKnown or fresh.hasNext~=v.hasNext then
                    retries=retries+1
                    if retries<=12 and after(s,0.25,sample) then return end
                    finish(s,"Partial archive: the reader did not settle.","partial");return
                end
                consume(s,fresh,true,explicit)
            end
            -- Two consistent samples following READY establish a terminal signal;
            -- transient nil/unknown and TRANSLATION never mean end-of-work.
            if not after(s,0.12,confirm) then consume(s,v,false,explicit) end
        end
        if not after(s,0.05,sample) then sample() end
    end
    function t:OnNavigation(direction)
        if paused() then return end
        if self.issuing then return end
        local s=self.active;if not s then return end
        if s.replacement then return end
        if s.traversing or s.restoring or s.pending or s.queue then finish(s,"Capture interrupted: you took control of the reader.") end
        local wasReady=s.ready
        local v=a.Read and a.Read()
        local delivered=wasReady and v and v.page==s.readyPage and v.page~=s.currentPage
        s.playerControl=true;s.pending=nil;s.ready=direction=="scroll" and wasReady or false;s.currentMethod="displayed";s.generation=s.generation+1
        -- Secure hooks run AFTER the native function. Cached pages can dispatch
        -- READY synchronously before this hook; do not invalidate that delivery.
        if direction~="scroll" and delivered then ready(s) end
    end
    function t:OptionsChanged()
        local s=self.active
        if s and (settings.autoArchiveLore~=true or settings.loreOnlyOpenedPages~=false) then
            if s.traversing or s.restoring or s.queue or s.pending then finish(s,"Capture interrupted: automatic traversal was disabled.") end
        end
        changed()
    end
    function t:GetStatus() return self.status end
    local function captureDialogue(d)
        serial=serial+1
        -- This observed reader contains one text panel and only Goodbye.
        -- Other object dialogues may have additional branches or pages.
        local complete=d.kind=="gossip" and d.sourceTitle=="Draconic for Dummies"
        local sessionID="gossip:"..tostring(L.Now())..":"..serial
        local e,err,notice=journal:CapturePage({sessionID=sessionID,title=d.sourceTitle,identity=d.identity,
            sourceKind="object-dialogue",locale=read(GetLocale) or "unknown",location=d.location,
            firstPage=complete and 1 or nil,lastPage=complete and 1 or nil},
            {number=1,raw=d.raw,method="displayed",personallyViewed=true,first=complete,last=complete})
        journal:EndCapture(sessionID)
        t.status=e and (complete and "Complete archive: single-page object reader."
            or "Displayed object text archived; source page boundaries are unknown.") or err
        if e and notice then t.status=t.status..' '..notice end
        return e,err
    end
    function t:CaptureCurrent()
        if paused() then return end
        if self.dialogue and self.dialogue.writing then
            local d=a.Dialogue and a.Dialogue(self.dialogue.kind)
            if not d or not d.writing or d.identity~=self.dialogue.identity or d.sourceTitle~=self.dialogue.sourceTitle then
                return nil,"The readable object changed; reopen it before capturing."
            end
            d.location=self.dialogue.location
            d.kind=self.dialogue.kind
            return captureDialogue(d)
        end
        local s=self.active
        if s and s.pending and s.pending.cancelled then
            local current=snapshot(s)
            if current and current.page==s.pending.from and type(current.raw)=="string" then s.pending=nil;s.ready=true end
        end
        if not s or not s.ready or s.pending or s.traversing or s.restoring then return nil,"Open a readable source and wait until its text is ready." end
        local v=snapshot(s);if not v or type(v.raw)~="string" then return nil,"The current source text is unavailable; use manual transcription." end
        s.playerControl=false
        -- Explicitly requested capture can preserve ambiguous correspondence;
        -- it never enables automatic traversal while the master switch is off.
        ready(s,true)
        if settings.autoArchiveLore==true and settings.loreOnlyOpenedPages==false and not s.replacement and not exclusionReason(v) then
            ready(s,false)
        end
        return true
    end
    local function person(context)
        if not context then return nil,"No supported NPC is available; use a manual person record." end
        if context.npcID then
            for _,e in ipairs(journal:List({kind="person"})) do
                if e.npcID==context.npcID and (not e.locale or e.locale==(read(GetLocale) or "unknown")) then return e end
            end
        end
        return journal:Create("person",{title=context.name or "Unidentified speaker",sourceName=context.name,
            sourceTitle=context.sublabel,npcID=context.npcID,locale=read(GetLocale) or "unknown",subtype="NPC"})
    end
    function t:RecordPerson()
        if paused() then return end
        local context
        if self.dialogue then
            context=self.dialogue.speaker
            local current=a.Unit and a.Unit("npc")
            if context and (not current or current.guid~=context.guid) then return nil,"The NPC interaction has changed." end
        else context=a.Unit and a.Unit("target") end
        local e,err=person(context);if e then journal:AddLocation(e.id,L.CurrentLocation(self.dialogue and "encounter" or "observation")) end
        return e,err
    end
    function t:SavePassage()
        if paused() then return end
        local d=self.dialogue
        if not d then return nil,"Open supported gossip or quest text, or add a manual quotation." end
        local current=a.Dialogue and a.Dialogue(d.kind)
        if not current or (d.speaker and (not current.speaker or current.speaker.guid~=d.speaker.guid)) then
            return nil,"The displayed dialogue or speaker is no longer available."
        end
        local e,err=person(current.speaker or {name="Unidentified speaker"});if not e then return nil,err end
        local passage;passage,err=journal:AddPassage(e.id,{raw=current.raw,origin="captured",nature="account",method="displayed",
            personallyViewed=true,source=d.kind,speaker=current.speaker and current.speaker.name,sourceTitle=current.sourceTitle,at=L.Now()})
        if not passage then return nil,err end
        journal:AddLocation(e.id,d.location);return e
    end
    local function readDialogue(kind)
        local token={kind=kind}
        t.dialogueToken=token
        local opener=read(UnitGUID,"npc")
        local function sample(attempt)
            if paused() or t.dialogueToken~=token or opener and read(UnitGUID,"npc")~=opener then return end
            local d=a.Dialogue and a.Dialogue(kind)
            t.dialogue=d
            if d then
                d.kind=kind;d.location=L.CurrentLocation(d.writing and "read-here" or "encounter")
                if d.writing and settings.autoArchiveLore==true and not t.mailOpen and not (a.IsMail and a.IsMail()) then
                    captureDialogue(d)
                end
            end
            if attempt<4 and a.After and (not d or not d.speaker and not d.writing) then
                a.After(0.15,function() sample(attempt+1) end)
            end
        end
        sample(0)
    end
    function t:Event(event,...)
        if paused() then return end
        if event=="GLOBAL_MOUSE_DOWN" then
            if a.RightClick then a.RightClick(...) end
        elseif event=="ITEM_TEXT_BEGIN" then
            self.dialogueToken=nil;self.dialogue=nil
            local active=self.active
            local v=active and a.Read and a.Read() or {}
            local lastPage=active and (active.replacement and active.readyPage or active.currentPage)
            -- BEGIN also accompanies page loads in clients using the classic
            -- item-text lifecycle. It is not necessarily a new book.
            if active and same(active,v) and lastPage and number(v.page,1,1000000)
                and (active.pending or math.abs(v.page-lastPage)<=1) then
                active.ready=false;active.generation=active.generation+1;return
            end
            if self.active then finish(self.active,"Capture interrupted: another reading interaction began.");release(self.active) end
            if a.BeginSource then a.BeginSource() end
            serial=serial+1
            -- BEGIN announces a load; its accessors may still describe the
            -- previous book. Bind source identity only when READY arrives.
            local s={sessionID=tostring(L.Now())..":"..serial,creatorKnown=false,
                generation=0,location=L.CurrentLocation("read-here"),steps=0,started=a.Now()}
            self.active=s;s.hooks=self.navigationHooked
            if a.HookScroll then a.HookScroll(function() if self.active and (self.active.traversing or self.active.restoring) then self:OnNavigation("scroll") end end) end
        elseif event=="ITEM_TEXT_READY" then
            local s=self.active
            -- READY is itself evidence of a reading interaction. Recover a
            -- missed BEGIN only for a visible reader, after native handlers
            -- have had a chance to show it. Closing invalidates this callback.
            if not s then
                local expected=serial
                local function recover()
                    if paused() or self.active or serial~=expected or not a.IsOpen or a.IsOpen()~=true then return end
                    self:Event("ITEM_TEXT_BEGIN")
                    self:Event("ITEM_TEXT_READY")
                end
                if not (a.After and a.After(0,recover)==true) then recover() end
                return
            end
            local v=a.Read and a.Read()
            -- A new BEGIN can still report the previous book and look like a
            -- page turn. READY supplies the first reliable evidence of the switch.
            if s.bound and v and ((v.title and s.title and v.title~=s.title)
                or (v.identity and s.identity and v.identity~=s.identity)) then
                finish(s,"Capture interrupted: another readable source opened.")
                release(s)
                self:Event("ITEM_TEXT_BEGIN")
                s=self.active
                v=a.Read and a.Read()
            end
            if v and not s.bound then
                s.title=v.title;s.material=v.material;s.locale=v.locale;s.identity=v.identity;s.bound=true
            end
            if v and not s.creatorKnown and v.creatorKnown then s.creatorKnown=true;s.creator=v.creator end
            if a.UsesReplacementReader and a.UsesReplacementReader()==true then s.replacement=true end
            ready(s)
        elseif event=="ITEM_TEXT_TRANSLATION" then
            local s=self.active
            if s then
                s.ready=false;s.generation=s.generation+1
                local duration=...
                if s.pending and public(duration) and type(duration)=="number" and duration==duration then s.pending.deadline=a.Now()+math.max(6,math.min(30,duration+2)) end
            end
        elseif event=="ITEM_TEXT_CLOSED" or event=="PLAYER_LEAVING_WORLD" then
            serial=serial+1
            if self.active then
                if self.active.traversing or self.active.restoring or self.active.pending then finish(self.active,"Capture interrupted: the source closed.") end
                release(self.active);self.active=nil
            end
            if a.Progress then a.Progress(nil) end
            if a.EndSource then a.EndSource() end
            if event=="PLAYER_LEAVING_WORLD" then self.dialogueToken=nil;self.dialogue=nil;self.mailOpen=false end
        elseif event=="MAIL_SHOW" then
            self.mailOpen=true
            if self.active and (self.active.traversing or self.active.restoring) then finish(self.active,"Automatic capture unavailable while personal mail is open.","unsupported") end
        elseif event=="MAIL_CLOSED" then self.mailOpen=false
        elseif event=="GOSSIP_CLOSED" or event=="QUEST_FINISHED" then
            if self.dialogueToken and ((event=="GOSSIP_CLOSED")==(self.dialogueToken.kind=="gossip")) then
                self.dialogueToken=nil;self.dialogue=nil
                if a.EndDialogue then a.EndDialogue() end
            end
        else
            local kind=({GOSSIP_SHOW="gossip",GOSSIP_OPTIONS_REFRESHED="gossip",GOSSIP_UPDATE="gossip",
                QUEST_GREETING="quest-greeting",QUEST_DETAIL="quest-detail",QUEST_PROGRESS="quest-progress",QUEST_COMPLETE="quest-complete"})[event]
            if kind then readDialogue(kind) end
        end
    end
    t.navigationHooked=a.HookNavigation and a.HookNavigation(function(direction) t:OnNavigation(direction) end)==true
    if a.HookSource then a.HookSource() end
    if type(CreateFrame)=="function" then
        local frame=CreateFrame("Frame");t.frame=frame
        for _,event in ipairs({"GLOBAL_MOUSE_DOWN","ITEM_TEXT_BEGIN","ITEM_TEXT_READY","ITEM_TEXT_TRANSLATION","ITEM_TEXT_CLOSED","PLAYER_LEAVING_WORLD",
            "MAIL_SHOW","MAIL_CLOSED","GOSSIP_SHOW","GOSSIP_OPTIONS_REFRESHED","GOSSIP_UPDATE","GOSSIP_CLOSED",
            "QUEST_GREETING","QUEST_DETAIL","QUEST_PROGRESS","QUEST_COMPLETE","QUEST_FINISHED"}) do pcall(frame.RegisterEvent,frame,event) end
        frame:SetScript("OnEvent",function(_,event,...) t:Event(event,...) end)
    end
    return t
end
