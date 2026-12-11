local _,ns=...
local Tr=ns.Tr

-- Shared rules for importing WoW Forever Diary (WFDiaryChar) into Fieldbook journals.
-- The per-character diary file is loaded only for the character that is logged in,
-- so its data always belongs to the importing character. Each section imports once
-- per storage; the marker is kept in that storage. Diary data is never written.

local D={}
ns.DiaryImport=D

-- The diary's per-character save, or the reason it cannot be used.
function D.Source(player)
    local src=_G.WFDiaryChar
    if type(src)~="table" then return nil,Tr("Forever Diary data is not loaded. Enable WoW Forever Diary once, log in, then /reload.") end
    if type(player)~="string" or src.name~=player then return nil,Tr("The loaded Forever Diary data belongs to another character; nothing was imported.") end
    return src
end

-- Map IDs to zone names, from the diary's own zone table. Ties resolve by sorted name.
function D.ZoneNames(src)
    local names,zones={},{}
    for zone in pairs(type(src.zoneMaps)=="table" and src.zoneMaps or {}) do
        if type(zone)=="string" then zones[#zones+1]=zone end
    end
    table.sort(zones)
    for _,zone in ipairs(zones) do
        local id=src.zoneMaps[zone]
        if type(id)=="number" and id==math.floor(id) and id>0 and not names[id] then names[id]=zone end
    end
    return names
end

-- Runs fn without Annals discovery notices: an import restores history, it does not
-- add new Annals events. The hook is restored even when fn fails.
function D.Silently(fn)
    local record=ns.RecordFieldbookDiscovery
    ns.RecordFieldbookDiscovery=nil
    local ok,err=pcall(fn)
    ns.RecordFieldbookDiscovery=record
    return ok,err
end

function D.Snapshot(v,seen)
    if type(v)~="table" then return v end
    seen=seen or {}
    if seen[v] then return seen[v] end
    local out={};seen[v]=out
    for k,x in pairs(v) do out[D.Snapshot(k,seen)]=D.Snapshot(x,seen) end
    return out
end

function D.Restore(store,snap)
    for k in pairs(store) do store[k]=nil end
    for k,v in pairs(snap) do store[k]=v end
end

function D.Imported(store,section)
    return type(store.diaryImport)=="table" and type(store.diaryImport[section])=="table" and store.diaryImport[section] or nil
end

function D.Mark(store,section,info)
    store.diaryImport=type(store.diaryImport)=="table" and store.diaryImport or {}
    store.diaryImport[section]=info
end

-- Section importers register their Run(confirm) functions; one command runs them all.
D.importers={}
function D.Register(run) D.importers[#D.importers+1]=run end
function D.RunAll(confirm)
    local lines={}
    for _,run in ipairs(D.importers) do
        for _,line in ipairs(run(confirm)) do lines[#lines+1]=line end
    end
    return lines
end

function D.ScopeName(store,personal)
    return store==personal and Tr("Character-specific") or Tr("Account-wide")
end
