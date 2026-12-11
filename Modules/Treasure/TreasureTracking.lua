local _, ns = ...
local Tr=ns.Tr
local function paused()
    return ns.InitializationBlocked or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("treasure")
end
local function sectionAfter(delay,callback)
    if paused() then return end
    if ns.GuardSectionCallback then callback=ns.GuardSectionCallback("treasure",callback) end
    C_Timer.After(delay,callback)
end
local T=ns.Treasure
local function clock() local n=T.Read(GetTime);return T.Number(n,0,9999999999) and n or T.Now() end
local function returns(fn,...)
    if type(fn)~="function" then return end
    local values={pcall(fn,...)};if not values[1] then return end
    for i=2,#values do if not T.Public(values[i]) then return end end
    return unpack(values,2)
end
local function itemKey(row) return row.itemID and "item:"..row.itemID or "name:"..row.name end
-- Snapshots describe overlapping observations, so retain the greatest seen
-- quantity. A unique readable name can gain its delayed link without a second row.
local function mergeItems(target,items)
    local byKey,names={},{}
    for _,list in ipairs({target,items}) do
        local seen={}
        for _,row in ipairs(list) do
            if row.name then
                local key=itemKey(row)
                if seen[row.name] and seen[row.name]~=key then names[row.name]=false end
                seen[row.name]=key
            end
            if row.name and row.itemID then
                local old=names[row.name]
                names[row.name]=old==nil and row.itemID or (old==row.itemID and old or false)
            end
        end
    end
    local changed=false
    for _,row in ipairs(target) do
        if not row.itemID and names[row.name] then row.itemID=names[row.name];changed=true end
        byKey[itemKey(row)]=row
    end
    for _,row in ipairs(items) do
        local id=row.itemID or names[row.name]
        local key=id and "item:"..id or itemKey(row)
        local old=byKey[key]
        if old then
            if row.quantity>old.quantity then old.quantity=row.quantity;changed=true end
            if not old.name and row.name then old.name=row.name;changed=true end
        elseif #target<T.MAX_ITEMS then
            old=T.Copy(row);old.itemID=id or nil
            target[#target+1]=old;byKey[key]=old;changed=true
        end
    end
    return changed
end
function ns.CreateTreasureTracking(journal)
    local t={journal=journal,bagGUIDs={},recent={},status=Tr("Recognized world containers and portable contents record automatically; uncertain sources require Record a find.")}
    if ns.RegisterSectionVisibilityListener then
        ns.RegisterSectionVisibilityListener("treasure",function()
            t.active,t.pending,t.waiting,t.world,t.interaction,t.cast=nil,nil,nil,nil,nil,nil
            t.bagQueued,t.pendingReason=nil,nil
            t.bagGUIDs,t.recent={},{}
        end)
    end
    -- Match observed tooltip identity to the actual loot source, never to the
    -- current target or loot-chat text. Unknown object types stay manual.
    local function objectID(guid)
        if not T.Text(guid,160) then return end
        local id=guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)%-%x+$")
        id=tonumber(id);return T.Integer(id,1,2147483647) and id or nil
    end
    local function containerName(value)
        local name=T.Name(value);if not name then return end
        name=name:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
        for _,word in ipairs({"chest","crate","coffer","strongbox","footlocker","lockbox","cache","barrel","sack"}) do
            if name:lower():find("%f[%a]"..word.."%f[%A]") then return name end
        end
    end
    local function fresh(value,limit)
        return value and clock()>=value.at and clock()-value.at<=limit
    end
    local function worldFocus()
        local foci=T.Read(GetMouseFoci)
        if type(foci)=="table" then
            for _,focus in ipairs(foci) do if not T.Public(focus) or (focus~=WorldFrame and focus~=UIParent) then return false end end
            return true
        end
        local focus=T.Read(GetMouseFocus)
        return focus~=nil and (focus==WorldFrame or focus==UIParent)
    end
    function t:ObserveWorldCursor()
        if paused() or journal.readOnly then return end
        local data=T.Read(C_TooltipInfo and C_TooltipInfo.GetWorldCursor)
        local objectType=Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object
        if type(data)~="table" then return end
        self.world=nil
        if not objectType or not T.Public(data.type) or data.type~=objectType
            or not T.Public(data.lines) or type(data.lines)~="table" then return end
        local first=data.lines[1]
        local name=T.Public(first) and type(first)=="table" and containerName(first.leftText)
        if not name then return end
        local guid=T.Text(data.guid,160) and objectID(data.guid) and data.guid or nil
        local id=guid and objectID(guid) or (T.Integer(data.id,1,2147483647) and data.id)
        self.world={name=name,objectID=id,guid=guid,at=clock()}
    end
    function t:WorldSource(guid)
        local id=objectID(guid);if not id then return end
        -- Once a window is attributed, asynchronous slot updates retain its
        -- identity even if the mouse moves to another tooltip.
        local active=self.active and self.active.guid==guid and journal.encounters[self.active.id]
        local existing=active and journal:Get(active.kindID)
        if existing and existing.form=="world" then return {kindID=existing.id,world=true} end
        local candidate=self.pending or self.waiting
        if candidate and candidate.guid==guid and candidate.world then return candidate end
        -- The opening interaction owns this attribution window. A later hover
        -- must neither replace it nor bypass a conflicting clicked identity.
        local seen=fresh(self.interaction,3) and self.interaction or nil
        -- Loot can arrive before SUCCEEDED (or without that notification).
        -- A pending Opening plus the validated single world-loot source is
        -- evidence of inspection; a hover or unrelated cast is not.
        local opening=fresh(self.cast,30) and self.cast.spellID==3365 and self.cast or nil
        if not seen then seen=opening end
        if not seen and fresh(self.world,15) and self.world.objectID then seen=self.world end
        if not seen then return end
        if seen.objectID and seen.objectID~=id or seen.guid and seen.guid~=guid then return end
        if not seen.objectID and not fresh(self.interaction,3) and seen~=opening then return end
        local kindID
        for _,e in pairs(journal.kinds) do
            if e.form=="world" and e.objectID==id then kindID=e.id;break end
        end
        return {kindID=kindID,kind={name=seen.name,form="world",category="container",objectID=id},world=true}
    end
    function t:Status(message)
        if self.status==message then return end;self.status=message
        if self.onStatus then self.onStatus(message) end
    end
    function t:Expire()
        local now=clock()
        for guid,v in pairs(self.bagGUIDs) do if v.absentAt and now-v.absentAt>60 then self.bagGUIDs[guid]=nil end end
        for guid,v in pairs(self.recent) do if now-v.at>120 then self.recent[guid]=nil end end
        if self.world and now-self.world.at>15 then self.world=nil end
        if self.interaction and not fresh(self.interaction,3) then self.interaction=nil;self.openingState="interaction expired" end
        if self.cast and not fresh(self.cast,30) then self.cast=nil;self.openingState="cast expired" end
        if self.pending and now-self.pending.at>3 then self.pending=nil end
        if self.waiting and now-self.waiting.at>60 then self.waiting=nil end
        if self.active and now-self.active.at>60 then self.active=nil end
    end
    function t:ScanBags()
        if paused() then return end
        self:Expire()
        if journal.readOnly or not C_Container then return end
        local maximum=T.Integer(NUM_BAG_SLOTS,0,5) and NUM_BAG_SLOTS or 4
        local carried,seenGUIDs={},{}
        for _,v in pairs(journal.encounters) do if not v.reported and v.context=="carried" then carried[v.kindID]=true end end
        for bag=0,maximum do
            local slots=T.Read(C_Container.GetContainerNumSlots,bag)
            for slot=1,(T.Integer(slots,0,64) and slots or 0) do
                local info=T.Read(C_Container.GetContainerItemInfo,bag,slot)
                if type(info)=="table" and T.Public(info.hasLoot) and info.hasLoot==true and T.Integer(info.itemID,1,2147483647) then
                    local e=journal:FindItem(info.itemID)
                    if not e or not carried[e.id] then
                        local kind={name=T.Name(info.itemName) or "Item #"..info.itemID,itemID=info.itemID,form="portable",category="container"}
                        local err
                        e,err=journal:Record(e and e.id,kind,{context="carried",location=T.CurrentLocation("carried"),facts={sighted=true},capture="missing",items={}},"observed")
                        if not e and type(err)=="string" then self:Status(err) end
                        if e then carried[e.id]=true end
                    end
                    local loc=T.Read(ItemLocation and ItemLocation.CreateFromBagAndSlot,ItemLocation,bag,slot)
                    local guid=loc and T.Read(C_Item and C_Item.GetItemGUID,loc)
                    if e and T.Text(guid,160) and (self.bagGUIDs[guid] or T.Count(self.bagGUIDs)<384) then
                        self.bagGUIDs[guid]={kindID=e.id,itemID=info.itemID,at=clock()}
                        seenGUIDs[guid]=true
                    end
                end
            end
        end
        -- While a bag snapshot still contains an item, its opaque identity is
        -- useful even after a long idle. Grace begins when a later snapshot
        -- no longer finds it, allowing an autoloot-consumed item to correlate.
        for guid,v in pairs(self.bagGUIDs) do if not seenGUIDs[guid] and not v.absentAt then v.absentAt=clock() end end
    end
    function t:ReadLoot()
        self:Expire()
        self:ObserveWorldCursor()
        if T.Read(IsFishingLoot)~=false then return nil,Tr("Fishing context unavailable or fishing loot.") end
        local n=T.Read(GetNumLootItems)
        if n==0 then return nil,Tr("No readable loot slots."),"empty" end
        if not T.Integer(n,1,T.MAX_ITEMS) then return nil,Tr("No readable loot slots.") end
        local sample={items={},at=clock()};local byItem={}
        for slot=1,n do
            local sources={returns(GetLootSourceInfo,slot)}
            -- Coin rows can report zero quantity. They still need the same
            -- exact source as every item; never let coins mask mixed loot.
            local moneyType=Enum and Enum.LootSlotType and Enum.LootSlotType.Money or LOOT_SLOT_MONEY
            local slotType=T.Read(GetLootSlotType,slot)
            local coin=moneyType~=nil and slotType==moneyType
            -- Looted rows can remain as explicit None holes until the window
            -- closes. An unreadable occupied row must still reject the sample.
            if slotType~=0 or #sources>0 then
                if #sources~=2 or not T.Text(sources[1],160) or not T.Integer(sources[2],coin and 0 or 1,1000000) then return nil,Tr("Loot source missing or mixed.") end
                local guid=sources[1];local known=self.bagGUIDs[guid] or self:WorldSource(guid)
                if not known then
                    if objectID(guid) then
                        local seen=self.interaction or self.world or self.cast
                        return nil,"World loot has no matching container tooltip or recent opening interaction. Source: "..guid
                            .."; observed container: "..(seen and seen.name or "none")
                            .."; tooltip object ID: "..tostring(seen and seen.objectID or "none")
                            .."; opening: "..(self.lastOpening or "none").."."
                            .." Cast pending: "..tostring(self.cast~=nil).."; interaction active: "..tostring(self.interaction~=nil)
                            .."; opening state: "..(self.openingState or "none").."."
                    end
                    -- Retain the rejected readable identity so native client
                    -- differences can be diagnosed after the loot window closes.
                    local seen=self.interaction or self.world or self.cast
                    return nil,"Loot source is not a recognized container. Source: "..guid
                        .."; observed container: "..(seen and seen.name or "none").."."
                end
                if sample.guid and sample.guid~=guid then return nil,Tr("Loot slots have different sources.") end
                sample.guid,sample.kindID,sample.kind,sample.world=guid,known.kindID,known.kind,known.world
                local link=T.Read(GetLootSlotLink,slot)
                local id=type(link)=="string" and tonumber(link:match("item:(%d+)"))
                local _,name,quantity=returns(GetLootSlotInfo,slot)
                name=T.Name(name)
                local itemType=Enum and Enum.LootSlotType and Enum.LootSlotType.Item or LOOT_SLOT_ITEM
                id=T.Integer(id,1,2147483647) and id or nil
                if (id or (itemType~=nil and slotType==itemType and name))
                    and T.Integer(quantity,1,1000000) and quantity==sources[2] then
                    local key=id and "item:"..id or "name:"..name
                    local row=byItem[key] or {itemID=id,name=name,quantity=0}
                    byItem[key]=row;row.quantity=row.quantity+quantity
                    if row.quantity>1000000 then return end
                end
            end
        end
        for _,row in pairs(byItem) do sample.items[#sample.items+1]=row end
        table.sort(sample.items,function(a,b)
            if a.itemID and b.itemID then return a.itemID<b.itemID end
            if a.itemID or b.itemID then return a.itemID~=nil end
            return a.name<b.name
        end)
        if not sample.guid then return nil,Tr("No readable loot slots."),"empty" end
        sample.location=T.CurrentLocation(sample.world and "world" or "opened");return sample
    end
    function t:Capture(sample)
        if not sample or journal.readOnly then return end
        if #sample.items==0 then
            if not self.active then self:Status(Tr("Container identified; waiting for readable contents.")) end
            return
        end
        local previous=self.recent[sample.guid]
        if previous and previous.suppressed then return end
        if not previous and T.Count(self.recent)>=128 then self:Status(Tr("Automatic correlation buffer is full; use Record a find."));return end
        local encounter=previous and journal.encounters[previous.id]
        local newlyRecorded=not encounter
        if not encounter then
            local _,v=journal:Record(sample.kindID,sample.kind,{context=sample.world and "world" or "opened",location=sample.location,
                facts={inspected=true},capture="partial",items=sample.items},"observed")
            if type(v)~="table" then self:Status(type(v)=="string" and v or Tr("Capture unavailable."));return end
            encounter=v
        else
            if mergeItems(encounter.items,sample.items) then journal:Changed(encounter.kindID) end
        end
        self.recent[sample.guid]={id=encounter.id,at=clock()}
        self.active={guid=sample.guid,id=encounter.id,at=clock()}
        self.waiting=nil
        if newlyRecorded and self.onContentsRecorded then self.onContentsRecorded(journal:Get(encounter.kindID),encounter) end
        self:Status((sample.world and Tr("World container") or "Portable")..Tr(" contents recorded (partial observation)."))
    end
    function t:UpdateLoot(polling)
        self:Expire()
        local context=self.active or self.waiting or self.pending
        if not context then return end
        local sample=self:ReadLoot()
        if not sample or sample.guid~=context.guid then return end
        if self.pending and not self.active and not self.waiting then
            mergeItems(self.pending.items,sample.items)
        else
            local at=context.at
            self:Capture(sample)
            -- Polling must not keep an abandoned window alive indefinitely.
            if polling and self.active then self.active.at=at end
        end
    end
    function t:Event(event,...)
        if paused() then return end
        self:Expire()
        if event=="GLOBAL_MOUSE_DOWN" then
            local button=...
            local worldClick=T.Public(button) and button=="RightButton" and worldFocus()
            -- Mouse notifications are not evidence that a named Opening ended.
            -- Retain its bounded context through left/right click spam and UI
            -- clicks; only an identified conflicting container invalidates it.
            local opening=fresh(self.cast,30) and self.cast.spellID==3365 and self.cast
                or fresh(self.interaction,3) and self.interaction.spellID==3365 and self.interaction
            if opening and T.Public(button) and (button=="LeftButton" or button=="RightButton") then
                local seen
                if worldClick then
                    self:ObserveWorldCursor()
                    seen=fresh(self.world,0.5) and self.world or nil
                end
                if not seen or (seen.name==opening.name
                    and (not seen.objectID or not opening.objectID or seen.objectID==opening.objectID)
                    and (not seen.guid or not opening.guid or seen.guid==opening.guid)) then
                    self.openingState="opening retained through mouse down"
                    return
                end
            end
            self.openingState="cleared by mouse down"
            self.interaction=nil;self.cast=nil;self.pending=nil
            if not worldClick then self.world=nil;return end
            self:ObserveWorldCursor()
            if fresh(self.world,0.5) then self.interaction=T.Copy(self.world);self.interaction.at=clock() end
            return
        elseif event=="UNIT_SPELLCAST_SENT" then
            local unit,target,castGUID,spellID=...
            if not T.Public(unit) or unit~="player" then return end
            local clicked=fresh(self.interaction,0.5) and self.interaction or nil
            self.cast=nil;self.interaction=nil;self.pending=nil
            local name=containerName(target)
            -- Opening can omit its target name. Carry only a just-clicked
            -- world container through this specific cast, never an arbitrary
            -- spell or hover. Completion and exact loot-source checks remain.
            local unnamed=T.Public(target) and (target==nil or target=="")
            local opening=T.Public(spellID) and spellID==3365
            local castID=T.Text(castGUID,160) and castGUID or nil
            local missingCastID=T.Public(castGUID) and (castGUID==nil or castGUID=="")
            if not name and unnamed and opening and clicked then name=clicked.name end
            self.lastOpening="spell "..(T.Integer(spellID,1,2147483647) and tostring(spellID) or "unreadable")
                ..", target "..(T.Name(target) or "none")..", clicked "..(clicked and clicked.name or "none")
                ..", cast GUID "..(castID and "present" or (missingCastID and "missing" or "unreadable"))
            self.openingState="sent rejected"
            -- A public absent cast GUID must not discard a named Opening.
            -- Keep the same bounded single-world-source checks; restricted or
            -- malformed identifiers and other spells cannot use this path.
            if name and (castID or (opening and missingCastID)) and T.Integer(spellID,1,2147483647) then
                self:ObserveWorldCursor()
                local seen=clicked and clicked.name==name and clicked
                    or (fresh(self.world,0.5) and self.world.name==name and self.world or nil)
                self.world=seen
                self.cast={name=name,guid=seen and seen.guid,objectID=seen and seen.objectID,
                    castGUID=castID,spellID=spellID,at=clock()}
                self.openingState="pending"
            else self.world=nil end
            return
        elseif event=="UNIT_SPELLCAST_SUCCEEDED" or event=="UNIT_SPELLCAST_FAILED" or event=="UNIT_SPELLCAST_FAILED_QUIET" or event=="UNIT_SPELLCAST_INTERRUPTED" then
            local unit,castGUID,spellID=...
            if T.Public(unit) and unit=="player" and self.cast and T.Public(castGUID) and T.Public(spellID)
                and (self.cast.castGUID==castGUID or (not self.cast.castGUID
                    and (castGUID==nil or castGUID=="" or T.Text(castGUID,160)))) and self.cast.spellID==spellID then
                self.openingState=event
                if event=="UNIT_SPELLCAST_SUCCEEDED" then self.interaction=self.cast;self.interaction.at=clock()
                else self.interaction=nil;self.world=nil;self.pending=nil end
                self.cast=nil
            end
            return
        end
        if event=="PLAYER_ENTERING_WORLD" then self.active=nil;self.pending=nil;self.waiting=nil;self.world=nil;self.interaction=nil;self.cast=nil;self.lastOpening=nil;self.openingState=nil;self.bagGUIDs={};self.recent={} end
        if event=="BAG_UPDATE_DELAYED" or event=="PLAYER_ENTERING_WORLD" then
            if self.bagQueued then return end;self.bagQueued=true
            local function scan() self.bagQueued=false;self:ScanBags() end
            if C_Timer and type(C_Timer.After)=="function" then sectionAfter(0.25,scan) else scan() end
        elseif event=="LOOT_READY" then
            local previous=self.pending
            local sample,reason,state=self:ReadLoot()
            if not sample and state=="empty" then sample=previous end
            if sample and previous and sample.guid==previous.guid then mergeItems(sample.items,previous.items) end
            self.active=nil;self.waiting=nil;self.pending=sample;self.pendingReason=reason
            if not self.pending and (self.world or self.interaction or self.cast
                or (self.pendingReason and self.pendingReason:find("World loot",1,true))) then
                self:Status(Tr("Capture skipped: ")..(self.pendingReason or Tr("Source unavailable.")))
            end
        elseif event=="LOOT_OPENED" then
            local _,isFromItem=...
            if not T.Public(isFromItem) or (isFromItem~=nil and type(isFromItem)~="boolean") or T.Read(IsFishingLoot)~=false then
                self.pending=nil;self.active=nil;self.waiting=nil;self:Status(Tr("Capture skipped: fishing or unreadable loot context."));return
            end
            local current,reason,state=self:ReadLoot()
            -- A nonempty but unreadable/different window must not inherit the
            -- READY snapshot. Only an autoloot-cleared window can use it alone.
            local sample=current or (state=="empty" and self.pending)
            -- Exact bag GUID attribution is stronger than the optional origin
            -- flag, which can be absent/false for opened clams on this client.
            -- ReadLoot already requires every slot to match that observed item.
            if sample and sample.world and isFromItem==true then
                self.pending=nil;self.active=nil;self.waiting=nil;self:Status(Tr("Capture skipped: container and loot-window type disagree."));return
            end
            if current and self.pending and current.guid~=self.pending.guid then self.pending=nil;self.active=nil;self.waiting=nil;self:Status(Tr("Capture skipped: loot source changed while opening."));return end
            if current and self.pending then
                mergeItems(current.items,self.pending.items)
            end
            if not sample and (self.world or self.interaction or self.cast or isFromItem==true) then
                self:Status(Tr("Capture skipped: ")..((T.Read(GetNumLootItems)==0 and self.pendingReason) or reason or self.pendingReason or Tr("Source unavailable.")))
            end
            self.pending=nil;self.pendingReason=nil;self.active=nil;self.waiting=sample;self:Capture(sample)
        elseif event=="LOOT_SLOT_CHANGED" or event=="LOOT_SLOT_CLEARED" then
            self:UpdateLoot()
        elseif event=="LOOT_CLOSED" then
            self:UpdateLoot()
            -- Autoloot can close without OPENED. READY already checked fishing,
            -- every slot's exact source and readable item quantities. Preserve
            -- only that fresh snapshot; OPENED rejections clear it beforehand.
            if fresh(self.pending,3) then self:Capture(self.pending) end
            if not self.active and (self.pending or self.waiting) then
                self:Status(Tr("Container identified, but no readable item contents were captured."))
            end
            self.active=nil;self.pending=nil;self.waiting=nil;self.interaction=nil;self.cast=nil
            self.openingState="loot closed"
            for guid,v in pairs(self.recent) do if v.suppressed then self.recent[guid]=nil end end
        elseif event=="GET_ITEM_INFO_RECEIVED" or event=="ITEM_DATA_LOAD_RESULT" then
            self:UpdateLoot()
            local id=...;if T.Integer(id,1,2147483647) and journal.requested[id] then
                if journal.metadata[id] then journal.metadataCount=math.max(0,journal.metadataCount-1) end
                journal.metadata[id]=nil;journal:Changed()
            end
        end
    end
    local frame=CreateFrame("Frame");t.frame=frame
    journal.onRemove=function(id)
        -- Ignore duplicate signals from the currently open window only. A new
        -- opening must be free to rediscover the same item immediately.
        local active=t.active and t.active.id==id
        for guid,v in pairs(t.recent) do if v.id==id then
            if active then v.suppressed=true else t.recent[guid]=nil end
        end end
        if t.active and t.active.id==id then t.active=nil;t.pending=nil;t.waiting=nil end
    end
    for _,event in ipairs({"GLOBAL_MOUSE_DOWN","UNIT_SPELLCAST_SENT","UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_FAILED_QUIET","UNIT_SPELLCAST_INTERRUPTED","PLAYER_ENTERING_WORLD","BAG_UPDATE_DELAYED","LOOT_READY","LOOT_OPENED","LOOT_SLOT_CHANGED","LOOT_SLOT_CLEARED","LOOT_CLOSED","GET_ITEM_INFO_RECEIVED","ITEM_DATA_LOAD_RESULT"}) do
        pcall(frame.RegisterEvent,frame,event)
    end
    frame:SetScript("OnEvent",function(_,event,...) t:Event(event,...) end)
    local objectType=Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object
    if objectType and TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall)=="function" then
        TooltipDataProcessor.AddTooltipPostCall(objectType,function(tooltip) if tooltip==GameTooltip then t:ObserveWorldCursor() end end)
    end
    if GameTooltip and type(GameTooltip.SetWorldCursor)=="function" and type(hooksecurefunc)=="function" then
        hooksecurefunc(GameTooltip,"SetWorldCursor",function() t:ObserveWorldCursor() end)
    end
    local elapsed=0
    frame:SetScript("OnUpdate",function(_,dt)
        if paused() then return end
        elapsed=elapsed+dt;if elapsed>=0.2 then elapsed=0;t:ObserveWorldCursor();t:UpdateLoot(true) end
    end)
    return t
end
