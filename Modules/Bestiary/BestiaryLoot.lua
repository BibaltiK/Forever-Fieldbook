local _, ns = ...
local function paused()
    return ns.InitializationBlocked or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("bestiary")
end
local function read(fn,...)
    if type(fn)~="function" then return end
    local ok,value,second=pcall(fn,...)
    if ok and not (issecretvalue and (issecretvalue(value) or issecretvalue(second))) then return value end
end
local function readSources(slot)
    if type(GetLootSourceInfo)~="function" then return end
    local sources={pcall(GetLootSourceInfo,slot)}
    if not sources[1] then return end
    if issecretvalue then
        for i=2,#sources do if issecretvalue(sources[i]) then return end end
    end
    return sources
end
local sourceUnits={"target","mouseover","softenemy"}
-- Opt-in runtime trace; no saved data, chat spam or restricted-value inspection.
local diagnostics={enabled=false,rows={}}
ns.PickpocketDiagnostics=diagnostics
function diagnostics:Log(event,...)
    if not self.enabled then return end
    local parts={string.format("%.3f",read(GetTime) or 0),event}
    for i=1,select("#",...) do
        local v=select(i,...)
        if issecretvalue and issecretvalue(v) then v="<restricted>"
        elseif v==nil then v="<nil>"
        elseif type(v)=="string" then v=v:gsub("|",""):gsub("[%c]"," "):sub(1,120)
        elseif type(v)~="number" and type(v)~="boolean" then v="<"..type(v)..">" end
        parts[#parts+1]=tostring(v)
    end
    self.rows[#self.rows+1]=table.concat(parts," | ")
    if #self.rows>200 then table.remove(self.rows,1) end
end
function diagnostics:Report()
    return "Pickpocket cash trace v1 (runtime only)\n"..table.concat(self.rows,"\n")
end
function ns.StartBestiaryLoot(journal)
    if journal.lootObserver then return journal.lootObserver end
    local frame=CreateFrame("Frame")
    journal.lootObserver=frame
    local pending, buffered, moneyContext
    if ns.RegisterSectionVisibilityListener then
        ns.RegisterSectionVisibilityListener("bestiary",function()
            if moneyContext then moneyContext.invalid=true end
            pending,buffered,moneyContext=nil,nil,nil
        end)
    end
    -- Runtime-only evidence: Cash Flow still owns amounts and balance changes.
    local function clock() return read(GetTime) or 0 end
    local function discardMoney()
        diagnostics:Log("context discarded",moneyContext and moneyContext.cast,moneyContext and moneyContext.confirmed)
        if moneyContext and not (moneyContext.taken and moneyContext.confirmed) then moneyContext.invalid=true end
        moneyContext=nil
    end
    local function confirmMoney()
        if pending and pending.succeeded and moneyContext and moneyContext.cast==pending.cast
            and not moneyContext.invalid and clock()-pending.at<=3 then
            moneyContext.confirmed=true
            moneyContext.windowEvidence=pending.moneyWindow==true
            if pending.windowEvidence then moneyContext.expires=nil else moneyContext.expires=pending.at+3 end
        end
    end
    -- The next loot event must see the current target and its current death state.
    local function liveState(guid,units)
        for index,token in ipairs(sourceUnits) do
            local unit=units[index]
            if not unit then
                unit={guid=read(UnitGUID,token)}
                units[index]=unit
            end
            if unit.guid==guid then
                if not unit.checked then
                    unit.dead=read(UnitIsDead,token)
                    unit.checked=true
                end
                return unit.dead
            end
        end
    end
    ns.TakePickpocketMoneyContext=function()
        local context=moneyContext
        local available=context and not context.taken and not context.invalid
            and (not context.expires or clock()<=context.expires)
        if not available and not diagnostics.enabled then return end
        local state=context and liveState(context.guid,{})
        diagnostics:Log("cash context requested: cast/confirmed/taken/invalid/expires/alive",
            context and context.cast,context and context.confirmed,context and context.taken,
            context and context.invalid,context and context.expires,state)
        if available and state==false then
            diagnostics:Log("cash context accepted",context.cast)
            context.taken=true
            return context
        end
    end
    local function sourceSample(corpses,units,guid)
        if type(guid)~="string" or (pending and (pending.guid~=guid or pending.failed)) then return end
        if corpses[guid] then return corpses[guid] end
        local id=tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
        local entry=id and journal.entries[id]
        if not entry or not entry.personalEncountered then return end
        local pocket=pending~=nil
        local living=liveState(guid,units)==false
        if pocket~=living then return end
        local sample={id=id,entry=entry,items={},pocket=pocket,key=pending and pending.cast or guid}
        corpses[guid]=sample
        return sample
    end
    local function snapshot(replay)
        if pending and clock()-pending.at>3 then
            pending=nil;buffered=nil;discardMoney()
            if replay then return end -- Expired cast evidence is not a current corpse window.
        end
        if not replay and read(IsFishingLoot)==true then discardMoney();return end
        local count=replay and 0 or read(GetNumLootItems)
        diagnostics:Log("snapshot: replay/count",replay~=nil,count)
        if type(count)~="number" then
            if not replay then discardMoney() end
            return
        end
        local corpses=replay or {}
        local units={}
        local expected=pending and pending.guid or moneyContext and moneyContext.guid
        local matchingSource,moneySlot,conflictingSource=false,false,false
        for slot=1,replay and 0 or count do
            local sources=readSources(slot)
            if (pending or diagnostics.enabled) and not moneySlot and read(GetLootSlotType,slot)==2 then moneySlot=true end
            local itemID
            for i=2,sources and #sources or 0,2 do
                local guid,quantity=sources[i],sources[i+1]
                if expected then
                    if guid==expected then matchingSource=true else conflictingSource=true end
                end
                local sample=sourceSample(corpses,units,guid)
                if sample and type(quantity)=="number" and quantity>0 then
                    if itemID==nil then
                        local link=read(GetLootSlotLink,slot)
                        itemID=type(link)=="string" and tonumber(link:match("item:(%d+)")) or false
                    end
                    if itemID then sample.items[itemID]=(sample.items[itemID] or 0)+quantity end
                end
            end
        end
        if not replay and pending and pending.guid then
            if conflictingSource or liveState(pending.guid,units)~=false then
                discardMoney()
            elseif matchingSource or moneySlot then
                -- Some coin slots have no source GUID. A successful matched cast,
                -- living unit and money window still identify this interaction.
                pending.windowEvidence=true
                pending.moneyWindow=pending.moneyWindow or moneySlot
                confirmMoney()
            end
        end
        if not replay and not pending and moneyContext then
            -- Native autoloot can close and reopen the same living coin source.
            -- Keep only the already-confirmed window, inside its close grace.
            if not moneyContext.confirmed or not moneyContext.windowEvidence
                or moneyContext.invalid or not moneyContext.expires or clock()>moneyContext.expires
                or not matchingSource or conflictingSource or liveState(moneyContext.guid,units)~=false then
                discardMoney()
            end
        end
        diagnostics:Log("snapshot: matchingSource/moneySlot/conflict",matchingSource,moneySlot,conflictingSource)
        if pending and not pending.succeeded then
            if next(corpses) then buffered=corpses end
            return
        end
        for _,sample in pairs(corpses) do
            local changed,newItems=false,nil
            local entry=sample.entry
            if not sample.pocket and (moneyContext or diagnostics.enabled) then discardMoney() end
            local field=sample.pocket and "pickpocketLoot" or "loot"
            entry[field]=entry[field] or {samples=0,items={},recent={}}
            local loot=entry[field]
            local guid=sample.key
            local previous
            for _,record in ipairs(loot.recent) do if record.guid==guid then previous=record;break end end
            if not previous then
                previous={guid=guid,items={}}
                loot.recent[#loot.recent+1]=previous
                if #loot.recent>128 then table.remove(loot.recent,1) end
                loot.samples=loot.samples+1;changed=true
            end
            -- Preserve the maximum snapshot across autoloot and repeated opens.
            for id,quantity in pairs(sample.items) do
                local old=previous.items[id] or 0
                if quantity>old then
                    local item=loot.items[id]
                    if not item then
                        item={quantity=0,drops=0}
                        loot.items[id]=item
                        if journal.onLootChanged then
                            newItems=newItems or {}
                            newItems[#newItems+1]=id
                        end
                    end
                    item.quantity=item.quantity+quantity-old
                    if old==0 then item.drops=item.drops+1 end
                    if ns.ItemsRecordDrop then ns.ItemsRecordDrop(sample.id,sample.entry.name,id,quantity-old,sample.pocket,old==0) end
                    previous.items[id]=quantity;changed=true
                end
            end
            -- Loot does not change creature names, sorting, knowledge totals or combat history.
            if changed and journal.onLootChanged then journal.onLootChanged(sample.id,sample.pocket,newItems) end
        end
    end
    frame:RegisterEvent("LOOT_READY");frame:RegisterEvent("LOOT_OPENED")
    frame:RegisterEvent("LOOT_CLOSED");frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    for _,event in ipairs({"UNIT_SPELLCAST_SENT","UNIT_SPELLCAST_SUCCEEDED","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_INTERRUPTED"}) do
        frame:RegisterUnitEvent(event,"player")
    end
    frame:SetScript("OnEvent",function(_,event,unit,a,b,c)
        if paused() then return end
        if diagnostics.enabled then
            diagnostics:Log(event,unit,a,b,c)
            diagnostics:Log("state: pending/succeeded/guid/context",pending and pending.cast,
                pending and pending.succeeded,pending and pending.guid,moneyContext and moneyContext.cast)
        end
        if issecretvalue and (issecretvalue(unit) or issecretvalue(a) or issecretvalue(b) or issecretvalue(c)) then return end
        if event=="PLAYER_ENTERING_WORLD" then pending=nil;buffered=nil;discardMoney();return end
        if event=="LOOT_CLOSED" then
            if moneyContext then moneyContext.expires=clock()+1 end
            pending=nil;buffered=nil;return
        end
        if event=="UNIT_SPELLCAST_SENT" then
            if unit~="player" or c~=921 then return end
            pending={at=clock(),cast=b};buffered=nil
            if type(a)~="string" or type(b)~="string" then discardMoney();return end
            for _,token in ipairs(sourceUnits) do
                local guid=read(UnitGUID,token)
                if type(guid)=="string" and read(UnitName,token)==a and read(UnitIsDead,token)==false then
                    if pending.guid and pending.guid~=guid then pending.guid=nil;discardMoney();return end
                    pending.guid=guid
                end
            end
            diagnostics:Log("cast target matched",pending.guid)
            -- A repeat press while the same coin window is closing must not
            -- replace its proven source before PLAYER_MONEY arrives. Do not
            -- carry cast-only evidence, a different source, or consumed cash.
            local carry=moneyContext and moneyContext.confirmed and moneyContext.windowEvidence
                and not moneyContext.taken and not moneyContext.invalid and moneyContext.guid==pending.guid
                and (not moneyContext.expires or clock()<=moneyContext.expires)
            if carry then
                diagnostics:Log("coin window retained across repeat cast",moneyContext.cast,b)
            else
                discardMoney()
                if pending.guid then
                    moneyContext={name=a,guid=pending.guid,cast=b,expires=clock()+3,confirmed=false}
                end
            end
            return
        elseif event:find("^UNIT_SPELLCAST_") then
            if unit=="player" and pending and a==pending.cast and b==921 then
                pending.succeeded=event=="UNIT_SPELLCAST_SUCCEEDED"
                pending.failed=not pending.succeeded
                if pending.failed then
                    pending=nil;buffered=nil
                    if moneyContext and moneyContext.cast==a then discardMoney() end
                    return
                else confirmMoney() end
                if pending.succeeded then
                    local samples=buffered
                    local id=pending.guid and tonumber(pending.guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
                    local entry=id and journal.entries[id]
                    if not samples and entry and entry.personalEncountered then
                        samples={[pending.guid]={id=id,entry=entry,items={},pocket=true,key=pending.cast}}
                    end
                    if samples then snapshot(samples) end
                    buffered=nil
                end
            end
            return
        end
        snapshot()
    end)
    return frame
end
