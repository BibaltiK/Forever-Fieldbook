local _,ns=...
local Tr=ns.Tr
local D=ns.DiaryImport

-- Herbs from WoW Forever Diary (gather records with k = "herb") into the
-- Gatherer's Compendium. Each harvest is one interaction; the diary records only
-- successful harvests, so completed equals interactions for new entries. Fish records
-- belong to the Angler's Almanac and are not imported here.

local G={}
ns.GatheringDiaryImport=G
local SECTION="gathering"
local MAX_POINTS=256
local MAX_MAPS=64

local function ordered(t)
    local keys={}
    for k in pairs(t) do keys[#keys+1]=k end
    table.sort(keys,function(a,b)
        if type(a)==type(b) then return a<b end
        return type(a)<type(b)
    end)
    return keys
end
local function scaled(v)
    if type(v)~="number" or v~=v or v<0 or v>1 then return nil end
    return math.floor(v*10000+0.5)
end
local function stamp(v)
    if type(v)=="number" and v==math.floor(v) and v>=0 and v<=9999999999 then return v end
end

-- Plan only: reads the diary and the store, writes nothing.
function G.Plan(src,store)
    local plan={records={},report={herbs=0,fish=0,skipped=0,created=0,merged=0,locations=0,points=0}}
    local byID={}
    local zoneNames=D.ZoneNames(src)
    local gather=type(src.gather)=="table" and src.gather or {}
    for _,mapID in ipairs(ordered(gather)) do
        local list=gather[mapID]
        local zone=ns.GatheringName(zoneNames[mapID])
        for _,i in ipairs(ordered(type(list)=="table" and list or {})) do
            local r=list[i]
            if type(r)=="table" and r.k=="fish" then plan.report.fish=plan.report.fish+1
            elseif type(r)=="table" and r.k=="herb" then
                local name=ns.GatheringName(r.item)
                local t=stamp(r.t)
                local X,Y=scaled(r.x),scaled(r.y)
                if not name or not t then plan.report.skipped=plan.report.skipped+1
                else
                    local id="herb:"..string.lower(name)
                    local e=byID[id]
                    if not e then
                        e={id=id,name=name,kind="herb",interactions=0,firstSeen=t,lastSeen=t,zones={},locations={}}
                        byID[id]=e;plan.records[#plan.records+1]=e
                    end
                    e.interactions=e.interactions+1
                    e.firstSeen=math.min(e.firstSeen,t);e.lastSeen=math.max(e.lastSeen,t)
                    if zone then e.zones[zone]=true end
                    if zone and X and Y and type(mapID)=="number" and mapID>=1 and mapID<=2147483647 then
                        local map=e.locations[mapID]
                        if not map then map={name=zone,points={}};e.locations[mapID]=map end
                        local key=1+X*10001+Y
                        local p=map.points[key]
                        if not p then map.points[key]={x=X,y=Y,seenAt=t,approximate=true}
                        elseif t>p.seenAt then p.seenAt=t end
                    end
                end
            end
        end
    end
    for _,e in ipairs(plan.records) do
        e.completed=e.interactions
        plan.report.herbs=plan.report.herbs+1
        for _,map in pairs(e.locations) do
            plan.report.locations=plan.report.locations+1
            for _ in pairs(map.points) do plan.report.points=plan.report.points+1 end
        end
    end
    local journal=ns.CreateGatheringJournal(D.Snapshot(store))
    for _,e in ipairs(plan.records) do
        if journal.entries[e.id] then e.existing=true;plan.report.merged=plan.report.merged+1
        else plan.report.created=plan.report.created+1 end
    end
    return plan
end

-- Writes the plan. Any failure, or an entry the journal would drop on reload, restores the store.
function G.Apply(store,plan,now)
    local snap=D.Snapshot(store)
    local ok,err=pcall(function()
        local journal=ns.CreateGatheringJournal(store)
        if journal.readOnly then error(Tr("The Gatherer's Compendium is read-only; nothing was imported."),0) end
        for _,r in ipairs(plan.records) do
            local e=journal.entries[r.id]
            if not e then
                store.referenceSerial=(store.referenceSerial or 0)+1
                e={id=r.id,name=r.name,kind="herb",interactions=r.interactions,completed=r.completed,
                    firstSeen=r.firstSeen,lastSeen=r.lastSeen,zones={},locations={},note="",loot={},
                    reference="gathering:"..store.referenceOrigin..":"..store.referenceSerial}
                journal.entries[r.id]=e
            else
                if e.firstSeen==0 or r.firstSeen<e.firstSeen then e.firstSeen=r.firstSeen end
                e.lastSeen=math.max(e.lastSeen or 0,r.lastSeen)
            end
            for zone in pairs(r.zones) do e.zones[zone]=true end
            for mapID,map in pairs(r.locations) do
                local dest=e.locations[mapID]
                if not dest then dest={name=map.name,points={}};e.locations[mapID]=dest end
                for key,p in pairs(map.points) do
                    local q=dest.points[key]
                    if not q then dest.points[key]={x=p.x,y=p.y,seenAt=p.seenAt,approximate=true}
                    elseif p.seenAt>q.seenAt then q.seenAt=p.seenAt end
                end
                local n=0;for _ in pairs(dest.points) do n=n+1 end
                if n>MAX_POINTS then
                    if not (ns.CreatureLocations and ns.CreatureLocations.TrimPoints) then error(Tr("Too many locations to store; nothing was imported."),0) end
                    ns.CreatureLocations.TrimPoints(dest.points)
                end
            end
            local maps=0;for _ in pairs(e.locations) do maps=maps+1 end
            if maps>MAX_MAPS then error(Tr("Too many maps for one herb; nothing was imported."),0) end
        end
        if journal.Changed then journal:Changed() end
        local check=ns.CreateGatheringJournal(D.Snapshot(store))
        for _,r in ipairs(plan.records) do
            if not check.entries[r.id] then error(Tr("A herb record failed validation; nothing was imported."),0) end
        end
        D.Mark(store,SECTION,{at=now,created=plan.report.created,merged=plan.report.merged})
    end)
    if not ok then
        D.Restore(store,snap)
        return nil,tostring(err)
    end
    return true
end

-- Returns chat lines. confirm=false only plans.
function G.Run(confirm)
    local lines={}
    local function out(s) lines[#lines+1]=s end
    if ns.InitializationBlocked then out(Tr("Fieldbook is blocked; nothing was imported.")) return lines end
    local player=UnitName and UnitName("player")
    local src,err=D.Source(player)
    if not src then out(err) return lines end
    if type(ForeverFieldbookGatheringDB)~="table" then ForeverFieldbookGatheringDB={} end
    local personal=ForeverFieldbookGatheringDB
    local store=personal
    if ns.SelectSectionStorage then store=ns.SelectSectionStorage(SECTION,personal) or personal end
    local scope=D.ScopeName(store,personal)
    local done=D.Imported(store,SECTION)
    if done then
        out(string.format(Tr("The %s Gatherer's Compendium already received Forever Diary herbs on %s; nothing was imported again."),
            scope,date and date("%Y-%m-%d",done.at) or "?"))
        return lines
    end
    if type(store.schema)=="number" and store.schema>1 then
        out(Tr("The Gatherer's Compendium uses unsupported saved data; nothing was imported."))
        return lines
    end
    local plan=G.Plan(src,store)
    local r=plan.report
    out(string.format(Tr("Forever Diary herbs for %s into the %s Gatherer's Compendium: %d entries new, %d merged; %d locations, %d points. %d records skipped. %d fish records belong to the Angler's Almanac and are not imported."),
        player,scope,r.created,r.merged,r.locations,r.points,r.skipped,r.fish))
    if not confirm then
        out(Tr("Nothing has been written yet. Type /fieldbook diary confirm to import."))
        return lines
    end
    local ok,werr=G.Apply(store,plan,time and time() or 0)
    if not ok then
        out(string.format(Tr("Import stopped and every change was reverted: %s"),werr))
        return lines
    end
    out(string.format(Tr("Imported into the %s Gatherer's Compendium: %d entries new, %d merged. Type /reload to show them."),scope,r.created,r.merged))
    return lines
end
D.Register(G.Run)
