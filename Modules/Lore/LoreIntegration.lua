local _,ns=...
local Tr=ns.Tr
local L=ns.Lore
local titles={bestiary=Tr("Bestiary"),gathering=Tr("Gatherer's Compendium"),atlas=Tr("Traveller’s Atlas"),
    angling=Tr("Angler’s Almanac"),merchants=Tr("Merchant’s Ledger"),treasure=Tr("Treasure Journal")}
local function stamp(e)
    if type(e.reference)=='string' then return e.reference end
    local time=e.created or e.firstSeen or e.firstEncounter or e.first
    if type(time)=='number' then return tostring(time) end
    local name=tostring(e.name or e.title or '')
    local hash=0;for i=1,#name do hash=(hash*31+name:byte(i))%2147483647 end
    return tostring(hash)
end
-- Enumerate only active, already-known records. No discoveries are synthesized,
-- no source database is changed, and foreign report references use labels only.
function ns.RegisterLoreReferences(controller,shell,sources)
    for section,source in pairs(sources or {}) do if type(source)=='table' then
        local id,owner=section,source
        local journal=owner.journal or owner
        local function records()
            local all={}
            if id=='angling' then
                for _,bucket in ipairs({'waters','spots','pools','items'}) do for key,e in pairs(journal.db and journal.db[bucket] or {}) do
                    if type(e)=='table' and not e.removed then all[key]=e end
                end end
            else
                local known=id=='atlas' and journal.records or id=='merchants' and journal.db and journal.db.contacts
                    or id=='treasure' and journal.kinds or journal.entries or {}
                for key,e in pairs(known) do if type(e)=='table' and not e.removed then all[key]=e end end
            end
            return all
        end
        local function ref(key,e)
            local scope=id=='angling' and journal.db and journal.db.origin or ''
            local identity=(id=='atlas' or id=='merchants' or id=='treasure' or id=='gathering') and e.reference
                or id=='angling' and type(e.origin)=='table' and e.origin.key
            return {key=identity or tostring(key)..'@'..scope..':'..stamp(e),name=tostring(e.name or e.title or (journal.GetCreatureName and journal:GetCreatureName(key)) or key)}
        end
        local function find(key,link)
            if ns.InitializationBlocked or type(key)~='string' then return end
            if (id=='gathering' or id=='angling') and journal.Reference then
                local e=journal:Reference(key)
                if e then return e.id,e end
                return
            end
            if id=='atlas' and ns.ResolveAtlasLoreReference and journal.saved then
                return ns.ResolveAtlasLoreReference(journal,key,link and link.atlasOwner)
            end
            if id=='atlas' and journal.saved and journal.saved.loreAliases then
                key=journal.saved.loreAliases[key] or key
            elseif (id=='merchants' and journal.Reference) or id=='treasure' then
                local reference=key:match('^.-@:(.+)$') or key
                local e=journal.Reference and journal:Reference(reference);if e then return e.id,e end
                -- A known record can predate its lookup index. Require its full
                -- durable reference; a matching local ID is never a fallback.
                for recordID,known in pairs(records()) do
                    if known.reference==reference then return recordID,known end
                end
                return
            end
            local foundID,found
            for recordID,e in pairs(records()) do
                local matches=ref(recordID,e).key==key
                if id=='gathering' then
                    matches=e.reference==key or (e.referenceAliases or {})[key] or (e.legacyReferences or {})[key]
                elseif id=='angling' then
                    matches=matches or (e.loreAliases or {})[key]
                    for _,alias in ipairs(type(e.origin)=='table' and e.origin.legacyKeys or {}) do if alias==key then matches=true end end
                end
                if matches then
                    if found then return end -- Duplicate ownership is unavailable.
                    foundID,found=recordID,e
                end
            end
            return foundID,found
        end
        controller.references:Register(id,{title=titles[id] or id,list=function()
            local rows={};for key,e in pairs(records()) do rows[#rows+1]=ref(key,e) end;return rows
        end,resolve=function(key,link) local recordID,e=find(key,link);if e then return ref(recordID,e) end end,
        open=function(key,link)
            local recordID,e=find(key,link);if not e then return false,Tr("The linked record is no longer available.") end
            if id=='bestiary' then return shell:ShowSection(id,{creatureID=recordID}) end
            if type(owner.Select)=='function' then shell:ShowSection(id);owner:Select(recordID);return true end
            if type(owner.OpenEntry)=='function' then return owner:OpenEntry(recordID) end
            return false,string.format(Tr("%s: %s. Select this known entry in its journal; direct entry navigation is unavailable."),titles[id] or id,ref(recordID,e).name)
        end})
    end end
end
function ns.InitializeLore(shell,settings,sources)
    if ns.InitializationBlocked then return end
    if ForeverFieldbookLoreDB==nil then ForeverFieldbookLoreDB={} end
    ns.LoreSettings.Initialize(settings or ForeverFieldbookDB or {})
    local store=ForeverFieldbookLoreDB
    if ns.SelectSectionStorage then store=ns.SelectSectionStorage("lore",store) end
    local journal=ns.CreateLoreJournal(store)
    local eventJournal=sources and sources.bestiary
    local kindNames={writing="Writing",landmark="Landmark",person="Person",mystery="Mystery"}
    journal.onRecorded=function(entry)
        local title=entry.title:gsub("[\r\n]+"," ")
        local automatic=L.IsAutomatic(entry)
        local kindName=L.IsMail(entry) and "Mail" or kindNames[entry.kind] or "Lore"
        local sectionTitle=shell.sections.lore.definition.title
        local message,recorded=ns.EventText("|cffffd100[Recorded]|r |cff80d0ff%s:|r |cffffffff%s|r |cff999999(%s)|r",
            {tr=sectionTitle,text=sectionTitle},L.AutomaticLabel(title,automatic),{tr=kindName,text=kindName})
        if eventJournal and eventJournal.RecordEvent then
            eventJournal:RecordEvent(message,{kind="lore-recorded",loreID=entry.id,loreKind=entry.kind,origin=entry.origin,automatic=automatic},recorded)
        end
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffAFB:|r "..message) end
    end
    local tracking=ns.CreateLoreTracking(journal,ns.LoreSettings.db)
    if ns.CreateLoreTooltips then tracking.tooltips=ns.CreateLoreTooltips(journal,ns.LoreSettings.db) end
    ns.LoreSettings.tracking=tracking
    local controller=ns.CreateLoreBook(journal,tracking,shell)
    if ns.InitializeLoreMail then ns.LoreSettings.refreshMail=ns.InitializeLoreMail(journal,ns.LoreSettings.db) end
    ns.RegisterLoreReferences(controller,shell,sources)
    return controller
end
