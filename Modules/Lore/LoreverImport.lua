local _,ns=...
local Tr=ns.Tr
local L=ns.Lore

-- One-time import of Lorever's own archive (LoreverDB) into this character's
-- Lorekeeper's Chronicle. Lorever is read, never written. Only discoveries of
-- characters whose name matches the importing character are used. Texts and
-- found places are account-level in Lorever; they go to the importing character.
-- Topics are skipped. A dry run plans everything on a copy of the store first.

local I={}
ns.LoreverImport=I

local KIND={figure="person",region="landmark",book="writing"}
local CATEGORY={book="Book",legend="Legend",journal="Journal",letter="Letter",inscription="Inscription"}
local MAX_PAGE=L.MAX_PAGES

local function trim(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end
local function key(s) if type(s)=="string" then return trim(s):lower() end end
local function number(v) return type(v)=="number" and v==v end
local function baseOf(part) return part:match("^[^#@]+") end
local function ownedBy(charKey,player)
    return type(charKey)=="string" and charKey:sub(1,#player+1)==player.."-"
end

-- Exact deep copy without the size limits of L.Copy: a rollback copy must never be partial.
local function snapshot(v,seen)
    if type(v)~="table" then return v end
    seen=seen or {}
    if seen[v] then return seen[v] end
    local out={};seen[v]=out
    for k,x in pairs(v) do out[snapshot(k,seen)]=snapshot(x,seen) end
    return out
end
local function restore(store,snap)
    for k in pairs(store) do store[k]=nil end
    for k,v in pairs(snap) do store[k]=v end
end

-- Title aliases: the English catalogue title and every localized name Lorever kept.
local function buildIndex(catalogue,localNames)
    local index={}
    local function add(name,id)
        local k=key(name);if not k or k=="" then return end
        index[k]=index[k] or {};index[k][id]=true
    end
    for id,e in pairs(catalogue) do
        if e[1]~="topic" then
            add(e[2],id)
            for _,names in pairs(type(localNames)=="table" and localNames or {}) do
                if type(names)=="table" and type(names[id])=="string" then add(names[id],id) end
            end
        end
    end
    return index
end

-- A title resolves only when exactly one allowed catalogue entry carries it.
local function resolve(index,catalogue,title,allowed)
    local set=index[key(title) or ""]
    if not set then return nil,false end
    local found,count=nil,0
    for id in pairs(set) do if allowed(catalogue[id][1]) then found=id;count=count+1 end end
    if count==1 then return found,false end
    return nil,count>1
end

local function locationValue(place)
    local v={meaning="found-here",origin="imported",method="observed",
        zone=type(place.zone)=="string" and place.zone or "",
        subzone=type(place.subzone)=="string" and place.subzone or "",
        floor="",instance="",source="",note="",
        at=number(place.at) and place.at or 0}
    if number(place.map) and place.map>=1 and place.map<=2147483647 and number(place.x) and number(place.y)
        and place.x>=0 and place.x<=100 and place.y>=0 and place.y<=100 and not (place.x==0 and place.y==0) then
        v.mapID=place.map;v.x=math.floor(place.x*100+0.5);v.y=math.floor(place.y*100+0.5);v.precision="player"
    end
    return v
end

local function findExisting(journal,r)
    for _,e in pairs(journal.entries) do if e.importedFrom==r.ref then return e end end
    local found,count=nil,0
    for _,e in pairs(journal.entries) do
        if e.kind==r.kind and key(e.title)==key(r.title) then found=e;count=count+1 end
    end
    if count==1 then return found end
end

-- Plan only: reads Lorever and the journal, writes nothing.
function I.Plan(source,player,journal,catalogue)
    local lang=type(source.settings)=="table" and source.settings.language or nil
    local localNames=type(source.localNames)=="table" and source.localNames or {}
    local function display(id)
        local names=localNames[lang]
        if type(names)=="table" and type(names[id])=="string" and names[id]~="" then return names[id] end
        return catalogue[id][2]
    end
    local index=buildIndex(catalogue,localNames)
    local plan={records={},report={parts=0,bases=0,topics=0,unknown=0,texts=0,pages=0,mail=0,locations=0,ambiguous=0,conflicts=0,duplicates=0,emptyWritings=0,created=0,merged=0,newPages=0,newParts=0}}
    local byRef={}
    local function record(ref,kind,title,catalogueID)
        local r=byRef[ref]
        if r then return r end
        r={ref=ref,kind=kind,title=title,catalogueID=catalogueID,parts={},pages={},locations={}}
        byRef[ref]=r;plan.records[#plan.records+1]=r
        return r
    end

    local parts={}
    for charKey,c in pairs(source.chars or {}) do
        if ownedBy(charKey,player) and type(c)=="table" and type(c.unlocked)=="table" then
            for part,at in pairs(c.unlocked) do
                if type(part)=="string" and number(at) and (not parts[part] or at<parts[part]) then parts[part]=at end
            end
        end
    end
    local bases,unknown,topics={}, {}, {}
    for part,at in pairs(parts) do
        local id=baseOf(part)
        local e=id and catalogue[id]
        if not e then unknown[id or part]=true
        elseif e[1]=="topic" then topics[id]=true
        else
            bases[id]=bases[id] or {}
            bases[id][part]=at;plan.report.parts=plan.report.parts+1
        end
    end
    local sorted={}
    for id in pairs(bases) do sorted[#sorted+1]=id end
    table.sort(sorted)
    for _,id in ipairs(sorted) do
        local e=catalogue[id]
        local r=record("lorever:"..id,KIND[e[1]],display(id),id)
        if e[1]=="book" then
            r.subtype=CATEGORY[e[3]] or "Book";r.sourceKind=e[3]~="" and e[3] or "book"
        end
        for part,at in pairs(bases[id]) do r.parts[part]=at end
    end

    local titles={}
    for title in pairs(type(source.texts)=="table" and source.texts or {}) do titles[#titles+1]=title end
    table.sort(titles,function(a,b) return tostring(a)<tostring(b) end)
    for _,title in ipairs(titles) do
        local text=source.texts[title]
        if key(title) and type(text)=="table" and type(text.pages)=="table" then
            local id,ambiguous=resolve(index,catalogue,title,function(k) return k=="book" end)
            if ambiguous then plan.report.ambiguous=plan.report.ambiguous+1 end
            local r
            if id then r=record("lorever:"..id,"writing",trim(title),id)
            else r=record("lorever:text:"..key(title),"writing",trim(title)) end
            r.title=trim(title)
            if text.mail==true then
                r.sourceKind="mail";r.subtype="Mail";r.sourceName=type(text.from)=="string" and text.from or ""
                plan.report.mail=plan.report.mail+1
            end
            local pageNumbers={}
            for n in pairs(text.pages) do if number(n) then pageNumbers[#pageNumbers+1]=n end end
            table.sort(pageNumbers)
            for _,n in ipairs(pageNumbers) do
                local raw=text.pages[n]
                if n>=1 and n<=MAX_PAGE and n==math.floor(n) and type(raw)=="string" and raw:find("%S") then
                    if r.pages[n] then
                        -- Two Lorever titles resolve to one writing; the first page kept wins, a difference is counted.
                        if r.pages[n].raw~=raw then plan.report.conflicts=plan.report.conflicts+1
                        else plan.report.duplicates=plan.report.duplicates+1 end
                    else
                        r.pages[n]={raw=raw,at=number(text.at) and text.at or nil}
                        plan.report.pages=plan.report.pages+1
                    end
                end
            end
            plan.report.texts=plan.report.texts+1
        end
    end

    for title,place in pairs(type(source.foundAt)=="table" and source.foundAt or {}) do
        if key(title) and type(place)=="table" then
            local id,ambiguous=resolve(index,catalogue,title,function() return true end)
            if ambiguous then plan.report.ambiguous=plan.report.ambiguous+1 end
            local r
            if id then r=record("lorever:"..id,KIND[catalogue[id][1]] or "writing",display(id),id)
            else r=record("lorever:text:"..key(title),"writing",trim(title)) end
            r.locations[#r.locations+1]=locationValue(place)
        end
    end

    -- A writing without any saved text is not imported, whether it was discovered or only seen.
    local withText={}
    for _,r in ipairs(plan.records) do
        local hasText=next(r.pages)~=nil
        if r.kind=="writing" and not hasText then
            plan.report.emptyWritings=plan.report.emptyWritings+1
        else
            withText[#withText+1]=r
            plan.report.locations=plan.report.locations+#r.locations
        end
    end
    plan.records=withText
    for _,r in ipairs(plan.records) do
        local e=findExisting(journal,r)
        r.existing=e and e.id or nil
        if e then
            plan.report.merged=plan.report.merged+1
            for n in pairs(r.pages) do if e.pages[n]==nil then plan.report.newPages=plan.report.newPages+1 end end
            for part in pairs(r.parts) do if e.parts==nil or e.parts[part]==nil then plan.report.newParts=plan.report.newParts+1 end end
        else
            plan.report.created=plan.report.created+1
            plan.report.newPages=plan.report.newPages+(function() local c=0 for _ in pairs(r.pages) do c=c+1 end return c end)()
            plan.report.newParts=plan.report.newParts+(function() local c=0 for _ in pairs(r.parts) do c=c+1 end return c end)()
        end
    end
    for _ in pairs(bases) do plan.report.bases=plan.report.bases+1 end
    for _ in pairs(topics) do plan.report.topics=plan.report.topics+1 end
    for _ in pairs(unknown) do plan.report.unknown=plan.report.unknown+1 end
    return plan
end

-- Writes the plan into the journal's store. Any failure restores the snapshot.
function I.Apply(journal,plan,store,snap,now)
    local touched={}
    local ok,err=pcall(function()
        for _,r in ipairs(plan.records) do
            local e=r.existing and journal.entries[r.existing] or findExisting(journal,r)
            if not e then
                local firstPage,lastPage
                for n in pairs(r.pages) do
                    if not firstPage or n<firstPage then firstPage=n end
                    if not lastPage or n>lastPage then lastPage=n end
                end
                local created,cerr=journal:Create(r.kind,{title=r.title,subtype=r.subtype or "",sourceKind=r.sourceKind or "",
                    sourceName=r.sourceName or "",sourceTitle=r.kind=="writing" and r.title or "",origin="imported",
                    importedFrom=r.ref,firstPage=firstPage,lastPage=lastPage},true)
                if not created then error(cerr,0) end
                e=created
            end
            e.parts=e.parts or {}
            for part,at in pairs(r.parts) do
                if e.parts[part]==nil or at<e.parts[part] then e.parts[part]=at end
            end
            for n,p in pairs(r.pages) do
                if e.pages[n]==nil then
                    local page,perr=L.Page({raw=p.raw,number=n,origin="imported",method="reported",at=p.at})
                    if not page then error(perr,0) end
                    e.pages[n]=page
                end
            end
            journal:Changed(e)
            for _,value in ipairs(r.locations) do
                local _,lerr=journal:AddLocation(e.id,value)
                if lerr then error(lerr,0) end
            end
            touched[e.id]=true
        end
        for id in pairs(touched) do
            local valid,verr=L.ValidateEntry(journal.entries[id],id)
            if not valid then error(verr,0) end
        end
        store.loreverImport={at=now,created=plan.report.created,merged=plan.report.merged}
    end)
    if not ok then
        restore(store,snap)
        return nil,tostring(err)
    end
    return true
end

-- Returns chat lines. confirm=false only plans.
function I.Run(confirm)
    local lines={}
    local function out(s) lines[#lines+1]=s end
    if ns.InitializationBlocked then out(Tr("Fieldbook is blocked; nothing was imported.")) return lines end
    local source=_G.LoreverDB
    if type(source)~="table" then out(Tr("Lorever data is not loaded. Enable Lorever once, log in, then /reload.")) return lines end
    local player=UnitName and UnitName("player")
    if type(player)~="string" or player=="" then out(Tr("The character name is unavailable; nothing was imported.")) return lines end
    if type(_G.ForeverFieldbookLoreDB)~="table" then _G.ForeverFieldbookLoreDB={} end
    -- The import follows the storage the Chronicle uses: account-wide or this character's.
    local personal=_G.ForeverFieldbookLoreDB
    local store=personal
    if ns.SelectSectionStorage then store=ns.SelectSectionStorage("lore",personal) or personal end
    local scope=store==personal and Tr("Character-specific") or Tr("Account-wide")
    if not L.SupportsStore(store) then out(Tr("The Chronicle uses unsupported saved data; nothing was imported.")) return lines end

    local planJournal=ns.CreateLoreJournal(snapshot(store))
    if planJournal.readOnly then out(Tr("The Chronicle is read-only; nothing was imported.")) return lines end
    local plan=I.Plan(source,player,planJournal,ns.LoreverCatalogue or {})
    local r=plan.report

    out(string.format(Tr("Lorever import for %s into the %s Chronicle: %d entries new, %d merged; %d pages, %d discoveries and %d locations to check."),
        player,scope,r.created,r.merged,r.newPages,r.newParts,r.locations))
    out(string.format(Tr("Skipped: %d topics, %d unknown Lorever IDs, %d ambiguous titles, %d writings without text. Identical copies of one page under two titles: %d. Different texts for one page (the first kept): %d. Lorever data is not changed."),
        r.topics,r.unknown,r.ambiguous,r.emptyWritings,r.duplicates,r.conflicts))
    if not confirm then
        out(Tr("Nothing has been written yet. Type /fieldbook lorever confirm to import."))
        return lines
    end

    local snap=snapshot(store)
    local journal=ns.CreateLoreJournal(store)
    local ok,err=I.Apply(journal,plan,store,snap,L.Now())
    if not ok then
        out(string.format(Tr("Import stopped and every change was reverted: %s"),err))
        return lines
    end
    out(string.format(Tr("Imported into the %s Chronicle: %d entries new, %d merged. Type /reload to show them."),scope,r.created,r.merged))
    return lines
end
