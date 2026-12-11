local _,ns=...
local Tr=ns.Tr
local D=ns.DiaryImport

-- Landmarks from WoW Forever Diary (events with k = "landmark") into the Traveller's
-- Atlas as landmark places, through the Atlas's own Save. The diary names a landmark in
-- its event text ("<localized prefix>: <name>"); the name is the text after the last
-- ": ". A landmark is skipped when the Atlas already has a place with the same name on
-- that map. Zone visits and flight points are not imported.

local G={}
ns.AtlasDiaryImport=G
local SECTION="atlas"

local function ordered(list)
    local keys={}
    for i in pairs(list) do keys[#keys+1]=i end
    table.sort(keys,function(a,b) return a<b end)
    return keys
end
local function scaled(v)
    if type(v)~="number" or v~=v or v<0 or v>1 then return nil end
    return math.floor(v*10000+0.5)
end
local function stamp(v)
    if type(v)=="number" and v==math.floor(v) and v>=0 and v<=9999999999 then return v end
end
local function landmarkName(text)
    if type(text)~="string" then return nil end
    local name=text:match(":%s*([^:]+)$")
    if not name then return nil end
    name=name:match("^%s*(.-)%s*$")
    if name=="" or #name>160 or name:find("[%c|]") then return nil end
    return name
end

-- Plan only: reads the diary and writes nothing.
function G.Plan(src)
    local plan={events={},report={landmarks=0,skipped=0,duplicates=0}}
    local zoneNames=D.ZoneNames(src)
    local seen={}
    local events=type(src.events)=="table" and src.events or {}
    for _,i in ipairs(ordered(events)) do
        local e=events[i]
        if type(e)=="table" and e.k=="landmark" then
            local name=landmarkName(e.s)
            local t=stamp(e.t)
            local X,Y=scaled(e.x),scaled(e.y)
            local zone=zoneNames[e.map]
            if not name or not t or not X or not Y or not zone or type(e.map)~="number" then
                plan.report.skipped=plan.report.skipped+1
            elseif seen[e.map..":"..name] then
                plan.report.duplicates=plan.report.duplicates+1
            else
                seen[e.map..":"..name]=true
                plan.events[#plan.events+1]={name=name,mapID=e.map,zone=zone,x=X,y=Y,at=t}
                plan.report.landmarks=plan.report.landmarks+1
            end
        end
    end
    return plan
end

-- Writes the plan through the Atlas journal. Any refused place restores the store.
function G.Apply(store,plan,now)
    local snap=D.Snapshot(store)
    local ok,err=D.Silently(function()
        local journal=ns.CreateAtlasJournal(store)
        if journal.readOnly then error(Tr("The Traveller's Atlas is read-only; nothing was imported."),0) end
        local created=0
        for _,p in ipairs(plan.events) do
            local known=false
            for _,r in pairs(journal.records) do
                if r.name==p.name and r.mapID==p.mapID then known=true;break end
            end
            if not known then
                local id,serr=journal:Save({name=p.name,category="landmark",mapID=p.mapID,x=p.x,y=p.y,
                    zone=p.zone,subzone="",explored=true,provenance={kind="recorded",source="WoW Forever Diary"}})
                if not id then error(serr or Tr("A landmark could not be recorded; nothing was imported."),0) end
                journal.records[id].created=p.at
                created=created+1
            end
        end
        D.Mark(store,SECTION,{at=now,created=created})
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
    if type(ForeverFieldbookAtlasDB)~="table" then ForeverFieldbookAtlasDB={} end
    local personal=ForeverFieldbookAtlasDB
    local store=personal
    if ns.SelectSectionStorage then store=ns.SelectSectionStorage(SECTION,personal) or personal end
    local scope=D.ScopeName(store,personal)
    local done=D.Imported(store,SECTION)
    if done then
        out(string.format(Tr("The %s Traveller's Atlas already received Forever Diary landmarks on %s; nothing was imported again."),
            scope,date and date("%Y-%m-%d",done.at) or "?"))
        return lines
    end
    if type(store.schema)=="number" and store.schema>1 then
        out(Tr("The Traveller's Atlas uses unsupported saved data; nothing was imported."))
        return lines
    end
    local plan=G.Plan(src)
    local r=plan.report
    out(string.format(Tr("Forever Diary landmarks for %s into the %s Traveller's Atlas: %d landmarks, %d duplicates, %d records skipped without a usable name, time, zone or position."),
        player,scope,r.landmarks,r.duplicates,r.skipped))
    if not confirm then
        out(Tr("Nothing has been written yet. Type /fieldbook diary confirm to import."))
        return lines
    end
    local ok,werr=G.Apply(store,plan,time and time() or 0)
    if not ok then
        out(string.format(Tr("Import stopped and every change was reverted: %s"),werr))
        return lines
    end
    out(string.format(Tr("Imported into the %s Traveller's Atlas: %d landmarks. Type /reload to show them."),scope,r.landmarks))
    return lines
end
D.Register(G.Run)
