local _,ns=...
local Tr=ns.Tr
-- Lore owns the selected archive. These utilities never select an account store.
local L={SCHEMA=1,MAX_PARTS=2000,MAX_ENTRIES=2000,MAX_PAGES=256,MAX_PAGE_BYTES=131072,MAX_WORK_BYTES=4194304,
    MAX_ARCHIVE_BYTES=33554432,MAX_PASSAGES=256,MAX_LOCATIONS=100,MAX_LINKS=100,MAX_TAGS=32,MAX_REPORTS=32}
ns.Lore=L
L.MAIL_ICON='Interface\\Icons\\INV_Letter_15'
L.MAIL_DUPLICATE=Tr("This mail text is already in Lorekeeper's Chronicle.")
function L.IsMail(source)
    -- Received reports carry the subtype. Local captures also keep the original source kind.
    if not source or source.kind~='writing' then return false end
    if source.sourceKind and source.sourceKind~='' then return source.sourceKind=='mail' end
    return source.subtype=='Mail'
end
for _,key in ipairs({'Public','Read','Text','Safe','AutomaticLabel','Number','Integer','Array','Count','Now','Position'}) do L[key]=ns.Atlas[key] end
function L.IsAutomatic(entry)
    return type(entry)=='table' and entry.origin=='captured'
end
L.kinds={writing=Tr('Writings'),landmark=Tr('Landmarks'),person=Tr('People'),mystery=Tr('Mysteries')}
local aliases={writings='writing',landmarks='landmark',people='person',mysteries='mystery'}
local origins={captured=true,manual=true,reported=true,imported=true}
local natures={source=true,translation=true,observation=true,account=true,interpretation=true,annotation=true,paraphrase=true,rumour=true,theory=true}
local methods={displayed=true,automatic=true,manual=true,reported=true,observed=true,transcribed=true,gossip=true,quest=true,dialogue=true}
local meanings={['read-here']=true,['found-here']=true,landmark=true,observation=true,encounter=true,reported=true,mentioned=true}
local statuses={open=true,investigating=true,resolved=true}
local captureStatuses={partial=true,complete=true,failed=true,interrupted=true,unsupported=true}
local function plainTable(v) return L.Public(v) and type(v)=='table' and not getmetatable(v) end
local function rawText(v,max,empty)
    return L.Public(v) and type(v)=='string' and #v<=max and (empty or v:find('%S')~=nil)
        and not v:find('[%z\1-\8\11\12\14-\31\127]')
end
local function sameLocation(a,b)
    for _,key in ipairs({'mapID','x','y','zone','subzone','floor','instance','meaning','origin','source','note','precision','method'}) do
        if a[key]~=b[key] then return false end
    end
    return true
end
function L.Copy(value)
    local seen,nodes={},0
    local function copy(v,depth)
        if not L.Public(v) then return nil end
        if type(v)~='table' then return v end
        if depth>16 or getmetatable(v) or seen[v] then return nil end
        nodes=nodes+1;if nodes>20000 then return nil end
        seen[v]=true;local out={}
        for k,x in pairs(v) do if type(k)=='string' or type(k)=='number' then out[k]=copy(x,depth+1) end end
        seen[v]=nil;return out
    end
    return copy(value,0)
end
-- Detached top-level candidates keep every collection and unknown metadata.
-- Validation builds replacement owned collections before any live mutation.
function L.EntryCandidate(value)
    local out={};for key,v in pairs(value) do out[key]=v end;return out
end
function L.Player()
    local fn=UnitNameUnmodified or UnitName
    if type(fn)~='function' then return 'Unknown player' end
    local ok,name,surname=pcall(fn,'player')
    if not ok or not L.Public(name) or not L.Public(surname) or type(name)~='string' or name=='' then return 'Unknown player' end
    if type(surname)=='string' and surname~='' then
        local full=L.Read(NameUtil and NameUtil.GetFullNameWithoutRealm,name,surname)
        if L.Text(full,160) then return full end
        return 'Unknown player'
    end
    return name
end
function L.Plain(raw)
    if not L.Public(raw) or type(raw)~='string' then return '' end
    local markup={html=true,body=true,p=true,h1=true,h2=true,h3=true,br=true,a=true,img=true,b=true,i=true,u=true,font=true,div=true,span=true}
    local out=raw:gsub('|H.-|h(.-)|h','%1'):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
        :gsub('|T.-|t',''):gsub('|A.-|a',''):gsub('<[Bb][Rr]%s*/?>','\n')
        :gsub('</[Pp]>','\n\n'):gsub('</[Hh][1-6]>','\n\n'):gsub('</[Ll][Ii]>','\n'):gsub('<[^>]*>',function(tag)
            local name=tag:match('^</?([%a%d]+)[%s/>]')
            return name and markup[name:lower()] and '' or tag
        end):gsub('&lt;','<'):gsub('&gt;','>')
        :gsub('&quot;','"'):gsub('&apos;',"'"):gsub('&nbsp;',' '):gsub('&amp;','&')
    local cleaned=out:gsub('[%z\1-\8\11\12\14-\31\127]','');return cleaned
end
function L.Location(value,meaning)
    if not plainTable(value) then return nil,Tr("Invalid location.") end
    local out={};meaning=meaning or value.meaning or 'observation'
    if meaning=='read' then meaning='read-here' elseif meaning=='found' then meaning='found-here' end
    if not meanings[meaning] then return nil,Tr("Choose what this location records.") end
    out.meaning=meaning
    for _,key in ipairs({'zone','subzone','floor','instance','source','note'}) do
        if not L.Text(value[key] or '',key=='note' and 4000 or 200,true) then return nil,Tr("Invalid location label.") end
        out[key]=value[key] or ''
    end
    if value.mapID~=nil then
        if not L.Integer(value.mapID,1,2147483647) then return nil,Tr("Invalid map ID.") end
        out.mapID=value.mapID
    end
    out.precision=value.precision or ((value.x~=nil and value.origin=='manual') and 'manual' or 'unknown');out.method=value.method or 'manual'
    if out.precision~='unknown' and out.precision~='player' and out.precision~='manual' then return nil,Tr("Invalid coordinate precision.") end
    if not methods[out.method] then return nil,Tr("Invalid location method.") end
    if value.x~=nil or value.y~=nil then
        if meaning=='mentioned' then return nil,Tr("A merely mentioned place has no established coordinates; leave its position unknown.") end
        if not L.Position(value) or (value.x==0 and value.y==0) or out.precision=='unknown' then return nil,Tr("Coordinates require a map, both values and an explicit approximation.") end
        out.x,out.y=value.x,value.y
    else out.precision='unknown' end
    out.origin=value.origin or (out.method=='manual' and 'manual' or 'captured')
    if not origins[out.origin] then return nil,Tr("Invalid location origin.") end
    if value.at~=nil and not L.Integer(value.at,0,9999999999) then return nil,Tr("Invalid location time.") end
    out.at=value.at or L.Now()
    if value.id~=nil then if not L.Text(value.id,64) then return nil,Tr("Invalid location ID.") end;out.id=value.id end
    return out
end
function L.CurrentLocation(meaning)
    local p=ns.Atlas.CurrentLocation();p.precision=L.Position(p) and 'player' or 'unknown';p.method='observed'
    p.instance=L.Read(GetInstanceInfo) or '';return L.Location(p,meaning or 'observation')
end
function L.LocationText(p)
    if type(p)~='table' then return Tr('Location unknown') end
    local label=p.zone and p.zone~='' and p.zone or Tr('Unknown zone')
    if p.subzone and p.subzone~='' then label=label..' / '..p.subzone end
    if p.floor and p.floor~='' then label=label..' / '..p.floor end
    if p.instance and p.instance~='' then label=label..' / '..p.instance end
    if L.Position(p) then label=label..string.format(Tr(' • %.2f, %.2f (%s)'),p.x/100,p.y/100,p.precision=='player' and Tr('approximate player position') or Tr('manually placed')) end
    return label..' • '..Tr(p.meaning or 'observation')
end
local function provenance(value,out)
    out.origin=value.origin or 'manual';out.nature=value.nature or 'annotation';out.method=value.method or 'manual'
    if not origins[out.origin] or not natures[out.nature] or not methods[out.method] then return nil,Tr("Invalid passage provenance.") end
    if value.personallyViewed~=nil and type(value.personallyViewed)~='boolean' then return nil,Tr("Invalid viewed flag.") end
    out.personallyViewed=out.origin=='captured' and value.personallyViewed==true
    for _,key in ipairs({'source','sourceTitle','speaker','sender','claimedObserver','claim','locale'}) do
        if not L.Text(value[key] or '',key=='claim' and 1000 or 200,true) then return nil,Tr("Invalid source attribution.") end
        out[key]=value[key] or ''
    end
    if value.at~=nil and not L.Integer(value.at,0,9999999999) then return nil,Tr("Invalid passage time.") end
    out.at=value.at or L.Now()
    if value.received~=nil then if not L.Integer(value.received,0,9999999999) then return nil,Tr("Invalid received time.") end;out.received=value.received end
    return out
end
function L.Page(value)
    if not plainTable(value) or not rawText(value.raw,L.MAX_PAGE_BYTES,true) then return nil,Tr("Source page is unreadable or exceeds 128 KiB; nothing was truncated.") end
    local out={raw=value.raw,nature='source'}
    if value.number~=nil then if not L.Integer(value.number,1,L.MAX_PAGES) then return nil,Tr("Page number is outside 1–256.") end;out.number=value.number end
    if value.sourcePage~=nil then if not L.Integer(value.sourcePage,0,100000) then return nil,Tr("Invalid original page number.") end;out.sourcePage=value.sourcePage end
    for _,key in ipairs({'first','last','hasNext'}) do
        if value[key]~=nil and type(value[key])~='boolean' then return nil,Tr("Invalid page boundary evidence.") end
        if value[key]~=nil then out[key]=value[key] end
    end
    local _,err=provenance(value,out);if err then return nil,err end
    out.nature='source';return out
end
-- A translation carries its exact original, never a title-only association or
-- a foreign archive ID. It remains understandable after forwarding/deletion.
local translationFields={translator=200,fromLanguage=80,toLanguage=80,sourceTitle=200,sourceRaw=131072}
function L.Translation(value)
    if not plainTable(value) then return nil,Tr("Translation details are missing.") end
    for key in pairs(value) do if not translationFields[key] and key~='page' then return nil,Tr("Unexpected translation detail.") end end
    local out={}
    for key,max in pairs(translationFields) do
        local valid=key=='sourceRaw' and rawText(value[key],max) or key~='sourceRaw' and L.Text(value[key],max)
        if not valid then return nil,Tr("Enter a translator, both languages, source title and original text within their limits.") end
        out[key]=value[key]
    end
    if value.page~=nil then
        if not L.Integer(value.page,0,100000) then return nil,Tr("Invalid translated page number.") end
        out.page=value.page
    end
    return out
end
function L.TranslationLabel(t)
    return string.format(Tr('Translation • %s → %s%s • %s'),t.fromLanguage,t.toLanguage,t.page~=nil and string.format(Tr(' • page %s'),t.page) or '',t.translator)
end
local function sameTranslation(a,b)
    if not a or not b then return a==b end
    for key in pairs(translationFields) do if a[key]~=b[key] then return false end end
    return a.page==b.page
end
function L.Passage(value)
    if not plainTable(value) or not rawText(value.raw or value.text,L.MAX_PAGE_BYTES) then return nil,Tr("Enter passage text, up to 128 KiB; nothing was truncated.") end
    local out={raw=value.raw or value.text}
    local _,err=provenance(value,out);if err then return nil,err end
    if out.nature=='translation' then
        out.translation,err=L.Translation(value.translation);if not out.translation then return nil,err end
    elseif value.translation~=nil then return nil,Tr("Translation details require a translation passage.") end
    if value.id~=nil then if not L.Text(value.id,64) then return nil,Tr("Invalid passage ID.") end;out.id=value.id end
    if value.private~=nil and type(value.private)~='boolean' then return nil,Tr("Invalid privacy flag.") end
    if value.private~=nil then out.private=value.private
    else out.private=not (out.nature=='source' or out.nature=='translation' or (out.nature=='account' and out.origin=='captured')) end
    return out
end
function L.Link(value)
    if not plainTable(value) then return nil,Tr("Invalid related record.") end
    local out={section=value.section,id=value.id or value.key,label=value.label or value.name or '',explanation=value.explanation or value.reason or ''}
    if not ({lore=true,bestiary=true,gathering=true,atlas=true,angling=true,merchants=true,ledger=true,treasure=true})[out.section]
        or not (L.Text(out.id,160) or L.Integer(out.id,1,2147483647)) or not L.Text(out.label,200,true)
        or not L.Text(out.explanation,4000,true) then return nil,Tr("Choose a valid related record and plain labels.") end
    if value.atlasOwner~=nil then
        if out.section~='atlas' or not L.Integer(value.atlasOwner,1,2147483647) then return nil,Tr("Invalid Atlas reference owner.") end
        out.atlasOwner=value.atlasOwner
    end
    return out
end
local function tags(value)
    if not L.Array(value or {},L.MAX_TAGS) then return nil end
    local out,seen={},{}
    for _,tag in ipairs(value or {}) do
        if not L.Text(tag,80) then return nil end
        local key=tag:lower();if not seen[key] then out[#out+1]=tag;seen[key]=true end
    end
    return out
end
local fieldLimits={title=200,sourceTitle=200,subtype=80,description=16000,notes=32000,theory=16000,nextStep=4000,
    sourceName=200,sourceKind=80,locale=40,identity=200,captureReason=1000,importedFrom=200}
local function fields(value,kind)
    if not plainTable(value) then return nil,Tr("Invalid entry fields.") end
    local out={kind=aliases[kind] or kind}
    if not L.kinds[out.kind] then return nil,Tr("Choose writings, landmarks, people or mysteries.") end
    for key,max in pairs(fieldLimits) do
        -- Optional import link: absent on every archive entry that was not imported.
        if key~='importedFrom' or value[key]~=nil then
            if not L.Text(value[key] or '',max,key~='title') then return nil,string.format(Tr('Invalid or oversized %s.'),key) end
            out[key]=value[key] or ''
        end
    end
    out.tags=tags(value.tags);if not out.tags then return nil,Tr("Use at most 32 plain tags, each up to 80 bytes.") end
    if value.revisit~=nil and type(value.revisit)~='boolean' then return nil,Tr("Invalid revisit flag.") end
    out.revisit=value.revisit==true;out.status=value.status or 'open'
    out.origin=value.origin or 'manual';if not origins[out.origin] then return nil,Tr("Invalid entry origin.") end
    if not statuses[out.status] then return nil,Tr("Choose open, investigating or resolved.") end
    out.captureStatus=value.captureStatus or 'partial'
    if not captureStatuses[out.captureStatus] then return nil,Tr("Invalid writing capture status.") end
    if value.npcID~=nil then if not L.Integer(value.npcID,1,2147483647) then return nil,Tr("Invalid NPC ID.") end;out.npcID=value.npcID end
    for _,key in ipairs({'firstPage','lastPage'}) do
        if value[key]~=nil then if not L.Integer(value[key],1,L.MAX_PAGES) then return nil,Tr("Invalid known page boundary.") end;out[key]=value[key] end
    end
    if out.firstPage and out.lastPage and out.lastPage<out.firstPage then return nil,Tr("Page boundaries are inconsistent.") end
    return out
end
-- Lorever-style discovery parts of an imported entry: [part key] = time it was found.
local function discoveredParts(values)
    if values==nil then return {} end
    if not plainTable(values) then return nil end
    local out,count={},0
    for key,at in pairs(values) do
        if not L.Text(key,200) or not L.Integer(at,0,9999999999) then return nil end
        out[key]=at;count=count+1
        if count>L.MAX_PARTS then return nil end
    end
    return out
end
local function reports(values)
    -- At most 32 historical copies could predate evidence deduplication. Keeping
    -- all of them can leave at most 31 redundant copies alongside 32 revisions.
    -- This physical ceiling and the unchanged byte limits bound preserved data.
    if not L.Array(values or {},L.MAX_REPORTS*2-1) then return nil,Tr("Too many stored report snapshots.") end
    local out,seen,count={},{},0
    for _,report in ipairs(values or {}) do
        if not ns.LoreReports then return nil,Tr("Report validation is unavailable; saved data was preserved.") end
        local valid,err=ns.LoreReports.NormalizeStored(report);if not valid then return nil,err end
        local key=ns.LoreReports.EvidenceKey(valid)
        if not seen[key] then seen[key]=true;count=count+1 end
        if count>L.MAX_REPORTS then return nil,Tr("Use at most 32 evidence revisions per entry.") end
        out[#out+1]=valid
    end
    return out
end
local function reportBytes(values)
    local bytes=0
    for _,r in ipairs(values or {}) do
        for _,p in ipairs(r.pages or {}) do bytes=bytes+#p.raw end
        for _,p in ipairs(r.passages or {}) do bytes=bytes+#p.raw end
        for _,value in pairs(r.annotations or {}) do if type(value)=='string' then bytes=bytes+#value end end
    end
    return bytes
end
local bytesOf
function L.ValidateEntry(value,id)
    if not plainTable(value) or not L.Text(id or value.id,64) or (id and value.id~=id) then return nil,Tr("Invalid entry identity.") end
    local out,err=fields(value,value.kind);if not out then return nil,err end
    out.id=id or value.id
    for _,key in ipairs({'created','updated'}) do
        if not L.Integer(value[key],0,9999999999) then return nil,Tr("Invalid entry time.") end;out[key]=value[key]
    end
    for _,key in ipairs({'firstEncounter','lastEncounter'}) do
        if value[key]~=nil then if not L.Integer(value[key],0,9999999999) then return nil,Tr("Invalid encounter time.") end;out[key]=value[key] end
    end
    if out.firstEncounter and out.lastEncounter and out.lastEncounter<out.firstEncounter then return nil,Tr("Encounter dates are inconsistent.") end
    out.locations={};out.links={};out.passages={};out.pages={};local bytes=0
    for _,spec in ipairs({{'locations',L.MAX_LOCATIONS,L.Location},{'links',L.MAX_LINKS,L.Link},{'passages',L.MAX_PASSAGES,L.Passage}}) do
        if not L.Array(value[spec[1]] or {},spec[2]) then return nil,string.format(Tr('Invalid or excessive %s.'),spec[1]) end
        local seen={}
        for _,item in ipairs(value[spec[1]] or {}) do
            local v,e=spec[3](item);if not v then return nil,e end
            if spec[1]~='links' and (not v.id or seen[v.id]) then return nil,Tr("Missing or duplicate record identity.") end
            if v.id then seen[v.id]=true end
            if v.raw then bytes=bytes+#v.raw end
            out[spec[1]][#out[spec[1]]+1]=v
        end
    end
    if not plainTable(value.pages or {}) or L.Count(value.pages or {})>L.MAX_PAGES then return nil,Tr("Invalid or excessive writing pages.") end
    for key,page in pairs(value.pages or {}) do
        if not (L.Integer(key,1,L.MAX_PAGES) or (L.Text(key,64) and key:match('^unknown:%d+$'))) then return nil,Tr("Invalid local page key.") end
        local p,e=L.Page(page);if not p then return nil,e end
        if type(key)=='number' and p.number~=key then return nil,Tr("Page number does not match its key.") end
        if type(key)=='string' and p.number~=nil then return nil,Tr("Unknown page has an invented number.") end
        out.pages[key]=p;bytes=bytes+#p.raw
    end
    out.reports,err=reports(value.reports);if not out.reports then return nil,err end
    if value.parts~=nil then
        out.parts=discoveredParts(value.parts);if not out.parts then return nil,Tr("Invalid discovered parts.") end
    end
    if bytesOf(out)>L.MAX_WORK_BYTES then return nil,Tr("Work exceeds 4 MiB; nothing was truncated.") end
    if value.variantOf~=nil then if not L.Text(value.variantOf,64) then return nil,Tr("Invalid variant identity.") end;out.variantOf=value.variantOf end
    return out
end
local function itemBytes(value)
    if type(value)=='string' then return #value end
    local bytes=0;if type(value)=='table' then for _,v in pairs(value) do bytes=bytes+itemBytes(v) end end
    return bytes
end
bytesOf=function(e)
    local bytes=0;for key in pairs(fieldLimits) do bytes=bytes+itemBytes(e[key]) end
    for _,key in ipairs({'tags','pages','passages','locations','links','reports'}) do bytes=bytes+itemBytes(e[key]) end
    return bytes
end
function L.SupportsStore(saved)
    if not plainTable(saved) or (saved.schema~=nil and not L.Integer(saved.schema,0,L.SCHEMA)) then return false end
    for _,key in ipairs({'entries','state','aliases'}) do if saved[key]~=nil and not plainTable(saved[key]) then return false end end
    return true
end
function L.RecordReference(db,e)
    return 'lore:'..(e.exportKey or tostring(db.exportOrigin or db.archiveID)..':'..e.id..':'..e.created)
end
function L.EnsureReferences(db)
    if not L.SupportsStore(db) then return end
    if not L.Text(db.archiveID,160) then db.archiveID=tostring(L.Now())..'-'..math.random(1,999999999)..'-'..math.random(1,999999999) end
    for id,e in pairs(db.entries or {}) do
        if type(e)=='table' and e.id==id and L.Text(id,64) and L.Integer(e.created,0,9999999999) then
            if not e.reference then
                e.reference=L.RecordReference(db,e);e.legacyAnnalsIdentity=tostring(e.created)
            end
        end
    end
end
function ns.CreateLoreJournal(saved)
    local readOnly=ns.InitializationBlocked or not L.SupportsStore(saved)
    local db=readOnly and {} or saved
    db.schema=L.SCHEMA;db.entries=db.entries or {};db.state=db.state or {}
    db.serial=L.Integer(db.serial,0,999999999) and db.serial or 0
    if not L.Text(db.archiveID,160) then db.archiveID=tostring(L.Now())..'-'..tostring(math.random(1,999999999))..'-'..tostring(math.random(1,999999999)) end
    L.EnsureReferences(db)
    local j={db=db,saved=saved,entries={},state=db.state,readOnly=readOnly,invalid=0,revision=0,cache={},sessions={}}
    for id,e in pairs(db.entries) do
        local valid=L.ValidateEntry(e,id)
        if valid then for key,v in pairs(valid) do e[key]=v end;j.entries[id]=e else j.invalid=j.invalid+1 end
    end
    function j:Get(id)
        local seen={}
        while id and not seen[id] do
            if self.entries[id] then return self.entries[id] end
            seen[id]=true
            local alias=db.aliases and db.aliases[id]
            id=plainTable(alias) and L.Text(alias.target,64) and alias.target or nil
        end
    end
    function j:Reference(reference)
        if not L.Text(reference,500) then return end
        local found
        for _,e in pairs(self.entries) do if e.reference==reference then
            if found and found~=e then return end
            found=e
        end end
        for id,alias in pairs(db.aliases or {}) do
            if plainTable(alias) and alias.reference==reference then
                local e=self:Get(id)
                if e and found and found~=e then return end
                found=e or found
            end
        end
        return found
    end
    function j:Title(e) if type(e)~='table' then e=self:Get(e) end;return e and e.title or Tr('Missing record') end
    function j:Changed(e)
        self.revision=self.revision+1
        local id=type(e)=='table' and e.id or e
        if id then self.cache[id]=nil else self.cache={} end
        if type(e)=='table' then e.updated=L.Now() end
        if self.onChange then self.onChange(type(e)=='table' and e.id or e) end
    end
    function j:Next(prefix)
        local reserved={}
        for id,alias in pairs(db.aliases or {}) do
            reserved[id]=true;if plainTable(alias) and L.Text(alias.target,64) then reserved[alias.target]=true end
        end
        repeat db.serial=db.serial+1 until not db.entries[(prefix or 'lore:')..db.serial] and not reserved[(prefix or 'lore:')..db.serial]
        return (prefix or 'lore:')..db.serial
    end
    function j:ArchiveBytes() local n=itemBytes(db.aliases);for _,e in pairs(self.entries) do n=n+bytesOf(e) end;return n end
    -- Requested by the visible catalogue only; uses the capture/import byte
    -- model, not serialized file size. Never normalizes or writes saved data.
    function j:StorageStatus()
        if self.readOnly then return Tr('Archive: read-only'), Tr('Saved data is unsupported; archive usage is unavailable. Preserved data has not been measured.') end
        local bytes,entries=self:ArchiveBytes(),L.Count(db.entries)
        local usage=string.format(Tr('Archive: %.2f / %g MiB'),math.floor(bytes/1048576*100)/100,L.MAX_ARCHIVE_BYTES/1048576)
        local detail=string.format(Tr('%d / %d archive bytes\n%d / %d entry slots'),bytes,L.MAX_ARCHIVE_BYTES,entries,L.MAX_ENTRIES)
        detail=detail..string.format(Tr('\nCounts archived text and evidence, not total SavedVariables file size. Each entry also has a %g MiB limit.'),L.MAX_WORK_BYTES/1048576)
        if self.invalid>0 then
            usage=Tr('Archive: usage incomplete')
            detail=detail..string.format(Tr('\nByte usage covers valid entries only. %s invalid saved entries are preserved but cannot be measured.'),self.invalid)
        elseif bytes>=L.MAX_ARCHIVE_BYTES or entries>=L.MAX_ENTRIES then detail=Tr('An archive limit has been reached.\n')..detail
        elseif bytes>=L.MAX_ARCHIVE_BYTES*0.9 or entries>=L.MAX_ENTRIES*0.9 then detail=Tr('Near an archive limit.\n')..detail end
        return usage,detail
    end
    function j:Encounter(e,at)
        at=L.Integer(at,0,9999999999) and at or L.Now()
        e.firstEncounter=e.firstEncounter and math.min(e.firstEncounter,at) or at
        e.lastEncounter=e.lastEncounter and math.max(e.lastEncounter,at) or at
    end
    function j:CanAddBytes(e,n)
        if bytesOf(e)+n>L.MAX_WORK_BYTES then return nil,Tr("Work is full (4 MiB); nothing was truncated.") end
        if self:ArchiveBytes()+n>L.MAX_ARCHIVE_BYTES then return nil,Tr("Archive is full (32 MiB); nothing was removed.") end
        return true
    end
    function j:Recorded(e)
        if e.origin~='reported' and ns.RecordFieldbookDiscovery then ns.RecordFieldbookDiscovery("lore",e,self) end
        if self.onRecorded then self.onRecorded(e) end
    end
    function j:Create(kind,value,deferRecorded,dryRun)
        if self.readOnly then return nil,Tr("This archive uses an unsupported schema and is read-only.") end
        if L.Count(db.entries)>=L.MAX_ENTRIES then return nil,Tr("Archive is full (2,000 entries); nothing was removed.") end
        local e,err=fields(value or {},kind);if not e then return nil,err end
        e.reports,err=reports(value and value.reports);if not e.reports then return nil,err end
        if bytesOf(e)>L.MAX_WORK_BYTES or self:ArchiveBytes()+bytesOf(e)>L.MAX_ARCHIVE_BYTES then return nil,Tr("Archive capacity exceeded; nothing was removed.") end
        if dryRun then return e end
        e.id=self:Next();e.created=L.Now();e.updated=e.created;e.locations={};e.links={};e.passages={};e.pages={}
        e.reference=L.RecordReference(db,e)
        if db.exportOrigin then e.exportSource=L.Player() end
        db.entries[e.id]=e;self.entries[e.id]=e;self:Changed(e)
        if not deferRecorded then self:Recorded(e) end
        return e
    end
    function j:ReplaceEntry(id,candidate,dryRun)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local old=self:Get(id);if not old then return nil,Tr("Entry no longer exists.") end
        id=old.id
        local replacement,err=L.ValidateEntry(candidate,id);if not replacement then return nil,err end
        if replacement.kind~=old.kind then return nil,Tr("An entry cannot change kind.") end
        if bytesOf(replacement)>L.MAX_WORK_BYTES or self:ArchiveBytes()-bytesOf(old)+bytesOf(replacement)>L.MAX_ARCHIVE_BYTES then return nil,Tr("Archive is full (32 MiB); nothing was changed.") end
        -- Preserve unrecognized local metadata while validating every owned collection.
        local merged=L.EntryCandidate(candidate);for key,v in pairs(replacement) do merged[key]=v end
        if dryRun then return merged end
        db.entries[id]=merged;self.entries[id]=merged;self:Changed(merged);return merged
    end
    function j:Update(id,value)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local e=self:Get(id);if not e then return nil,Tr("Entry no longer exists.") end
        if not plainTable(value) then return nil,Tr("Invalid entry fields.") end
        local merged=L.EntryCandidate(e)
        for key in pairs(fieldLimits) do if value[key]~=nil then merged[key]=value[key] end end
        for _,key in ipairs({'tags','revisit','status','npcID'}) do if value[key]~=nil then merged[key]=value[key] end end
        local normalized,err=fields(merged,e.kind);if not normalized then return nil,err end
        local proposed=bytesOf(e)
        for key in pairs(fieldLimits) do proposed=proposed-itemBytes(e[key])+itemBytes(normalized[key]) end
        proposed=proposed-itemBytes(e.tags)+itemBytes(normalized.tags)
        if proposed>L.MAX_WORK_BYTES or self:ArchiveBytes()-bytesOf(e)+proposed>L.MAX_ARCHIVE_BYTES then return nil,Tr("Archive capacity exceeded; no annotations were changed.") end
        -- Captured identity, title and page boundaries are historical source facts, not editable annotations.
        for key,v in pairs(normalized) do
            if key~='identity' and key~='sourceTitle' and key~='sourceKind' and key~='locale' and key~='captureStatus' and key~='captureReason'
                and key~='firstPage' and key~='lastPage' then e[key]=v end
        end
        self:Changed(e);return e
    end
    function j:Delete(id)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local entry=self:Get(id);if not entry then return nil,Tr("Entry no longer exists.") end;id=entry.id
        db.entries[id]=nil;self.entries[id]=nil
        for key,s in pairs(self.sessions) do if s.id==id then self.sessions[key]=nil end end
        self:Changed();return true
    end
    function j:AddPassage(id,value)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local e=self:Get(id);if not e then return nil,Tr("Entry no longer exists.") end
        local p,err=L.Passage(value);if not p then return nil,err end
        for _,old in ipairs(e.passages) do
            if old.raw==p.raw and old.origin==p.origin and old.nature==p.nature and old.source==p.source and old.speaker==p.speaker
                and old.sender==p.sender and old.claimedObserver==p.claimedObserver and old.private==p.private
                and old.sourceTitle==p.sourceTitle and old.locale==p.locale and old.claim==p.claim and sameTranslation(old.translation,p.translation) then
                if p.origin=='captured' then self:Encounter(e,p.at);self:Changed(e) end
                return old
            end
        end
        if #e.passages>=L.MAX_PASSAGES then return nil,Tr("Entry has 256 passages; nothing was removed.") end
        local ok;ok,err=self:CanAddBytes(e,itemBytes(p));if not ok then return nil,err end
        p.id=self:Next('passage:');e.passages[#e.passages+1]=p
        if p.origin=='captured' then self:Encounter(e,p.at) end
        self:Changed(e);return p
    end
    function j:RemovePassage(id,passageID)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local e=self:Get(id);if not e then return nil,Tr("Entry no longer exists.") end
        for i,p in ipairs(e.passages) do if p.id==passageID then
            if p.origin~='manual' then return nil,Tr("Captured and reported source passages are immutable; remove the entry instead.") end
            table.remove(e.passages,i);self:Changed(e);return true
        end end
        return nil,Tr("Passage no longer exists.")
    end
    function j:AddLocation(id,value)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local e=self:Get(id);if not e then return nil,Tr("Entry no longer exists.") end
        local p,err=L.Location(value);if not p then return nil,err end
        for _,old in ipairs(e.locations) do
            if sameLocation(old,p) then
                if p.origin=='captured' and p.meaning~='mentioned' and p.meaning~='reported' then self:Encounter(e,p.at);self:Changed(e) end
                return old
            end
        end
        if #e.locations>=L.MAX_LOCATIONS then return nil,Tr("Entry has 100 locations; nothing was removed.") end
        local ok;ok,err=self:CanAddBytes(e,itemBytes(p));if not ok then return nil,err end
        p.id=self:Next('location:');e.locations[#e.locations+1]=p
        if p.origin=='captured' and p.meaning~='mentioned' and p.meaning~='reported' then self:Encounter(e,p.at) end
        self:Changed(e);return p
    end
    function j:RemoveLocation(id,locationID)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local e=self:Get(id);if not e then return nil,Tr("Entry no longer exists.") end
        for i,p in ipairs(e.locations) do if p.id==locationID then table.remove(e.locations,i);self:Changed(e);return true end end
        return nil,Tr("Location no longer exists.")
    end
    function j:AddLink(id,value)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local e=self:Get(id);if not e then return nil,Tr("Entry no longer exists.") end
        local p,err=L.Link(value);if not p then return nil,err end
        for _,old in ipairs(e.links) do if old.section==p.section and old.id==p.id then return old end end
        if #e.links>=L.MAX_LINKS then return nil,Tr("Entry has 100 links; nothing was removed.") end
        local ok;ok,err=self:CanAddBytes(e,itemBytes(p));if not ok then return nil,err end
        e.links[#e.links+1]=p;self:Changed(e);return p
    end
    function j:RemoveLink(id,linkID,section)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local e=self:Get(id);if not e then return nil,Tr("Entry no longer exists.") end
        for i,p in ipairs(e.links) do if (p.id==linkID or (not section and type(linkID)=='number' and i==linkID)) and (not section or p.section==section) then table.remove(e.links,i);self:Changed(e);return true end end
        return nil,Tr("Link no longer exists.")
    end
    function j:WritingSummary(e)
        if type(e)~='table' then e=self:Get(e) end
        if not e or e.kind~='writing' then return {status='partial',captured=0,missing={},first=nil,last=nil} end
        local captured,missing,highest=0,{},0
        for n,page in pairs(e.pages) do
            captured=captured+1
            if type(n)=='number' then highest=math.max(highest,n+(page.hasNext and 1 or 0)) end
        end
        -- Numbered pages establish earlier gaps even before the last page has
        -- been encountered. Never invent pages beyond the known extent.
        for n=e.firstPage or 1,math.max(e.lastPage or 0,highest) do if not e.pages[n] then missing[#missing+1]=n end end
        local complete=e.firstPage==1 and e.lastPage~=nil and #missing==0
        local status=e.captureStatus
        if e.sourceKind=='item-tooltip' and captured==0 and #e.reports==0 then
            status='unread'
            for _,p in ipairs(e.passages) do if p.nature=='source' then status='partial';break end end
        end
        if status=='complete' and not complete then status='partial' end
        if status=='partial' and complete then status='complete' end
        return {status=status,captured=captured,first=e.firstPage,last=e.lastPage,missing=missing,complete=complete,reason=e.captureReason}
    end
    function j:SetCaptureStatus(id,status,reason)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        local e=self:Get(id);if not e or e.kind~='writing' then return nil,Tr("Writing no longer exists.") end
        if not captureStatuses[status] or not L.Text(reason or '',1000,true) then return nil,Tr("Invalid capture status.") end
        if status=='complete' and not self:WritingSummary(e).complete then return nil,Tr("A complete capture requires every page from the known beginning to the known end.") end
        e.captureStatus=status;e.captureReason=reason or '';self:Changed(e);return true
    end
    function j:EndCapture(sessionID) self.sessions[sessionID]=nil end
    function j:FindItemWriting(identity,locale,sourceKind)
        for _,e in pairs(self.entries) do
            if e.kind=='writing' and e.origin=='captured' and e.identity==identity and e.locale==locale
                and (not sourceKind or e.sourceKind==sourceKind) and not L.IsMail(e) then return e end
        end
    end
    local function compatible(source,target)
        if source.kind~='writing' or target.kind~='writing' or source.origin~='captured' or target.origin~='captured'
            or not next(source.pages) or not next(target.pages) then return false end
        for _,key in ipairs({'sourceTitle','sourceKind','identity','locale'}) do if source[key]~=target[key] then return false end end
        if source.firstPage and target.firstPage and source.firstPage~=target.firstPage
            or source.lastPage and target.lastPage and source.lastPage~=target.lastPage then return false end
        for _,entry in ipairs({source,target}) do for n,p in pairs(entry.pages) do
            if type(n)~='number' or p.origin~='captured' then return false end
        end end
        for n,p in pairs(source.pages) do if target.pages[n] and target.pages[n].raw~=p.raw then return false end end
        local last=source.lastPage or target.lastPage
        if last then
            for n in pairs(source.pages) do if n>last then return false end end
            for n in pairs(target.pages) do if n>last then return false end end
        end
        return true
    end
    local function mergeWriting(source,target)
        local merged=L.Copy(target)
        if not merged then return nil,Tr("The work could not be staged safely.") end
        local serial=db.serial
        local function childID()
            serial=serial+1;return 'merged:'..serial
        end
        for _,key in ipairs({'title','subtype','description','notes','theory','nextStep','status','captureReason'}) do
            if source[key]~='' and source[key]~=target[key] then
                local p=L.Passage({raw=source[key],origin='manual',nature='annotation',method='manual',
                    source='Merged entry '..source.id..' '..key,private=true,at=source.updated})
                if not p then return nil,Tr("An annotation could not be preserved.") end
                p.id=childID();merged.passages[#merged.passages+1]=p
            end
        end
        for _,key in ipairs({'passages','locations','links','reports'}) do
            local ids={};for _,old in ipairs(merged[key]) do if old.id then ids[old.id]=true end end
            for _,value in ipairs(source[key]) do
                local item=L.Copy(value)
                if not item then return nil,Tr("Source metadata could not be preserved.") end
                if item.id and ids[item.id] then item.id=childID() end
                if item.id then ids[item.id]=true end
                merged[key][#merged[key]+1]=item
            end
        end
        for _,tag in ipairs(source.tags) do
            local found=false;for _,old in ipairs(merged.tags) do if old==tag then found=true end end
            if not found then merged.tags[#merged.tags+1]=tag end
        end
        merged.revisit=merged.revisit or source.revisit
        merged.updated=math.max(merged.updated,source.updated)
        if source.firstEncounter then j:Encounter(merged,source.firstEncounter) end
        if source.lastEncounter then j:Encounter(merged,source.lastEncounter) end
        for key,page in pairs(source.pages) do
            if not merged.pages[key] then merged.pages[key]=L.Copy(page)
            elseif page.personallyViewed then merged.pages[key].personallyViewed=true end
            if page.hasNext then merged.pages[key].hasNext=true end
        end
        merged.firstPage=merged.firstPage or source.firstPage;merged.lastPage=merged.lastPage or source.lastPage
        if merged.variantOf and (j:Get(merged.variantOf)==source or j:Get(merged.variantOf)==target) then merged.variantOf=nil end
        merged.captureStatus=j:WritingSummary(merged).complete and 'complete' or 'partial'
        local alias={target=target.id,reference=source.reference,
            exportKey=source.exportKey or tostring(db.exportOrigin or db.archiveID)..':'..source.id..':'..source.created,
            exportSource=source.exportSource,created=source.created}
        -- Preserve extension metadata even when another module owns its meaning.
        local owned={id=true,reference=true,exportKey=true,exportSource=true,created=true,updated=true,
            firstEncounter=true,lastEncounter=true,kind=true,origin=true,revisit=true,status=true,captureStatus=true,
            firstPage=true,lastPage=true,pages=true,passages=true,locations=true,links=true,reports=true,tags=true}
        for key in pairs(fieldLimits) do owned[key]=true end
        for key,v in pairs(source) do if not owned[key] then
            alias.metadata=alias.metadata or {};alias.metadata[key]=L.Copy(v)
            if alias.metadata[key]==nil and v~=nil then return nil,Tr("Extension metadata could not be preserved.") end
        end end
        local valid,reason=L.ValidateEntry(merged,target.id)
        if not valid then return nil,reason end
        if j:ArchiveBytes()-bytesOf(source)-bytesOf(target)+bytesOf(merged)+itemBytes(alias)>L.MAX_ARCHIVE_BYTES then
            return nil,Tr("Archive is full (32 MiB).")
        end
        -- Publish only after every collection, annotation and byte limit passes.
        for key in pairs(target) do target[key]=nil end
        for key,v in pairs(merged) do target[key]=v end
        db.aliases=db.aliases or {};db.aliases[source.id]=alias;db.serial=serial
        db.entries[source.id]=nil;j.entries[source.id]=nil
        for _,old in pairs(db.aliases) do if plainTable(old) and old.target==source.id then old.target=target.id end end
        for _,s in pairs(j.sessions) do if s.id==source.id then s.id=target.id end end
        if j.state.selected==source.id then j.state.selected=target.id end
        j:Changed(target)
        return target
    end
    function j:CapturePage(context,value)
        if self.readOnly then return nil,Tr("Archive is read-only.") end
        if not plainTable(context) or not plainTable(value) or not L.Text(context.sessionID,160) then return nil,Tr("Readable source needs a valid session identity.") end
        local name=context.sourceName or context.itemName
        local sourceName=L.Text(name,200) and name or nil
        -- With no numeric ID, the clicked object's name identifies a reread
        -- even when two different plaques open under the same reader heading.
        local sourceTitle=context.sourceTitle or context.title
        local meta,err=fields({title=sourceName or context.title or 'Untitled writing',sourceTitle=sourceTitle or '',sourceKind=context.sourceKind or 'readable',
            sourceName=context.source,
            subtype=context.subtype or '',
            identity=context.identity or '',locale=context.locale or '',origin='captured'},'writing');if not meta then return nil,err end
        local incoming=L.Copy(value);incoming.origin='captured';incoming.nature='source';incoming.method=value.method or context.method or 'displayed'
        incoming.source=context.source or sourceName or context.title or '';incoming.sourceTitle=context.title or '';incoming.locale=context.locale or ''
        local p;p,err=L.Page(incoming);if not p then return nil,err end
        local loc;if context.location then loc,err=L.Location(context.location);if not loc then return nil,err end end
        local s=self.sessions[context.sessionID]
        if s and (s.identity~=meta.identity or s.title~=meta.sourceTitle or s.locale~=meta.locale or s.sourceKind~=meta.sourceKind) then
            return nil,Tr("The readable source changed during this session; begin a fresh capture.")
        end
        if not s then
            if L.Count(self.sessions)>=32 then return nil,Tr("Too many open reading sessions; close an earlier readable before starting another.") end
            s={identity=meta.identity,title=meta.sourceTitle,locale=meta.locale,sourceKind=meta.sourceKind,pages={},locations={}}
        end
        local key=p.number
        if not key then
            for k,old in pairs(s.pages) do if not old.number and old.raw==p.raw then key=k;break end end
            if not key then key='unknown:'..(L.Count(s.pages)+1) end
        end
        local seenPage=s.pages[key]
        if seenPage and seenPage.raw==p.raw and seenPage.personallyViewed then p.personallyViewed=true end
        local e=self:Get(s.id)
        local function match(candidate)
            if candidate.kind~='writing' or candidate.identity~=meta.identity or candidate.sourceTitle~=meta.sourceTitle
                or candidate.locale~=meta.locale or candidate.sourceKind~=meta.sourceKind or candidate.origin~='captured' then return false end
            local page=candidate.pages[key]
            if page and (page.raw~=p.raw or page.origin~='captured') then return false end
            for n,old in pairs(candidate.pages) do if type(n)~='number' or old.origin~='captured' then return false end end
            for n,seen in pairs(s.pages) do
                if n~=key and candidate.pages[n] and candidate.pages[n].raw~=seen.raw then return false end
            end
            local first=context.firstPage or (value.first and p.number)
            local last=context.lastPage or (value.last and p.number)
            if first and candidate.firstPage and first~=candidate.firstPage or last and candidate.lastPage and last~=candidate.lastPage then return false end
            if candidate.lastPage and p.number and p.number>candidate.lastPage then return false end
            if last then for n in pairs(candidate.pages) do if n>last then return false end end end
            return true
        end
        -- Compatible numbered captures may extend a partial work across visits.
        -- Conflicting versions still fork using only this session's evidence.
        if not e and p.number then
            local candidates={};local overlaps=false
            for _,candidate in pairs(self.entries) do
                if match(candidate) then candidates[#candidates+1]=candidate;if candidate.pages[key] then overlaps=true end end
            end
            local ambiguous=false
            for _,candidate in ipairs(candidates) do if not overlaps or candidate.pages[key] then
                if e and not compatible(candidate,e) and not overlaps then ambiguous=true end
                if not e or candidate.id<e.id then e=candidate end
            end end
            if ambiguous then e=nil end
            if e then s.borrowed=true end
        end
        -- The reader may have a different heading, a quest panel or no page
        -- number. Its first real page fills the sighted item in place.
        local sighting
        if not e and (meta.sourceKind=='readable' or meta.sourceKind=='object-dialogue') and meta.identity:match('^item:%d+$') then
            sighting=self:FindItemWriting(meta.identity,meta.locale,'item-tooltip')
            e=sighting
        end
        local old=e and e.pages[key]
        local fork=e and old and old.raw~=p.raw
        if e and not old and p.number and e.lastPage and p.number>e.lastPage then fork=true end
        if fork then
            s.variantOf=e.id;e=nil;s.borrowed=false
            for _,candidate in pairs(self.entries) do
                if match(candidate) and (not e or candidate.id<e.id) then e=candidate;s.borrowed=true end
            end
            old=e and e.pages[key]
        end
        local changedPage=seenPage and seenPage.raw~=p.raw
        local pending=changedPage and {} or L.Copy(s.pages);pending[key]=p
        local first=context.firstPage or (value.first and p.number) or (not changedPage and s.first or nil)
        local last=context.lastPage or (value.last and p.number) or (not changedPage and s.last or nil)
        if first~=nil and not L.Integer(first,1,L.MAX_PAGES) or last~=nil and not L.Integer(last,1,L.MAX_PAGES)
            or first and last and last<first then return nil,Tr("Invalid known page boundary.") end
        if e and s.borrowed and ((first and e.firstPage and first~=e.firstPage) or (last and e.lastPage and last~=e.lastPage)) then
            s.variantOf=e.id;e=nil;s.borrowed=false;old=nil
        end
        local sessionLocations={}
        for _,location in ipairs(s.locations) do sessionLocations[#sessionLocations+1]=location end
        local sessionLocation=loc~=nil
        if loc then for _,location in ipairs(sessionLocations) do if sameLocation(location,loc) then sessionLocation=false;break end end end
        if sessionLocation then sessionLocations[#sessionLocations+1]=loc end
        local newLocation=loc~=nil
        if loc and e then for _,location in ipairs(e.locations) do if sameLocation(location,loc) then newLocation=false;break end end end
        local locationNotice
        if newLocation and ((e and #e.locations>=L.MAX_LOCATIONS) or #sessionLocations>L.MAX_LOCATIONS) then
            -- Decline only the extra location, including its session copy and
            -- byte cost. The page still passes every ordinary archive limit.
            if sessionLocation then table.remove(sessionLocations) end
            loc=nil;newLocation=false
            locationNotice=Tr('Page archived. This reading location was not saved because the entry has reached the 100-location limit.')
        end
        local count,total=0,bytesOf(meta)+itemBytes(sessionLocations);for _,item in pairs(pending) do count=count+1;total=total+itemBytes(item) end
        if count>L.MAX_PAGES then return nil,Tr("Work has 256 pages; nothing was removed.") end
        if total>L.MAX_WORK_BYTES then return nil,Tr("Work exceeds 4 MiB; nothing was truncated.") end
        if not e and self:ArchiveBytes()+total>L.MAX_ARCHIVE_BYTES then return nil,Tr("Archive is full (32 MiB); nothing was removed.") end
        if e then
            local additional=(not old and itemBytes(p) or 0)+(newLocation and itemBytes(loc) or 0)
            if sighting then
                additional=additional+#meta.sourceTitle-#e.sourceTitle+#meta.sourceKind-#e.sourceKind
                if e.subtype=='' then additional=additional+#meta.subtype end
            end
            local ok;ok,err=self:CanAddBytes(e,additional);if not ok then return nil,err end
        end
        local firstCaptureID
        if not e then
            e,err=self:Create('writing',meta,true);if not e then return nil,err end
            firstCaptureID=e.id
            e.pages=L.Copy(pending);e.variantOf=s.variantOf
            for _,previous in ipairs(s.locations) do self:AddLocation(e.id,previous) end
        elseif not old then
            if sighting then
                e.sourceTitle=meta.sourceTitle;e.sourceKind=meta.sourceKind
                if e.subtype=='' then e.subtype=meta.subtype end
                firstCaptureID=e.id
            end
            e.pages[key]=p
        elseif p.personallyViewed and not old.personallyViewed and old.origin=='captured' then old.personallyViewed=true end
        if p.hasNext then e.pages[key].hasNext=true end
        if loc then self:AddLocation(e.id,loc) end
        s.locations=sessionLocations
        e.firstPage=first or e.firstPage;e.lastPage=last or e.lastPage
        self:Encounter(e,L.Now())
        s.id=e.id;s.pages=pending;s.first=first;s.last=last;self.sessions[context.sessionID]=s
        self:Changed(e)
        -- A failed optional merge never rolls back a successfully captured page.
        self:CollapseDuplicateWritings(meta)
        e=self:Get(e.id);s.id=e.id
        local notice=self.consolidationNotice
        if firstCaptureID==e.id then self:Recorded(e) end
        if locationNotice then notice=locationNotice..(notice and (' '..notice) or '') end
        return e,nil,notice
    end
    local function containsSourceText(work,raw)
        for _,page in pairs(work.pages) do
            if page.raw==raw then return true end
        end
        for _,passage in ipairs(work.passages) do
            if passage.nature=='source' and passage.raw==raw then return true end
        end
        return false
    end
    function j:HasWritingText(raw)
        for _,entry in pairs(self.entries) do
            if entry.kind=='writing' then
                if containsSourceText(entry,raw) then return true end
                for _,report in ipairs(entry.reports) do
                    if containsSourceText(report,raw) then return true end
                end
            end
        end
        return false
    end
    function j:CopyMail(subject,sender,raw)
        if not rawText(raw,L.MAX_PAGE_BYTES) then return nil,Tr("This letter has no readable text or exceeds the page limit.") end
        if self:HasWritingText(raw) then return nil,L.MAIL_DUPLICATE end
        if not L.Public(subject) or not L.Public(sender) then return nil,Tr("The mail header is unavailable.") end
        subject=subject and L.Safe(subject) or ''
        sender=sender and L.Safe(sender) or ''
        local context={sessionID='mail',title=subject:find('%S') and subject or 'Untitled mail',sourceTitle=subject,
            sourceKind='mail',subtype='Mail',source=sender~='' and sender or 'Mail',locale=L.Read(GetLocale)}
        local entry,err=self:CapturePage(context,{number=1,first=true,last=true,raw=raw,sender=sender,personallyViewed=true})
        self:EndCapture(context.sessionID)
        return entry,err
    end
    function j:SearchText(e)
        local cached=self.cache[e.id];if cached then return cached end
        local out={e.title,e.sourceTitle,e.sourceName,e.subtype,e.description,e.notes,e.theory,e.nextStep,e.subtype and ns.Tr(e.subtype)}
        local function translation(p)
            local t=p.translation;if not t then return end
            out[#out+1]=L.TranslationLabel(t);out[#out+1]=t.sourceTitle;out[#out+1]=L.Plain(t.sourceRaw)
        end
        for _,tag in ipairs(e.tags) do out[#out+1]=tag end
        for _,p in pairs(e.pages) do out[#out+1]=L.Plain(p.raw);out[#out+1]=p.source;out[#out+1]=p.sourceTitle;out[#out+1]=p.claimedObserver end
        for _,p in ipairs(e.passages) do out[#out+1]=L.Plain(p.raw);out[#out+1]=p.source;out[#out+1]=p.speaker;out[#out+1]=p.sender;out[#out+1]=p.claimedObserver;translation(p) end
        for _,p in ipairs(e.locations) do out[#out+1]=p.zone;out[#out+1]=p.subzone;out[#out+1]=p.note end
        for _,p in ipairs(e.links) do out[#out+1]=p.label;out[#out+1]=p.explanation end
        for _,r in ipairs(e.reports or {}) do
            out[#out+1]=r.title;out[#out+1]=r.sourceTitle;out[#out+1]=r.sender;out[#out+1]=r.originalSource;out[#out+1]=r.receivedFrom or ''
            for _,p in ipairs(r.pages) do out[#out+1]=L.Plain(p.raw);out[#out+1]=p.source end
            for _,p in ipairs(r.passages) do out[#out+1]=L.Plain(p.raw);out[#out+1]=p.source;translation(p) end
            for _,p in ipairs(r.locations) do out[#out+1]=p.zone;out[#out+1]=p.subzone;out[#out+1]=p.label end
            for _,p in ipairs(r.references) do out[#out+1]=p.label;out[#out+1]=p.explanation end
            for _,v in pairs(r.annotations) do if type(v)=='string' then out[#out+1]=v elseif type(v)=='table' then for _,tag in ipairs(v) do out[#out+1]=tag end end end
        end
        cached=table.concat(out,'\n'):lower();self.cache[e.id]=cached;return cached
    end
    function j:List(filters)
        filters=type(filters)=='table' and filters or {};local out={}
        local query=type(filters.query)=='string' and filters.query:lower() or ''
        for _,e in pairs(self.entries) do
            local match=(not filters.kind or filters.kind=='' or filters.kind=='all' or e.kind==(aliases[filters.kind] or filters.kind))
                and (filters.revisit==nil or e.revisit==filters.revisit)
                and (not filters.status or filters.status=='' or e.status==filters.status)
                and (query=='' or self:SearchText(e):find(query,1,true))
            if match and filters.zone and filters.zone~='' then
                match=false;for _,p in ipairs(e.locations) do if p.zone==filters.zone or p.mapID==filters.zone then match=true;break end end
                for _,r in ipairs(e.reports or {}) do for _,p in ipairs(r.locations) do if p.zone==filters.zone or p.mapID==filters.zone then match=true;break end end end
            end
            if match and filters.origin and filters.origin~='' and filters.origin~='all' then
                local origin=filters.origin;match=false
                for _,rows in ipairs({e.pages,e.passages,e.locations}) do for _,p in pairs(rows) do if p.origin==origin then match=true;break end end end
                if origin==e.origin then match=true end
                if origin=='reported' and #(e.reports or {})>0 then match=true end
            end
            if match and filters.completeness and filters.completeness~='' and filters.completeness~='all' then match=e.kind=='writing' and self:WritingSummary(e).status==filters.completeness end
            if match then out[#out+1]=e end
        end
        table.sort(out,function(a,b)
            local key=filters.sort=='newest' and 'created' or filters.sort=='updated' and 'updated'
            if key and a[key]~=b[key] then return a[key]>b[key] end
            if a.title:lower()~=b.title:lower() then return a.title:lower()<b.title:lower() end
            return a.id<b.id
        end)
        return out
    end
    -- Group historical partial captures at load and after successful capture.
    -- An ambiguous group with conflicting text/boundaries is never combined.
    function j:CollapseDuplicateWritings(meta)
        if self.readOnly then return end
        self.consolidationNotice=nil
        local groups={}
        local rows=self:List({kind='writing'})
        for _,e in ipairs(rows) do
            local parts={};local eligible=e.origin=='captured' and next(e.pages)~=nil
            local function part(v) v=tostring(v or '');parts[#parts+1]=#v..':'..v end
            for _,key in ipairs({'sourceTitle','sourceKind','identity','locale'}) do
                part(e[key]);if meta and e[key]~=meta[key] then eligible=false end
            end
            for n,page in pairs(e.pages) do if type(n)~='number' or page.origin~='captured' then eligible=false end end
            if eligible then
                local signature=table.concat(parts);local group=groups[signature]
                if not group then
                    local probe=L.EntryCandidate(e);probe.pages={};group={probe=probe,rows={}};groups[signature]=group
                elseif not compatible(e,group.probe) then group.conflict=true end
                for n,p in pairs(e.pages) do group.probe.pages[n]=p end
                group.probe.firstPage=group.probe.firstPage or e.firstPage;group.probe.lastPage=group.probe.lastPage or e.lastPage
                group.rows[#group.rows+1]=e
            end
        end
        for _,group in pairs(groups) do if not group.conflict and #group.rows>1 then
            table.sort(group.rows,function(a,b)
                if (a.id==self.state.selected)~=(b.id==self.state.selected) then return a.id==self.state.selected end
                if a.created~=b.created then return a.created<b.created end
                return a.id<b.id
            end)
            local target=group.rows[1]
            for i=2,#group.rows do
                local ok,result,reason=pcall(mergeWriting,group.rows[i],target)
                if not ok or not result then self.consolidationNotice=string.format(Tr('Duplicate writings kept separate: %s'),reason or Tr('The complete merge could not be validated; original records were preserved.')) end
            end
        end end
    end
    j:CollapseDuplicateWritings()
    return j
end
