local _,ns=...
local Tr=ns.Tr
local D=ns.DiaryImport

-- Creatures from WoW Forever Diary into the Bestiary: a name (from the diary's sighting
-- record), the level, zone, family (as category), rank and the kill count. Imported kills
-- count in the totals but earn no points: the credit records how many kills were imported,
-- and the point rule counts only kills recorded afterwards. Abilities, behaviour, loot and
-- damage are not in the diary and are not imported. Existing and deleted creatures are
-- left alone. The Bestiary's point ledger must already exist, so that a later load never
-- derives points for the imported records.

local G={}
ns.BestiaryDiaryImport=G
local SECTION="bestiary"
local RANKS={elite="Elite",rare="Rare",rareelite="Rare Elite",worldboss="World Boss"}

local function ordered(t)
    local keys={}
    for k in pairs(t) do if type(k)=="number" then keys[#keys+1]=k end end
    table.sort(keys)
    return keys
end
local function whole(v,lo,hi) return type(v)=="number" and v==math.floor(v) and v>=lo and v<=hi end
local function text(v,max)
    if type(v)=="string" and v~="" and #v<=max and not v:find("[%c|]") then return v:match("^%s*(.-)%s*$") end
end

-- The Bestiary root that is active: account-wide when the Bestiary's account tracking is on.
local function activeRoot()
    local character=ForeverFieldbookDB
    if ns.GetSectionAccountTracking and ns.GetSectionAccountTracking(character,SECTION) and type(ForeverFieldbookAccountDB)=="table" then
        return ForeverFieldbookAccountDB,ForeverFieldbookAccountDB,character
    end
    return character,ForeverFieldbookAccountDB,character
end

-- Plan only: reads the diary and the store, writes nothing. Names come from the sighting
-- record, or from the account-wide creature list (the diary's name for the same ID).
function G.Plan(src,store,accountCreatures)
    local plan={records={},report={creatures=0,duplicates=0,deleted=0,skipped=0,kills=0,zones=0,nameKeyed=0,nameKeyedKills=0}}
    -- The diary keys some kills by creature name, not ID; the Bestiary needs the ID, so these stay out.
    for key,m in pairs(type(src.mobs)=="table" and src.mobs or {}) do
        if type(key)~="number" and type(m)=="table" then
            plan.report.nameKeyed=plan.report.nameKeyed+1
            plan.report.nameKeyedKills=plan.report.nameKeyedKills+(whole(m.kills,0,1000000) and m.kills or 0)
        end
    end
    local mobs=type(src.mobs)=="table" and src.mobs or {}
    local sighted=type(src.sighted)=="table" and src.sighted or {}
    local ids,seen={},{}
    for _,id in ipairs(ordered(mobs)) do if not seen[id] then seen[id]=true;ids[#ids+1]=id end end
    for _,id in ipairs(ordered(sighted)) do if not seen[id] then seen[id]=true;ids[#ids+1]=id end end
    table.sort(ids)
    local entries=type(store.entries)=="table" and store.entries or {}
    local deleted=type(store.deletedEntries)=="table" and store.deletedEntries or {}
    for _,id in ipairs(ids) do
        local m=mobs[id];local s=sighted[id]
        if not whole(id,1,2147483647) then plan.report.skipped=plan.report.skipped+1
        elseif entries[id] then plan.report.duplicates=plan.report.duplicates+1
        elseif deleted[id] then plan.report.deleted=plan.report.deleted+1
        else
            local account=type(accountCreatures)=="table" and accountCreatures[id] or nil
            local name=text(s and s.n,256) or text(type(account)=="table" and account.n or nil,256)
            local level=m and m.level or s and s.lv or type(account)=="table" and account.lv
            local zone=text((m and m.zone) or (s and s.z) or (type(account)=="table" and account.z) or nil,160)
            local kills=m and m.kills or 0
            local first
            for _,v in ipairs({m and m.first,s and s.t}) do
                if whole(v,0,9999999999) and (not first or v<first) then first=v end
            end
            if not name or not whole(level,1,255) or not whole(kills,0,1000000) then plan.report.skipped=plan.report.skipped+1
            else
                local rank=RANKS[m and m.cls] or nil
                local category=text(m and m.fam,80) or "Unclassified"
                plan.records[#plan.records+1]={id=id,name=name,level=level,zone=zone,kills=kills,first=first,rank=rank,category=category}
                plan.report.creatures=plan.report.creatures+1
                plan.report.kills=plan.report.kills+kills
                if zone then plan.report.zones=plan.report.zones+1 end
            end
        end
    end
    return plan
end

-- Builds the entry and its credit exactly as the Bestiary would store a known creature.
local function build(r)
    local levels,zones={[r.level]=true},{}
    if r.zone then zones[r.zone]=true end
    local function copy(t) local out={};for k,v in pairs(t) do out[k]=v end return out end
    local lc,zc=0,0
    for _ in pairs(levels) do lc=lc+1 end
    for _ in pairs(zones) do zc=zc+1 end
    local points=math.max(0,lc-1)+math.max(0,zc-1)
    local entry={id=r.id,name=r.name,category=r.category,rank=r.rank,levelMin=r.level,levelMax=r.level,
        locations=copy(zones),kills=r.kills,confirmed=false,abilities={},damage={},offenses={},resistances={},
        immunities={},behaviours={},personalEncountered=true,firstEncounteredAt=r.first,
        discoveryProgress={levels=copy(levels),zones=copy(zones),initial=true,discovered=true,points=points,killPoints=0,killGUIDs={}}}
    local credit={discovered=true,levels=copy(levels),zones=copy(zones),points=points,initial=true,killPoints=0,killGUIDs={},
        firstEncounteredAt=r.first,importedKills=r.kills}
    return entry,credit
end

-- Writes the plan. Any failure restores the Bestiary store exactly.
function G.Apply(store,plan,now)
    local snap=D.Snapshot(store)
    local ok,err=pcall(function()
        if type(store.points)~="table" or type(store.points.credits)~="table" then
            error(Tr("Open the Bestiary once and /reload before importing; nothing was imported."),0)
        end
        for _,r in ipairs(plan.records) do
            if store.entries[r.id] then error(Tr("A creature appeared during the import; nothing was imported."),0) end
            local entry,credit=build(r)
            store.entries[r.id]=entry
            store.points.credits[r.id]=credit
        end
        D.Mark(store,SECTION,{at=now,creatures=#plan.records})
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
    if type(ForeverFieldbookDB)~="table" then out(Tr("Open the Bestiary once and /reload before importing; nothing was imported.")) return lines end
    local root,accountRoot,personalRoot=activeRoot()
    local store=type(root.bestiary)=="table" and root.bestiary or {}
    local scope=D.ScopeName(root,personalRoot)
    local done=D.Imported(store,SECTION)
    if done then
        out(string.format(Tr("The %s Bestiary already received Forever Diary creatures on %s; nothing was imported again."),
            scope,date and date("%Y-%m-%d",done.at) or "?"))
        return lines
    end
    local plan=G.Plan(src,store,type(WFDiaryDB)=="table" and WFDiaryDB.creatures or nil)
    local r=plan.report
    out(string.format(Tr("Forever Diary creatures for %s into the %s Bestiary: %d creatures, %d kills (not scored), %d already known, %d deleted, %d records skipped without a usable name or level."),
        player,scope,r.creatures,r.kills,r.duplicates,r.deleted,r.skipped))
    if r.nameKeyed>0 then
        out(string.format(Tr("%d creatures with %d kills are recorded only by name in the diary and are not imported: the Bestiary needs the creature ID."),r.nameKeyed,r.nameKeyedKills))
    end
    if not confirm then
        out(Tr("Nothing has been written yet. Type /fieldbook diary confirm to import."))
        return lines
    end
    root.bestiary=type(root.bestiary)=="table" and root.bestiary or {}
    store=root.bestiary
    store.entries=type(store.entries)=="table" and store.entries or {}
    store.deletedEntries=type(store.deletedEntries)=="table" and store.deletedEntries or {}
    local ok,werr=G.Apply(store,plan,time and time() or 0)
    if not ok then
        out(string.format(Tr("Import stopped and every change was reverted: %s"),werr))
        return lines
    end
    out(string.format(Tr("Imported into the %s Bestiary: %d creatures. Type /reload to show them."),scope,r.creatures))
    return lines
end
D.Register(G.Run)
