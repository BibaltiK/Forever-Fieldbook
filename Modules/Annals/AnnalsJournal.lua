local _,ns=...
local Tr=ns.Tr
local A={SCHEMA=1,MAX_POINTS=256};ns.Annals=A
function A.Public(v) return not (issecretvalue and issecretvalue(v)) end
function A.Int(v,lo,hi) return A.Public(v) and type(v)=='number' and v==math.floor(v) and v>=lo and v<=hi end
function A.Text(v,n) return A.Public(v) and type(v)=='string' and #v<=n and not v:find('%c') end
function A.RewardName(v) return A.Text(v,240) and v:find('%S') and v or nil end
function A.QuestText(v)
    return A.Public(v) and type(v)=='string' and #v>0 and #v<=16384
        and not v:gsub('[\r\n\t]',''):find('%c')
end
function A.Read(fn,...)
    if type(fn)~='function' then return end
    local ok,v=pcall(fn,...);if ok and A.Public(v) then return v end
end
function A.Now() return A.Read(time) or 0 end
function A.Copy(v)
    if type(v)~='table' then return v end
    local out={};for k,x in pairs(v) do out[k]=A.Copy(x) end;return out
end
function A.JourneyInstance(kind) return kind=='party' or kind=='raid' or kind=='scenario' end
function A.GatheringActivity()
    if type(UnitCastingInfo)~='function' then return end
    local ok,name,_,_,_,_,_,_,_,spellID=pcall(UnitCastingInfo,'player')
    if not ok or not A.Public(name) then return end
    if name==nil then return false end
    if not A.Int(spellID,1,2147483647) or not ns.GatheringCastKind then return end
    return ns.GatheringCastKind(spellID) and 'gathering' or false
end
function A.Location()
    local p={zone=A.Read(GetRealZoneText),subzone=A.Read(GetSubZoneText),level=A.Read(UnitLevel,'player')}
    local instance=A.Read(function() local _,kind=IsInInstance();return kind end)
    if A.JourneyInstance(instance) then p.instanceType=instance end
    local ghost,dead,taxi=A.Read(UnitIsGhost,'player'),A.Read(UnitIsDeadOrGhost,'player'),A.Read(UnitOnTaxi,'player')
    if ghost==true or ghost==1 then p.state='ghost'
    elseif dead==true or dead==1 then p.state='dead'
    elseif taxi==true or taxi==1 then p.state='flight'
    elseif dead==false or dead==0 then p.state='alive' end
    local combat=A.Read(UnitAffectingCombat,'player')
    if combat==true or combat==1 then p.combat=true
    elseif combat==false or combat==0 then p.combat=false end
    p.activity=A.GatheringActivity()
    local mounted=A.Read(IsMounted)
    if mounted==true or mounted==1 then
        local speed=A.Read(function() local _,run=GetUnitSpeed('player');return run end)
        if type(speed)=='number' and speed>=11 then p.mount=speed>=14 and 100 or 60 end
    elseif mounted==false or mounted==0 then p.mount=0 end
    if not A.Text(p.zone,160) then p.zone=nil end
    if not A.Text(p.subzone,160) then p.subzone=nil end
    if not A.Int(p.level,1,1000) then p.level=nil end
    local E=ns.AtlasEnvironment
    local mapID=A.Read(C_Map and C_Map.GetBestMapForUnit,'player')
    -- Position is queried in exactly the stored map, including Micro maps.
    local pos=E and E.Position(mapID)
    if pos then p.mapID,p.x,p.y=pos.mapID,pos.x,pos.y
    elseif A.Int(mapID,1,2147483647) then p.mapID=mapID end
    return p
end
local kinds={accepted=true,removed=true,completed=true,discovery=true,flight=true,death=true,levelup=true,hearth=true,teleport=true,crossing=true,battleground=true,instance=true,login=true,logout=true,gap=true}
local function validItem(v)
    return type(v)=='table' and (A.Int(v.itemID,1,2147483647) or A.Int(v.currencyID,1,2147483647) or A.Int(v.spellID,1,2147483647)) and A.Int(v.quantity,0,2147483647)
        and (v.name==nil or A.Text(v.name,240)) and (v.icon==nil or A.Int(v.icon,1,2147483647))
        and (v.quality==nil or A.Int(v.quality,0,8))
        and (v.link==nil or (A.Text(v.link,2048) and v.link:match('^item:[%d:%-]+$') and tonumber(v.link:match('^item:(%d+)'))==v.itemID))
end
function A.ValidEvent(e)
    if type(e)~='table' or not A.Int(e.at,0,9999999999) or not kinds[e.kind]
        or not A.Text(e.title,240) or (e.questID~=nil and not A.Int(e.questID,1,2147483647)) then return false end
    for _,k in ipairs({'zone','subzone'}) do if e[k]~=nil and not A.Text(e[k],160) then return false end end
    if e.level~=nil and not A.Int(e.level,1,1000) then return false end
    if e.killer~=nil then
        local k=e.killer
        if e.kind~='death' or type(k)~='table' then return false end
        for _,key in ipairs({'name','race','class','environment','ability'}) do
            if k[key]~=nil and not A.RewardName(k[key]) then return false end
        end
        if k.level~=nil and not A.Int(k.level,1,1000) then return false end
        if k.spellID~=nil and not A.Int(k.spellID,1,2147483647) then return false end
        if k.player~=nil and type(k.player)~='boolean' then return false end
        if not k.name and not k.environment then return false end
    end
    if e.sequence~=nil and not A.Int(e.sequence,1,1000000000000) then return false end
    if e.mapID~=nil and not A.Int(e.mapID,1,2147483647) then return false end
    if e.instanceType~=nil and not A.JourneyInstance(e.instanceType) then return false end
    if e.instanceName~=nil and not A.Text(e.instanceName,160) then return false end
    if e.instanceID~=nil and not A.Int(e.instanceID,1,2147483647) then return false end
    if e.instanceAction~=nil and (e.kind~='instance' or (e.instanceAction~='enter' and e.instanceAction~='exit')) then return false end
    for _,k in ipairs({'x','y'}) do if e[k]~=nil and not A.Int(e[k],0,10000) then return false end end
    if e.link~=nil and (type(e.link)~='table' or not A.Text(e.link.section,40) or not A.Text(e.link.key,500)
        or not A.Text(e.link.identity,500)) then return false end
    local r=e.reward
    if r~=nil then
        if type(r)~='table' or (r.chosen~=nil and not validItem(r.chosen)) or (r.automatic~=nil and type(r.automatic)~='table') then return false end
        if r.single~=nil and not validItem(r.single) then return false end
        if r.currencyOffers~=nil and type(r.currencyOffers)~='table' then return false end
        if r.count~=nil and not A.Int(r.count,0,64) then return false end
        if r.automaticCount~=nil and not A.Int(r.automaticCount,0,64) then return false end
        for _,key in ipairs({'questText','objectiveText'}) do if r[key]~=nil and not A.QuestText(r[key]) then return false end end
        if r.captureSource~=nil and not A.Text(r.captureSource,80) then return false end
        if r.capturedAt~=nil and not A.Int(r.capturedAt,e.at,9999999999) then return false end
        for _,key in ipairs({'choices','spellOffers'}) do
            if r[key]~=nil then
                if type(r[key])~='table' then return false end
                for i,v in pairs(r[key]) do if not A.Int(i,1,64) or not validItem(v) then return false end end
            end
        end
        for i,v in ipairs(r.currencyOffers or {}) do if i>64 or not validItem(v) then return false end end
        for i,v in ipairs(r.automatic or {}) do if i>64 or not validItem(v) then return false end end
        for _,k in ipairs({'xp','money','offeredXP','offeredMoney'}) do if r[k]~=nil and not A.Int(r[k],0,2147483647) then return false end end
    end
    return true
end
local function dense(t)
    local n=0;for k in pairs(t) do if not A.Int(k,1,100000000) then return false end;n=n+1 end
    for i=1,n do if t[i]==nil then return false end end;return true
end
function ns.CreateAnnalsJournal(saved)
    local readOnly=ns.InitializationBlocked or type(saved)~='table' or (saved.schema~=nil and saved.schema~=A.SCHEMA)
    if not readOnly then
        for _,k in ipairs({'events','segments','quests','pending','settings','seen'}) do
            if saved[k]~=nil and type(saved[k])~='table' then readOnly=true end
        end
        for _,k in ipairs({'events','segments'}) do if type(saved[k])=='table' and not dense(saved[k]) then readOnly=true end end
        -- Untrusted provisional data cannot be finalized into historical evidence.
        for _,p in pairs(type(saved.pending)=='table' and saved.pending or {}) do
            if type(p)~='table' or not A.Int(p.at,0,9999999999) or (p.kind~='completed' and p.kind~='removed' and p.kind~='accepted')
                or type(p.location)~='table' then readOnly=true end
            if type(p)=='table' and p.snapshot~=nil and not A.ValidEvent({kind='completed',at=0,title='',reward=p.snapshot}) then readOnly=true end
            if type(p)=='table' and p.kind=='accepted' and (type(p.reward)~='table' or not A.ValidEvent({kind='accepted',at=0,title='',reward=p.reward})) then readOnly=true end
        end
    end
    local db=not readOnly and saved or {events={},segments={},quests={},pending={},settings={},seen={}}
    if not readOnly then
        db.schema=A.SCHEMA
        for _,k in ipairs({'events','segments','quests','pending','settings','seen'}) do db[k]=db[k] or {} end
    end
    local j={db=db,readOnly=readOnly,revision=0,events={},days={},dayOrder={}}
    function j:StorageStatus(checkpoint)
        if self.readOnly then return Tr('Archive: read-only'),Tr('Saved data is unsupported; archive usage is unavailable. Original data is preserved.') end
        -- Estimate a readable Lua SavedVariables representation, including keys,
        -- escaped strings and table formatting. Never serialize or alter the store.
        local active={}
        local function size(value,depth)
            local kind=type(value)
            if kind=='string' then return #string.format('%q',value) end
            if kind=='number' or kind=='boolean' then return #tostring(value) end
            if kind~='table' or active[value] or depth>64 then return nil end
            active[value]=true
            local bytes=3+depth
            for key,item in pairs(value) do
                if checkpoint then checkpoint() end
                local k,v=size(key,depth+1),size(item,depth+1)
                if not k or not v then active[value]=nil;return nil end
                bytes=bytes+depth+1+1+k+4+v+2
            end
            active[value]=nil;return bytes
        end
        local bytes=size(db,0)
        if not bytes then return Tr('Archive: usage unavailable'),Tr('The Annals store contains data that cannot be estimated. Original data is preserved.') end
        local points,payload=0,0
        for _,segment in ipairs(db.segments) do
            if checkpoint then checkpoint() end
            if type(segment)=='table' and type(segment.data)=='string' then
                payload=payload+#segment.data;points=points+math.floor(#segment.data/9)
            end
        end
        return string.format(Tr('Archive: ~%.2f MiB'),bytes/1048576),
            string.format(Tr('%d estimated saved-data bytes\n%d event records • %d journey segments\n%d encoded points • %d trail payload bytes\nIncludes events, trail headers, quest tracking and settings for this character. No Annals archive size cap. Estimated Lua formatting; actual SavedVariables file size and memory usage differ.'),bytes,#db.events,#db.segments,points,payload)
    end
    function j:Sequence()
        if self.readOnly or ns.InitializationBlocked then return end
        db.sequence=(A.Int(db.sequence,0,999999999999) and db.sequence or #db.events)+1
        return db.sequence
    end
    function j:Index(e,id)
        if not A.ValidEvent(e) or e.kind=='gap' then return end
        self.events[#self.events+1]={event=e,id=id}
        local day=math.floor(e.at/86400)
        if not self.days[day] then self.days[day]={};self.dayOrder[#self.dayOrder+1]=day end
        self.days[day][#self.days[day]+1]=id
    end
    for id,e in ipairs(db.events) do j:Index(e,id) end
    function j:Append(kind,title,extra,location,at,skipTrail)
        if self.readOnly or ns.InitializationBlocked or not kinds[kind] or kind=='gap' then return end
        local e=A.Copy(location or A.Location());e.kind=kind;e.at=at or A.Now()
        e.title=A.Text(title,240) and title or 'Unknown entry'
        for k,v in pairs(extra or {}) do e[k]=A.Copy(v) end
        e.sequence=e.sequence or self:Sequence()
        if not A.ValidEvent(e) then return end
        local id=#db.events+1;db.events[id]=e;self:Index(e,id);self.revision=self.revision+1
        if self.trail and not skipTrail then self.trail:Sample(e,true) end
        if self.onChange then self.onChange(id) end
        return e,id
    end
    function j:Quest(kind,id,title,reward,location,at,token,sequence,skipTrail)
        if self.readOnly or not A.Int(id,1,2147483647) then return end
        local old=db.quests[id]
        if type(old)=='table' and old.kind==kind and (not token or token==old.token) then return end
        local e,index=self:Append(kind,title or (type(old)=='table' and old.title) or ('Quest #'..id),
            {questID=id,reward=reward,sequence=sequence},location,at,skipTrail)
        if e then db.quests[id]={kind=kind,title=e.title,at=e.at,token=token};return e,index end
    end
    function j:Discover(section,key,title,icon,identity)
        if self.readOnly or not A.Text(section,40) or not A.Text(key,500) then return end
        local unique=section..'\031'..key..'\031'..tostring(identity or '')
        if db.seen[unique] then return end
        local e=self:Append('discovery',title,{link={section=section,key=key,identity=identity or '',icon=icon}})
        if e then db.seen[unique]=true end
        return e
    end
    local history,historyRevision,inferred
    local function orderedHistory()
        if historyRevision==j.revision then return history end
        local ordered={}
        for _,row in ipairs(j.events) do ordered[#ordered+1]=row end
        table.sort(ordered,function(a,b)
            if a.event.at~=b.event.at then return a.event.at<b.event.at end
            local sa,sb=a.event.sequence or a.id,b.event.sequence or b.id
            if sa~=sb then return sa<sb end
            return a.id<b.id
        end)
        history,inferred={},{}
        local openSession,highestLevel
        local i=1
        while i<=#ordered do
            -- A quest and its level-up callback can arrive in either order in one second.
            local at=ordered[i].event.at
            local after=i
            local reached={}
            while ordered[after] and ordered[after].event.at==at do
                local e=ordered[after].event
                if e.kind=='levelup' and e.level then reached[e.level]=true end
                after=after+1
            end
            while i<after do
                local row=ordered[i]
                local e=row.event
                local reason
                if e.kind=='login' then
                    if openSession then reason=Tr('No logout recorded between logins') end
                    openSession=true
                elseif e.kind=='logout' then openSession=false end
                if e.level and (not highestLevel or e.level>highestLevel) then
                    if highestLevel then
                        for level=highestLevel+1,e.level do
                            if not reached[level] then
                                local missing=Tr('No level-up recorded for level ')..level
                                reason=reason and reason..'. '..missing or missing
                                break
                            end
                        end
                    end
                    highestLevel=e.level
                end
                if reason then
                    local gap={kind='gap',title=reason,at=at,level=e.level}
                    inferred[-row.id]=gap
                    history[#history+1]={event=gap,id=-row.id}
                end
                history[#history+1]=row
                i=i+1
            end
        end
        historyRevision=j.revision
        return history
    end
    function j:GetEvent(id)
        if id<0 then orderedHistory();return inferred[id] end
        return db.events[id]
    end
    function j:Range(first,last,filter,level)
        local out={}
        for _,row in ipairs(orderedHistory()) do local e=row.event
            if e.at>=first and e.at<=last and (not filter or filter=='all' or e.kind==filter or (type(filter)=='table' and filter[e.kind]==true))
                and (not level or e.level==level) then out[#out+1]=row end
        end
        return out
    end
    -- Display filters must never change which offline intervals are skipped.
    function j:PlaybackClock(first,last)
        local clock={first=first,last=last,gaps={}}
        local exit
        for _,row in ipairs(self:Range(0,9999999999)) do
            local e=row.event
            if e.kind=='logout' then exit=e.at
            elseif e.kind=='login' then
                if exit and e.at>exit then
                    local lo,hi=math.max(first,exit),math.min(last,e.at)
                    if hi>lo then clock.gaps[#clock.gaps+1]={lo=lo,hi=hi} end
                end
                exit=nil
            elseif exit then exit=nil end
        end
        function clock:Offset(at)
            at=math.max(self.first,math.min(self.last,at))
            local value=at-self.first
            for _,gap in ipairs(self.gaps) do
                if at<=gap.lo then break end
                value=value-math.min(at-gap.lo,gap.hi-gap.lo)
            end
            return value
        end
        function clock:Stamp(value,backward)
            value=math.max(0,math.min(self.total,value))
            local at=self.first+value
            for _,gap in ipairs(self.gaps) do
                if at<gap.lo or (backward and at==gap.lo) then break end
                at=at+gap.hi-gap.lo
            end
            return math.min(self.last,at)
        end
        clock.total=clock:Offset(last)
        return clock
    end
    function j:Bounds()
        local lo,hi
        for _,row in ipairs(self.events) do local t=row.event.at;lo=math.min(lo or t,t);hi=math.max(hi or t,t) end
        for _,s in ipairs(db.segments) do if type(s)=='table' and A.Int(s.at,0,9999999999) and A.Int(s.finish,s.at,9999999999) then
            lo=math.min(lo or s.at,s.at);hi=math.max(hi or s.finish,s.finish)
        end end
        return lo or A.Now(),hi or A.Now()
    end
    return j
end
