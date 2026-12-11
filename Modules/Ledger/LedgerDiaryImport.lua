local _,ns=...
local Tr=ns.Tr
local D=ns.DiaryImport

-- Traders from WoW Forever Diary (the traders table) into the Merchant's Ledger, through
-- the Ledger's own Manual and Annotate calls. Each trader becomes a recorded contact with
-- the merchant role and a sighting in the zone where the diary saw them. Diary trades
-- (gave/got counts) and the NPC identity are not imported. A contact with the same name
-- already in the Ledger is not duplicated.

local G={}
ns.LedgerDiaryImport=G
local SECTION="ledger"

local function stamp(v)
    if type(v)=="number" and v==math.floor(v) and v>=0 and v<=9999999999 then return v end
end

local function knownNames(journal)
    local names={}
    for _,e in pairs(journal.db.contacts or {}) do
        if type(e.name)=="string" then names[string.lower(e.name)]=true end
    end
    return names
end

-- Plan only: reads the diary and writes nothing.
function G.Plan(src,store)
    local plan={contacts={},report={contacts=0,duplicates=0,skipped=0}}
    local known=knownNames(ns.CreateLedgerJournal(D.Snapshot(store)))
    local traders=type(src.traders)=="table" and src.traders or {}
    local names={}
    for name in pairs(traders) do if type(name)=="string" then names[#names+1]=name end end
    table.sort(names)
    local seen={}
    for _,name in ipairs(names) do
        local t=traders[name]
        local clean=ns.Ledger.Name(name)
        local zone=type(t)=="table" and ns.Ledger.Name(t.zone)
        local at=type(t)=="table" and (stamp(t.first) or stamp(t.last))
        local key=clean and string.lower(clean)
        if not clean or not zone or not at then plan.report.skipped=plan.report.skipped+1
        elseif known[key] or seen[key] then plan.report.duplicates=plan.report.duplicates+1
        else
            seen[key]=true
            plan.contacts[#plan.contacts+1]={name=clean,zone=zone,at=at}
            plan.report.contacts=plan.report.contacts+1
        end
    end
    return plan
end

-- Writes the plan through the Ledger journal. Any refused contact restores the store.
function G.Apply(store,plan,now)
    local snap=D.Snapshot(store)
    local ok,err=D.Silently(function()
        local journal=ns.CreateLedgerJournal(store)
        if journal.readOnly then error(Tr("The Merchant's Ledger is read-only; nothing was imported."),0) end
        for _,c in ipairs(plan.contacts) do
            local e,serr=journal:Manual({name=c.name})
            if not e then error(serr or Tr("A contact could not be recorded; nothing was imported."),0) end
            local _,aerr=journal:Annotate(e.id,"",{merchant=true})
            if aerr then error(aerr,0) end
            journal:Sighting(e,{zone=c.zone,subzone="",precision="unknown"},c.at)
            journal:Changed(e.id)
        end
        D.Mark(store,SECTION,{at=now,contacts=#plan.contacts})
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
    if type(ForeverFieldbookLedgerDB)~="table" then ForeverFieldbookLedgerDB={} end
    local personal=ForeverFieldbookLedgerDB
    local store=personal
    if ns.SelectSectionStorage then store=ns.SelectSectionStorage(SECTION,personal) or personal end
    local scope=D.ScopeName(store,personal)
    local done=D.Imported(store,SECTION)
    if done then
        out(string.format(Tr("The %s Merchant's Ledger already received Forever Diary traders on %s; nothing was imported again."),
            scope,date and date("%Y-%m-%d",done.at) or "?"))
        return lines
    end
    if type(store.schema)=="number" and store.schema>1 then
        out(Tr("The Merchant's Ledger uses unsupported saved data; nothing was imported."))
        return lines
    end
    local plan=G.Plan(src,store)
    local r=plan.report
    out(string.format(Tr("Forever Diary traders for %s into the %s Merchant's Ledger: %d contacts, %d already known, %d records skipped without a usable name, zone or time."),
        player,scope,r.contacts,r.duplicates,r.skipped))
    if not confirm then
        out(Tr("Nothing has been written yet. Type /fieldbook diary confirm to import."))
        return lines
    end
    local ok,werr=G.Apply(store,plan,time and time() or 0)
    if not ok then
        out(string.format(Tr("Import stopped and every change was reverted: %s"),werr))
        return lines
    end
    out(string.format(Tr("Imported into the %s Merchant's Ledger: %d contacts. Type /reload to show them."),scope,r.contacts))
    return lines
end
D.Register(G.Run)
