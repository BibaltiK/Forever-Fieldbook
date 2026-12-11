local _,ns=...

-- Startup for the Bestiary: backup recovery, supported-data checks, journal
-- creation, shell and module wiring. State lives in ns.BestiaryState so every
-- closure, including the dispatcher, reads the current value after a restore hold.
local ST=ns.BestiaryState or {}
ns.BestiaryState=ST
ST.wipeDeadline=0
ST.afterWipeHold=false

local B={}
ns.BestiaryStartup=B
local say, announceBestiary, watchedEnemy, bestiaryPaused, storeObserved, addTooltip, addSpellIDTooltip
function B.Configure(d)
    say,announceBestiary,watchedEnemy=d.say,d.announceBestiary,d.watchedEnemy
    bestiaryPaused,storeObserved=d.bestiaryPaused,d.storeObserved
    addTooltip,addSpellIDTooltip=d.addTooltip,d.addSpellIDTooltip
end

local S=ns.Secrets
local public, publicString, positiveID = S.Public, S.String, S.PositiveID
local readTrue, valueState, publicTable = S.ReadTrue, S.ValueState, S.Table

-- The observer also supports running without the optional journal module.
local applySpellIDTooltipPreference = ns.ApplySpellIDTooltipPreference or function(settings)
    if type(settings.showSpellIDs) ~= "boolean" then settings.showSpellIDs = true end
    settings.spellIDTooltipInitialized = nil
    if type(GetCVarBool) == "function" then
        local ok, enabled = pcall(GetCVarBool, "tooltipShowAuraSpellIDs")
        if ok and enabled == (settings.showTooltips ~= false and settings.showSpellIDs) then return end
    end
    if type(SetCVar) == "function" then
        pcall(SetCVar, "tooltipShowAuraSpellIDs", (settings.showTooltips ~= false and settings.showSpellIDs) and "1" or "0")
    end
end

-- This preflight must precede every initializer: Tracking allocates import keys,
-- and journal/UI setup can normalize saved data even before the first event.
-- A missing marker is not evidence of a supported legacy format.
local function supportedRoot(value)
    local function plain(v) return public(v) and type(v)=="table" and not getmetatable(v) end
    if not plain(value) or not public(value.version) or value.version~=1 then return false end
    if value.accountTrackingKey~=nil and not positiveID(value.accountTrackingKey) then return false end
    if value.accountWideTracking~=nil and type(value.accountWideTracking)~="boolean" then return false end
    if not ns.ValidTrackingSections(value.accountTrackingSections) or not ns.ValidTrackingSections(value.accountTrackingSectionsActive) then return false end
    for _,key in ipairs({"bestiary","eventLog","combatLog","combatLogMeterSessions","bestiaryBackups","spellIDWindowBlacklist","soulShards"}) do
        if value[key]~=nil and not plain(value[key]) then return false end
    end
    if value.combatLog and ns.BestiaryCombatLog and not ns.BestiaryCombatLog:IsValidHistory(value.combatLog) then return false end
    for sessionID, seen in pairs(value.combatLogMeterSessions or {}) do
        if not positiveID(sessionID) or not plain(seen) then return false end
        for key, marked in pairs(seen) do
            if type(key) ~= "string" or not key:match("^%d+:%d+$") or marked ~= true then return false end
        end
    end
    local bestiary=value.bestiary
    if bestiary then
        for _,key in ipairs({"creatures","entries","points","recentKills","sharing","sharingCharacters","zoneTerritories"}) do
            if bestiary[key]~=nil and not plain(bestiary[key]) then return false end
        end
        for id,creature in pairs(bestiary.creatures or {}) do
            if not positiveID(id) or not plain(creature) or not plain(creature.spells)
                or (creature.names~=nil and not plain(creature.names)) then return false end
        end
        for id,entry in pairs(bestiary.entries or {}) do
            if not positiveID(id) or not plain(entry) then return false end
        end
    end
    return true
end

-- Account settings are also written when account journal tracking is off.
-- Missing version is a supported legacy partial root (for shared UI settings).
local function supportedAccount(value)
    if value==nil then return true end
    local function plain(v) return public(v) and type(v)=="table" and not getmetatable(v) end
    if not plain(value) or (value.version~=nil and (not public(value.version) or value.version~=1)) then return false end
    if value.nextCharacter~=nil and (not public(value.nextCharacter) or type(value.nextCharacter)~="number"
        or value.nextCharacter<0 or value.nextCharacter>2147483647 or value.nextCharacter~=math.floor(value.nextCharacter)) then return false end
    for _,key in ipairs({"sections","sectionImports","importedCharacters","atlasReferenceMaps","atlasReferenceIssues",
        "atlasReferenceRepairs","anglingIdentityRepairs","bestiaryBackups"}) do
        if value[key]~=nil and not plain(value[key]) then return false end
    end
    for _,key in ipairs({"sectionImports","atlasReferenceMaps","atlasReferenceIssues"}) do
        for _,map in pairs(value[key] or {}) do if not plain(map) then return false end end
    end
    local function markers(map)
        for key,flag in pairs(map or {}) do
            if not positiveID(key) or flag~=true then return false end
        end
        return true
    end
    for _,key in ipairs({"importedCharacters","atlasReferenceRepairs","anglingIdentityRepairs"}) do
        if not markers(value[key]) then return false end
    end
    for _,map in pairs(value.sectionImports or {}) do if not markers(map) then return false end end
    for _,section in pairs(value.sections or {}) do if not plain(section) then return false end end
    return supportedRoot({version=1,bestiary=value.bestiary})
end

-- Whole-save restoration commits only in a fresh namespace, before any of the
-- ordinary schema migrations and before observers hold saved-table references.
local backupStartupChecked=false
function ns.HoldForFieldbookRestore()
    ns.InitializationBlocked=true
    local closing=ST.fieldbook
    ST.db,ST.trackingDB,ST.journal,ST.encounters=nil,nil,nil,nil
    ST.book,ST.fieldbook,ST.ledgerBook,ST.gatheringBook=nil,nil,nil,nil
    ForeverFieldbookRecordAtlasPoint=nil
    ST.wipeDeadline=0
    -- Drop writers before UI hooks run; even a failing OnHide cannot leave the
    -- main dispatcher live while a restore is awaiting reload.
    if ForeverFieldbookCreatureNotes then pcall(ForeverFieldbookCreatureNotes.Hide,ForeverFieldbookCreatureNotes) end
    if closing then pcall(closing.Hide,closing) end
end
local function initializeImpl()
    if not backupStartupChecked then
        backupStartupChecked=true
        if ns.FieldbookBackups then
            ns.FieldbookBackups.ApplyFullReset()
            local ok,err=ns.FieldbookBackups.ApplyPending()
            if not ok then
                ns.HoldForFieldbookRestore()
                say(string.format(ns.Tr("Backup recovery paused: %s Use /fieldbook backups to export or cancel the pending restore, then /reload."), ns.Atlas.Safe(err)))
                return
            end
        end
    end
    if ns.InitializationBlocked or (ForeverFieldbookDB~=nil and not supportedRoot(ForeverFieldbookDB))
        or not supportedAccount(ForeverFieldbookAccountDB) then
        -- Latch until a real /reload creates a new namespace. Independent section
        -- observers and queued captures must not retain access to earlier stores.
        ns.InitializationBlocked=true
        -- Pinned notes outlive the book. Force closure without unpinning or
        -- saving; the latch already protects retained callbacks during OnHide.
        if ForeverFieldbookCreatureNotes then ForeverFieldbookCreatureNotes:Hide() end
        if ST.fieldbook then ST.fieldbook:Hide() end
        -- Drop the main dispatcher's old references as well as any pending reset.
        -- No initializer, normalization, account import or capture setup may run.
        ST.db,ST.trackingDB,ST.journal,ST.encounters=nil,nil,nil,nil
        ST.book,ST.fieldbook,ST.ledgerBook,ST.gatheringBook=nil,nil,nil,nil
        ForeverFieldbookRecordAtlasPoint=nil
        ST.wipeDeadline=0
        say(ns.Tr("Unsupported or malformed saved data; Fieldbook is disabled for this session. Saved data was left unchanged. Use /fieldbook backups for recovery, or restore supported saved files, then /reload."))
        return
    end
    if ForeverFieldbookDB == nil then
        ForeverFieldbookDB = { version = 1, bestiary = { creatures = {}, entries = {} }, announce = false }
    end
    ST.db = ForeverFieldbookDB
    if ns.BestiaryCombatLog then ns.BestiaryCombatLog:Initialize(ST.db) end
    ST.trackingDB = ns.InitializeTracking and ns.InitializeTracking(ST.db) or ST.db
    if ns.InitializeSectionTracking then ns.InitializeSectionTracking(ST.db) end
    ST.trackingDB.bestiary = type(ST.trackingDB.bestiary) == "table" and ST.trackingDB.bestiary or {}
    ST.trackingDB.bestiary.creatures = type(ST.trackingDB.bestiary.creatures) == "table" and ST.trackingDB.bestiary.creatures or {}
    ST.trackingDB.bestiary.entries = type(ST.trackingDB.bestiary.entries) == "table" and ST.trackingDB.bestiary.entries or {}
    if type(ST.db.creatureAnnouncements) ~= "boolean" then ST.db.creatureAnnouncements = true end
    applySpellIDTooltipPreference(ST.db)
    -- Discard malformed saved entries rather than trying to infer missing data.
    for id, creature in pairs(ST.trackingDB.bestiary.creatures) do
        if not positiveID(id) or type(creature) ~= "table" or type(creature.spells) ~= "table" then
            ST.trackingDB.bestiary.creatures[id] = nil
        elseif type(creature.names) ~= "table" then
            creature.names = {}
        end
    end
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, addTooltip)
        if Enum.TooltipDataType.Spell then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, addSpellIDTooltip)
        end
    elseif GameTooltip and GameTooltip:HasScript("OnTooltipSetUnit") then
        GameTooltip:HookScript("OnTooltipSetUnit", addTooltip)
    end
    if ns.UIScale then ns.UIScale:Initialize(ST.db) end
    if ns.TextSize then ns.TextSize:Initialize() end
    if ns.CastIDs then ns.CastIDs:Initialize(ST.db) end
    if ns.CreateBestiaryJournal then ST.journal = ns.CreateBestiaryJournal(ST.db, watchedEnemy, ST.trackingDB) end
    if ST.journal then
        ST.lossOfControl = ns.BestiaryJournalSetup.Wire(ST.journal, {
            db=function() return ST.db end,
            book=function() return ST.book end,
            afterWipeHold=function() return ST.afterWipeHold end,
            paused=bestiaryPaused,
            watchedEnemy=watchedEnemy,
            say=say,
            announce=announceBestiary,
        })
    end
    if ns.SpellIDWindow then ns.SpellIDWindow:Initialize(ST.db) end
    if ST.journal and ns.InitializeSharing then ns.InitializeSharing(ST.journal) end
    if ST.journal and ns.StartBestiaryLoot then ns.StartBestiaryLoot(ST.journal) end
    if ST.journal and ns.CreateFieldbookShell then
        ST.fieldbook=ns.CreateFieldbookShell({
            getStorageScope=function(id) return ns.GetActiveStorageScope(id,ST.trackingDB.bestiary) end,
            getBrightness=function() return ST.journal:GetBackgroundBrightness() end,
            getDarkMode=function() return ST.journal:GetDarkMode() end,
        })
    end
    if ST.journal and ns.CreateBestiaryBook then ST.book = ns.CreateBestiaryBook(ST.journal,ST.fieldbook) end
    local moduleCtx=ns.CreateModuleContext(ST.db)
    if ST.fieldbook then
        moduleCtx.shell,moduleCtx.say,moduleCtx.db=ST.fieldbook,say,ST.db
        moduleCtx.getBrightness=function() return ST.journal:GetBackgroundBrightness() end
        moduleCtx.services.bestiary=ST.journal
        ns.InitializeModules(moduleCtx)
        ST.gatheringBook=moduleCtx.services.gathering
    end
    local atlasBook=moduleCtx.services.atlas
    ST.ledgerBook=moduleCtx.services.ledger
    if ns.MapBrightness then
        ns.MapBrightness:Initialize(ST.db,atlasBook and atlasBook.journal and atlasBook.journal.saved or ForeverFieldbookAtlasDB,
            ns.ActiveSectionStores and ns.ActiveSectionStores.gathering or ForeverFieldbookGatheringDB)
    end
    if ST.fieldbook and ns.RegisterFieldbookWishlistSections then ns.RegisterFieldbookWishlistSections(ST.fieldbook) end
    if ST.fieldbook and ST.fieldbook.options and ns.RegisterFieldbookSettings then
        ns.RegisterFieldbookSettings(ST.fieldbook.options)
    end
    if ST.journal and ST.journal.sharing then
        ST.journal.sharing:SetImportedCallback(function() if ST.book then ST.book:Refresh() end end)
        ST.journal.sharing:SetCostAdjustedCallback(function(tx)
            say(string.format(ns.Tr("|cffffd100[%s knowledge saved]|r %s already has this creature's basic information; its cost was waived. Charged %s knowledge."), tx.basicDiscount or 1, tx.recipient, tx.cost))
        end)
    end
    if ns.MinimapButton then ns.MinimapButton:Initialize(ST.db, ST.fieldbook or ST.book) end
    if ST.fieldbook and ns.InitializeWorldMapJournalButtons then ns.InitializeWorldMapJournalButtons(ST.journal,ST.fieldbook) end
    if ns.CreateBestiaryEncounterReader then
        ST.encounters = ns.CreateBestiaryEncounterReader(function(id, spellID, creatureName, sessionID)
            -- Historical combat records can enrich an observed creature, but
            -- cannot discover or restore an entry without a live observation.
            if not ST.journal or not ST.journal.entries[id] or ST.journal:IsFactionAffiliated(id) or not ST.journal:GetCreatureName(id) then return false end
            if ns.BestiaryCombatLog and not ST.journal.entries[id].confirmed then
                ns.BestiaryCombatLog:Encounter(creatureName, id, spellID, sessionID)
            end
            return storeObserved(id, spellID, nil, creatureName, "encounter")
        end, nil, function(retained)
            if ns.BestiaryCombatLog then ns.BestiaryCombatLog:RetainMeterSessions(retained) end
        end)
    end
    if ST.encounters and ST.db.ignoreEncounterHistory then ST.encounters:ForgetHistory() end
    if ns.RegisterSectionVisibilityListener then
        ns.RegisterSectionVisibilityListener("bestiary",function()
            if ST.journal then
                ST.journal:ClearKillEvidence()
                if ST.journal.ClearBeastLoreCapture then ST.journal:ClearBeastLoreCapture() end
            end
            if ST.encounters then ST.encounters:ForgetHistory() end
            if ns.BestiaryCombatFeed then ns.BestiaryCombatFeed:Listen() end
            if ns.SpellIDWindow then ns.SpellIDWindow:ApplySettings() end
            if ns.CastIDs then ns.CastIDs:SetEnabled(ST.db.displayCastIDs~=false) end
            if ns.AuraTooltipSnapshot then ns.AuraTooltipSnapshot:ApplySettings() end
            if ForeverFieldbookCreatureNotes then ForeverFieldbookCreatureNotes:Hide() end
        end)
    end
    if ns.ReportTrackingTransition then ns.ReportTrackingTransition(ST.db, say) end
end

local function initialize()
    local ok,err=pcall(initializeImpl)
    local restored=ns.FieldbookBackups and ns.FieldbookBackups.FinishStartup(ok and not ns.InitializationBlocked)
    if restored and (not ok or ns.InitializationBlocked) then
        ns.HoldForFieldbookRestore()
        say(ns.Tr("Fieldbook restore could not initialize. The original saved journals were put back unchanged. Use /fieldbook backups to cancel the pending restore or export recovery data, then /reload."))
    elseif not ok then error(err,0) end
end

B.Initialize=initialize
B.ApplySpellIDTooltipPreference=applySpellIDTooltipPreference
