local _,ns=...
local Tr=ns.Tr
local D=ns.DiaryImport

-- Fish from WoW Forever Diary (gather records with k = "fish") into the Angler's
-- Almanac, one observation per record, through the journal's own catch API so its
-- waters, items, aggregates and sessions stay consistent. Each observation gets the
-- token "wfdiary:<map>:<index>", so a repeated import cannot count it twice. Items are
-- matched by the diary's item table (item ID and name). Records without an item name
-- are skipped.

local G={}
ns.AnglingDiaryImport=G
local SECTION="angling"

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

-- Plan only: reads the diary and writes nothing.
function G.Plan(src)
    local plan={events={},report={events=0,skipped=0,waters=0,species=0}}
    local zoneNames=D.ZoneNames(src)
    local byName={}
    for itemID,c in pairs(type(src.catch)=="table" and src.catch or {}) do
        if type(c)=="table" and type(c.name)=="string" and type(itemID)=="number" and itemID>0 and itemID<=2147483647 then
            byName[c.name]=itemID
        end
    end
    local locale=type(src.nameLang)=="string" and src.nameLang or nil
    local waters,species={},{}
    local gather=type(src.gather)=="table" and src.gather or {}
    for _,mapID in ipairs(ordered(gather)) do
        local list=gather[mapID]
        local zone=ns.Angling and ns.Angling.Name and ns.Angling.Name(zoneNames[mapID])
        for _,i in ipairs(ordered(type(list)=="table" and list or {})) do
            local r=list[i]
            if type(r)=="table" and r.k=="fish" then
                local name=type(r.item)=="string" and r.item or nil
                local t=stamp(r.t)
                local X,Y=scaled(r.x),scaled(r.y)
                if not name or not t or not X or not Y or not zone or type(mapID)~="number" then
                    plan.report.skipped=plan.report.skipped+1
                else
                    local itemID=byName[name]
                    plan.events[#plan.events+1]={token="wfdiary:"..mapID..":"..tostring(i),mapID=mapID,zone=zone,
                        x=X,y=Y,at=t,itemID=itemID,name=name,locale=locale}
                    waters[mapID]=true;species[name]=true
                    plan.report.events=plan.report.events+1
                end
            end
        end
    end
    for _ in pairs(waters) do plan.report.waters=plan.report.waters+1 end
    for _ in pairs(species) do plan.report.species=plan.report.species+1 end
    return plan
end

-- Writes the plan through the journal. Any refused observation restores the store.
function G.Apply(store,plan,now)
    local snap=D.Snapshot(store)
    local ok,err=D.Silently(function()
        local journal=ns.CreateAnglingJournal(store)
        if journal.readOnly then error(Tr("The Angler's Almanac is read-only; nothing was imported."),0) end
        for _,ev in ipairs(plan.events) do
            local location={zone=ev.zone,subzone="",mapID=ev.mapID,x=ev.x,y=ev.y}
            local water=journal:Ensure("water",ns.Angling.Location(location),"observed",ev.at)
            if not water then error(Tr("A fishing water could not be recorded; nothing was imported."),0) end
            local context=journal:Context(location,nil,"observed",nil)
            if not context then error(Tr("A fishing observation could not be recorded; nothing was imported."),0) end
            context.at=ev.at
            local item={name=ev.name,quantity=1,locale=ev.locale}
            if ev.itemID then item.itemID=ev.itemID end
            local aggregate,detail=journal:RecordCatch(ev.token,context,{item})
            if not aggregate then error(detail or Tr("A fishing observation was refused; nothing was imported."),0) end
        end
        D.Mark(store,SECTION,{at=now,events=#plan.events})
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
    if type(ForeverFieldbookAnglingDB)~="table" then ForeverFieldbookAnglingDB={} end
    local personal=ForeverFieldbookAnglingDB
    local store=personal
    if ns.SelectSectionStorage then store=ns.SelectSectionStorage(SECTION,personal) or personal end
    local scope=D.ScopeName(store,personal)
    local done=D.Imported(store,SECTION)
    if done then
        out(string.format(Tr("The %s Angler's Almanac already received Forever Diary catches on %s; nothing was imported again."),
            scope,date and date("%Y-%m-%d",done.at) or "?"))
        return lines
    end
    if type(store.schema)=="number" and store.schema>1 then
        out(Tr("The Angler's Almanac uses unsupported saved data; nothing was imported."))
        return lines
    end
    local plan=G.Plan(src)
    local r=plan.report
    out(string.format(Tr("Forever Diary catches for %s into the %s Angler's Almanac: %d observations, %d species, %d waters. %d records skipped without a usable name, time, zone or position."),
        player,scope,r.events,r.species,r.waters,r.skipped))
    if not confirm then
        out(Tr("Nothing has been written yet. Type /fieldbook diary confirm to import."))
        return lines
    end
    local ok,werr=G.Apply(store,plan,time and time() or 0)
    if not ok then
        out(string.format(Tr("Import stopped and every change was reverted: %s"),werr))
        return lines
    end
    out(string.format(Tr("Imported into the %s Angler's Almanac: %d observations. Type /reload to show them."),scope,r.events))
    return lines
end
D.Register(G.Run)
