local _, ns = ...
local Tr = ns.Tr

-- Bestiary settings and help content; shared page frames live in FieldbookShell.
function ns.CreateBestiaryPages(journal,shell,book)
    local ui=ns.FieldbookUI
    local label,button=ui.Label,ui.Button
    local function createBookPage(...) return shell:CreatePage(...) end
    local function showBookPage(page) shell:ShowPage(page) end
    local eventLog,eventBody=createBookPage("ForeverFieldbookEventLog",Tr("Event log"),65)
    book.eventLog=eventLog
    local eventPage=0
    local eventText=label(eventBody,"",30,0,530,"GameFontHighlightSmall")
    local eventStatus=label(eventLog,"",255,-722,300,"GameFontHighlightSmall")
    local newer,older
    local legacySectionLabels={
        ["atlas-recorded"]={section="atlas",prefix="Atlas recorded: "},
        ["lore-recorded"]={section="lore",prefix="Lore recorded: "},
    }
    local function refreshEventLog()
        local log=journal:GetEventLog()
        local entries=log.entries
        eventPage=math.max(0,math.min(eventPage,math.max(0,math.ceil(#entries/50)-1)))
        local lines={}
        for index=#entries-eventPage*50,math.max(1,#entries-eventPage*50-49),-1 do
            local entry=entries[index]
            local stamp=entry.timestamp and date and date("%Y-%m-%d %H:%M:%S",entry.timestamp) or Tr("Unknown time")
            local message=ns.TrEvent(entry)
            local legacy=type(entry.details)=="table" and legacySectionLabels[entry.details.kind]
            local section=legacy and shell.sections[legacy.section]
            -- Update old section labels for display without rewriting saved events or entry names.
            if section and message:sub(1,#legacy.prefix)==legacy.prefix then
                message=string.format(Tr("%s recorded: %s"),Tr(section.definition.title),message:sub(#legacy.prefix+1))
            end
            lines[#lines+1]="|cff999999"..stamp.."|r\n"..message
        end
        eventText:SetText(#lines>0 and table.concat(lines,"\n\n") or Tr("No events recorded yet. Events are saved even when chat messages are disabled."))
        local contentHeight=math.max(1,eventText:GetStringHeight()+20)
        local height=math.max(200,math.min(767,eventLog.contentTop+contentHeight+65))
        local resized=eventLog:GetHeight()~=height
        eventLog:SetHeight(height)
        eventBody:SetHeight(contentHeight)
        local range=math.max(0,contentHeight-(height-eventLog.contentTop-65))
        eventLog.scroll:SetVerticalScroll(math.min(eventLog.scroll:GetVerticalScroll() or 0,range))
        eventLog.scroll:UpdateScrollChildRect()
        local bar=eventLog.scroll.ScrollBar
        if bar and type(bar)~="function" then bar:SetShown(range>0) end
        eventLog.scroll:EnableMouseWheel(range>0)
        if resized and eventLog:IsShown() and ns.WindowPositions then ns.WindowPositions:AvoidWindowOverlap(eventLog) end
        eventStatus:SetText(#entries>50 and string.format(Tr("%d events · Page %d / %d"),#entries,eventPage+1,math.ceil(#entries/50)) or string.format(Tr("%d events"),#entries))
        newer:SetShown(#entries>50);older:SetShown(#entries>50)
        newer:SetEnabled(eventPage>0);older:SetEnabled((eventPage+1)*50<#entries)
    end
    newer=button(eventLog,Tr("Newer"),30,-722,100,function() eventPage=eventPage-1;eventLog.scroll:SetVerticalScroll(0);refreshEventLog() end)
    older=button(eventLog,Tr("Older"),140,-722,100,function() eventPage=eventPage+1;eventLog.scroll:SetVerticalScroll(0);refreshEventLog() end)
    newer:ClearAllPoints();newer:SetPoint("BOTTOMLEFT",30,21)
    older:ClearAllPoints();older:SetPoint("BOTTOMLEFT",140,21)
    eventStatus:ClearAllPoints();eventStatus:SetPoint("BOTTOMRIGHT",-35,28)
    eventLog.text,eventLog.newer,eventLog.older=eventText,newer,older
    eventLog:SetScript("OnShow",refreshEventLog)
    journal:SetEventLogChangedCallback(function() if eventLog:IsShown() then refreshEventLog() end end)
    eventLog:Hide()
    local help,helpBody=createBookPage("ForeverFieldbookHelp",Tr("AZEROTH FIELDBOOK REWORK - HELP"),24)
    local helpInstructions=label(helpBody,Tr("|cffffd1001. Encounter|r\nBuild a creature journal by targeting or mousing over attackable NPCs. Readable names, creature types and levels are recorded automatically. Clicking a creature adds its entry even when Location is suppressed. Automatic locations require a positive range check within 40 yards and agreement among all 25 map samples within 42 yards. Where outdoor maps overlap, the live zone name must confirm your player map. A newly recorded zone announces New Location Observed once per creature. Observations in saved zones stay silent, including after reload. Location capture checks at most once per second per creature and needs about 10 yards of movement after an accepted capture. Kills count toward credit and rewards without recording locations. A skull means the level is unknown. While flying, including flight paths, target a creature or use the mouseover-open keybinding to record it; passive hovering does not count.\n\n|cffffd100Dungeons and raids|r\nIn instances such as Hall of Thanes, the game may hide creature identity, so selecting or hovering over a creature may not add it. A later readable target or mouseover observation can create the entry. Retained damage-meter records can add abilities to an existing entry, but cannot create or restore one. Use /fieldbook scan outside combat to retry ability imports; details the game still hides cannot be recorded.\n\n|cffffd1002. Record|r\nCasts with readable spell IDs are automatically confirmed with a cyan [A]; readable buffs are recorded outside combat. A matching player aura can identify the creature that caused a debuff or control effect and record its ability with [A]. Player-controlled and unidentified casters are ignored. Cast, buff and debuff rows also have portraits for manual assignment. Hover to check the captured creature; buffs identify the recipient. Portraits keep their captured creature when targets change. Unlock its entry before assigning; restricted IDs require manual entry. Change this under Options > Ability recording. The Bestiary records Flees at low health when a creature tries to flee and Calls allies when it calls for help or reinforcements, even as part of a longer emote. The “becomes enraged!” emote marks Enrages. A verified Enrage cast or buff (spell ID 8599) records both the ability and the trait. Combat Log > Live feed shows Blizzard's filtered combat messages and additional effects on you, even with the book closed and file logging off. Hover a spell for its tooltip and the targets at the time. A name-only tooltip is a possible match. Click a readable saved spell to review it in the ability editor. Other ability observations may remain pending for your review. Add missing abilities and damage observations manually; use your own measurements for damage ranges.\n\n|cffffd1003. Review|r\nSelect a creature to review abilities, defenses, behaviour and Notes. Confirm accurate abilities, reject doubtful ones or remove unwanted records. Optional Show expected immunities in Options starts off: [Type] labels are expectations, not observed or shareable immunity marks.\n\nOpen Locations and switch between Tracking: Kills and Tracking: Observations. Violet preserves historical kill positions; cyan shows where you stood during qualified nearby observations. New observations add the zone and observer position, including while locked. Hover zone names to see retained historical subzones. Approximate historical markers are not exact creature positions.\n\n|cffffd1004. Lock Entry|r\nUse Lock this entry to protect manual edits and the saved basic information; Unlock this entry resumes editing. Locked creatures stop adding casts, channels and reliably attributed buff/debuff observations to Last observed spell IDs, even when spell IDs are restricted. Buffs use the identified recipient; debuffs use the verified caster, never an unverified target. Their unpinned rows clear; pinned casts remain. Unlock to resume observations. A locked target shows a red Suppressed target hint when the window is visible. With Auto-fade enabled, the hint does not reveal an empty window. Locking does not stop kill credit or fresh automatic abilities and behaviours. Some basic facts, such as disposition and previously unknown levels, can still update. Notes remain editable.\n\nEnable all AFB tooltips in Options starts on and controls creature facts and spell IDs. Spell observation and ID feedback in chat starts off, separately from discovery announcements.\n\nConfirmed abilities can appear in creature tooltips. Use each ability's checkbox to choose which ones appear, even while locked. Hold Ctrl over a creature for available spell descriptions.\n\n|cffffd1005. Browse|r\nNarrow the index with creature-type filters, search and sorting. Index shows or hides the A-Z filters. The Next Bestiary entry and Previous Bestiary entry keybindings follow the filtered list while the Bestiary is open and no text field has focus.\n\nOptions > Data has an individual account-wide toggle for each of the seven supported journals. Uncheck a journal to use this character's separate data; changes apply after /reload. Annals always stays character-specific. Existing character journals import once into the account journals. Later changes in the two scopes stay separate.\n\n|cffffd1006. Share|r\nOutside combat, use Share to offer one creature's information to a named player using the same addon version. Select the traits to include and review the cost before Send. Received traits appear as unverified Rumours with the sender's name. Open Rumours, then use the green tick to verify a claim or x to reject it. Unlock the entry before verifying. Beast Lore is shared separately as a free, read-only client observation with sender attribution.\n\nThe book shows knowledge earned; Share shows what remains available after spending and reservations. If delivery is uncertain, knowledge stays spent. Reopen Share and use Retry for the same report without another charge, up to three times within 24 hours."),35,0,535)
    local pointsBlock=CreateFrame("Frame",nil,helpBody,"BackdropTemplate")
    pointsBlock:SetPoint("TOPLEFT",helpInstructions,"BOTTOMLEFT",0,-18)
    pointsBlock:SetWidth(535)
    pointsBlock:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12,insets={left=3,right=3,top=3,bottom=3}})
    pointsBlock:SetBackdropColor(0.12,0.08,0.03,0.35)
    pointsBlock:SetBackdropBorderColor(0.55,0.40,0.20,1)
    pointsBlock.title=label(pointsBlock,Tr("Knowledge"),14,-14,507,"GameFontNormalLarge")
    pointsBlock.title:SetTextColor(1,0.82,0.14)
    pointsBlock.awardHeading=label(pointsBlock,Tr("Earning knowledge"),14,0,507,"GameFontNormal")
    pointsBlock.awardHeading:SetTextColor(1,0.82,0.14)
    pointsBlock.awards=label(pointsBlock,Tr("+1 for first kill\n+1 for silver star (25 kills)\n+2 for gold star (50 kills)\n+3 for crown (100 kills)\n\nElite: 1.5x each award. Rare and Rare Elite: 2x, without stacking. Round each award down to a whole point.\n\nQualifying kills earn knowledge even at an unknown/skull level. Discovery, locations, levels and received reports earn none. Each milestone pays once per creature; deleting an entry does not reset its credit."),14,0,507,"GameFontHighlightSmall")
    pointsBlock.spendHeading=label(pointsBlock,Tr("Sharing knowledge"),14,0,507,"GameFontNormal")
    pointsBlock.spendHeading:SetTextColor(1,0.82,0.14)
    pointsBlock.spending=label(pointsBlock,Tr("1 knowledge for basic information; free if the recipient already knows it.\n1 knowledge per selected rumour.\n\nRemove known basics from the cost, then multiply the total by 1.5 for Elite or 2 for Rare and Rare Elite and round down. Beast Lore reports are free.\n\nSend reserves the maximum cost; acceptance spends the final cost. Declines and cancellation before spending are free. Receiving information is free.")..
        Tr("\n\nChoose Compare in the Bestiary, or right-click a friendly player's target portrait and choose Compare Bestiaries. After they accept the invitation, check what you want to send and receive. Select a creature name for its facts and price. Both players review the costs before the exchange begins."),14,0,507,"GameFontHighlightSmall")
    help.pointsBlock=pointsBlock
    local helpDetails=CreateFrame("Frame",nil,helpBody)
    helpDetails:SetPoint("TOPLEFT",pointsBlock,"BOTTOMLEFT",-35,-18)
    helpDetails:SetWidth(570)
    label(helpDetails,Tr("|cffffd100ABOUT|r"),35,0,120,"GameFontNormal")
    local about=label(helpDetails,Tr("Created by |cff40c7ebSpinkler|r\nSPECIAL THANKS to |cfff48cbaErna|r, |cffaad372Labrick|r, and |cffff7c0aRhysdogg|r for beta testing\n\nDeveloped with AI-assisted coding tools.\nDesign, direction, testing and final development decisions by the author."),35,-22,535,"GameFontHighlightSmall")
    help:SetScript("OnShow",function(self)
        local pointsHeight=14
        for i,text in ipairs({pointsBlock.title,pointsBlock.awardHeading,pointsBlock.awards,pointsBlock.spendHeading,pointsBlock.spending}) do
            if i>1 then pointsHeight=pointsHeight+((i==2 or i==4) and 16 or 8) end
            text:ClearAllPoints(); text:SetPoint("TOPLEFT",14,-pointsHeight)
            pointsHeight=pointsHeight+text:GetStringHeight()
        end
        pointsHeight=pointsHeight+14
        pointsBlock:SetHeight(pointsHeight)
        helpDetails:SetHeight(22+about:GetStringHeight())
        helpBody:SetHeight(helpInstructions:GetStringHeight()+18+pointsHeight+18+22+about:GetStringHeight()+16)
        showBookPage(self)
    end)
    help:Hide(); book.help=help
    local options,body=createBookPage("ForeverFieldbookOptions",Tr("AZEROTH FIELDBOOK REWORK - OPTIONS"),65)
    options:Hide()
    options.contentTop=80
    options.scroll:ClearAllPoints()
    options.scroll:SetPoint("TOPLEFT",0,-80)
    options.scroll:SetPoint("BOTTOMRIGHT",-32,65)
    options.activeTab="General"
    options.tabs={}
    for index,name in ipairs(shell.options.tabs) do
        options.tabs[name]=button(options,Tr(name),30+(index-1)*174,-40,164,function()
            options.activeTab=name
            options.scroll:SetVerticalScroll(0)
            options:LayoutOptions()
        end)
    end
    shell.options:BuildView(options,body)
    options:LayoutOptions()
    options:SetScript("OnShow",function(self)
        self:RefreshValues()
        self:LayoutOptions()
        showBookPage(self)
    end)
    book.options=options
    book.backupWindow=shell.options.backupWindow
    shell:SetSectionPages("bestiary",{help=help,options=options,eventLog=eventLog})
end

-- The book builds all sections for its tabs. Each Blizzard canvas builds just
-- its own sections. Both bind to the same journal, actions and refresh signals.
local function buildOptionsView(model,options,body,category)
    local journal,shell,ui=model.journal,model.shell,ns.FieldbookUI
    local sections,readers={},{}
    local current,refreshing
    function options:RefreshValues(key)
        if ns.InitializationBlocked then return end
        refreshing=true
        if key then
            if readers[key] then readers[key]() end
        else
            for _,read in pairs(readers) do read() end
        end
        refreshing=false
    end
    local function changed(key,write)
        return function(...)
            if refreshing or ns.InitializationBlocked then return end
            write(...)
            model:Refresh(key)
        end
    end
    local function place(control,x,offset)
        current.items[#current.items+1]={control=control,x=x,offset=offset}
        return control
    end
    local function label(text,x,offset,width,font)
        return place(ui.Label(body,Tr(text),x,-offset,width,font or "GameFontHighlightSmall"),x,offset)
    end
    local function description(text,offset)
        return label(text,35,offset,510)
    end
    local function button(key,text,x,offset,width,action)
        options[key]=place(ui.Button(body,Tr(text),x,-offset,width,function()
            if not ns.InitializationBlocked then action() end
        end),x,offset)
        return options[key]
    end
    local function checkRow(title,x,offset,width,onClick)
        local control=place(CreateFrame("CheckButton",nil,body,"UICheckButtonTemplate"),x,offset)
        control:SetSize(24,24)
        control.label=label(title,x+28,offset+6,width)
        control:SetScript("OnClick",onClick)
        return control
    end
    local function checkbox(key,title,x,offset,width,get,set,onRefresh)
        local control=checkRow(title,x,offset,width,changed(key,function(self) set(self:GetChecked()==true) end))
        options[key]=control
        readers[key]=function()
            local value=get()
            control:SetChecked(value)
            if onRefresh then onRefresh(value) end
        end
        return control
    end
    local function journalCheck(key,property,title,x,offset,width,onSet,onRefresh)
        local get,set=journal["Get"..property],journal["Set"..property]
        return checkbox(key,title,x,offset,width or 470,function() return get(journal) end,function(enabled)
            set(journal,enabled)
            if onSet then onSet(enabled) end
        end,onRefresh)
    end
    local function tooltip(control,title,...)
        local lines={...}
        control:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(Tr(title))
            for _,line in ipairs(lines) do GameTooltip:AddLine(Tr(line),1,1,1,true) end
            GameTooltip:Show()
        end)
        control:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    end
    local function slider(key,x,offset,low,high,step)
        local control=place(CreateFrame("Slider",nil,body,"OptionsSliderTemplate"),x,offset)
        options[key]=control
        control:SetSize(180,16)
        control:SetMinMaxValues(low,high)
        control:SetValueStep(step)
        control:SetObeyStepOnDrag(true)
        local track=control:CreateTexture(nil,"BACKGROUND")
        track:SetPoint("TOPLEFT",2,-4)
        track:SetPoint("BOTTOMRIGHT",-2,4)
        track:SetColorTexture(0.045,0.032,0.018,1)
        return control
    end
    local function section(tab,title,build)
        if category and category~=tab then return end
        current={tab=tab==model.title and "Journals" or tab,items={}}
        if #sections>0 then
            current.divider=CreateFrame("Frame",nil,body)
            current.divider:SetSize(510,1)
            ui.EntryDivider(current.divider,0,510)
        end
        sections[#sections+1]=current
        local heading=label(title,30,0,510,"GameFontNormalLarge")
        heading:SetTextColor(1,0.82,0.14)
        local font,size,flags=heading:GetFont()
        if font and type(size)=="number" then heading:SetFont(font,size-2,flags) end
        build()
    end

    section(model.title,"Fieldbook tabs",function()
        description("Show the journals you use. Hiding a tab pauses its automatic features until you show it again. Recorded data is kept. All tabs start on.",30)
        options.sectionVisibility={}
        for index,id in ipairs(shell.order) do
            local readKey="tab."..id
            local toggle=checkRow(shell.sections[id].definition.title,30,74+(index-1)*30,470,
                changed(readKey,function(self) shell:SetSectionEnabled(id,self:GetChecked()==true) end))
            options.sectionVisibility[id]=toggle
            readers[readKey]=function() toggle:SetChecked(shell:IsSectionEnabled(id)) end
            readers[readKey]()
        end
    end)

    section("General","Language",function()
        local order={"auto","enUS","deDE"}
        local names={auto="Client language",enUS="English",deDE="Deutsch"}
        button("languageChoice","Language",30,30,260,changed("language",function()
            local current,nextChoice=ns.Locale:Choice(),order[1]
            for index,choice in ipairs(order) do
                if choice==current then nextChoice=order[index%#order+1];break end
            end
            ns.Locale:Set(nextChoice)
        end))
        button("languageReload","Apply / reload",300,30,150,function() if ReloadUI then ReloadUI() end end)
        readers.language=function()
            options.languageChoice:SetText(ns.Tr("Language")..": "..ns.Tr(names[ns.Locale:Choice()]))
            options.languageReload:SetEnabled(ns.Locale:NeedsReload())
        end
        description("Client language follows the game client. Text without a translation is shown in English. The change applies after reloading the UI.",66)
    end)

    section("General","Chat notifications",function()
        journalCheck("creatureAnnouncement","CreatureAnnouncement","Chat for discoveries, treasure contents and Atlas survey milestones",30,26,460)
        journalCheck("pointAnnouncements","PointAnnouncements","Show a chat message when knowledge is earned",30,58)
        journalCheck("spellFeedback","SpellFeedback","Spell observation and ID feedback in chat",30,90,460)
        description("Events are saved in the Event log even when chat messages are off.",126)
    end)
    section("General","Appearance",function()
        journalCheck("showMinimapButton","MinimapButton","Show minimap button",30,26,190)
        journalCheck("showWorldMapBestiaryButton","WorldMapBestiaryButton","Show Bestiary button on the world map",255,26,255)
        journalCheck("showWorldMapMerchantButton","WorldMapMerchantButton","Show Merchant button on the world map",255,53,255)
        journalCheck("closeMapOnJournalOpen","CloseMapOnJournalOpen","Close map when opening a journal",255,80,255)
        label("Background brightness",58,66,170)
        local brightness=slider("backgroundBrightness",30,88,0.5,1.5,0.05)
        brightness:SetScript("OnValueChanged",changed("backgroundBrightness",function(_,value)
            journal:SetBackgroundBrightness(value)
            if shell:GetFrame() then shell:SetBackgroundBrightness(value) end
        end))
        readers.backgroundBrightness=function() brightness:SetValue(journal:GetBackgroundBrightness()) end
        journalCheck("darkMode","DarkMode","Dark Mode",255,112,230,function(enabled)
            if shell:GetFrame() then shell:SetDarkMode(enabled) end
        end)

        local scaleLabel=label("UI scale: 100%",58,126,190)
        local scale=slider("uiScale",30,148,0.5,1.5,0.05)
        local pendingScale
        local function displayScale(value)
            scaleLabel:SetText(string.format(Tr("UI scale: %d%%"),math.floor(value*100+0.5)))
            options.uiScaleDecrease:SetEnabled(value>0.5)
            options.uiScaleIncrease:SetEnabled(value<1.5)
        end
        local setScale=changed("uiScale",function(value) journal:SetUIScale(value) end)
        local function stepScale(percent)
            setScale((math.floor(journal:GetUIScale()*100+0.5)+percent)/100)
        end
        button("uiScaleDecrease","-",230,143,28,function() stepScale(-5) end)
        button("uiScaleReset","100%",264,143,65,function() setScale(1) end)
        button("uiScaleIncrease","+",335,143,28,function() stepScale(5) end)
        scale:SetScript("OnValueChanged",function(_,value)
            if refreshing or ns.InitializationBlocked then return end
            pendingScale=math.max(0.5,math.min(1.5,value))
            displayScale(pendingScale)
        end)
        scale:SetScript("OnMouseUp",function() if pendingScale then setScale(pendingScale) end end)
        scale:EnableKeyboard(false)
        scale:SetScript("OnHide",function() pendingScale=nil end)
        readers.uiScale=function()
            local value=journal:GetUIScale()
            pendingScale=nil
            scale:SetValue(value)
            displayScale(value)
        end

        local textLabel=label("Text size: Default",58,184,460)
        local textSize=slider("textSize",30,210,-3,3,1)
        textSize:EnableKeyboard(false)
        local setTextSize=changed("textSize",function(value) if ns.TextSize then ns.TextSize:Set(value) end end)
        textSize:SetScript("OnValueChanged",function(_,value) setTextSize(value) end)
        button("textSizeReset","Default",230,205,85,function() setTextSize(0) end)
        button("textSizeReload","Apply / reload",325,205,150,function() if ReloadUI then ReloadUI() end end)
        readers.textSize=function()
            local value=ns.TextSize and ns.TextSize:Get() or 0
            textSize:SetValue(value)
            textLabel:SetText(string.format(Tr("Text size: %s"),value==0 and Tr("Default") or string.format(Tr("%+d points"),value)))
            options.textSizeReload:SetEnabled(ns.TextSize and ns.TextSize:NeedsReload() or false)
        end
        description("Seven steps (-3 to +3 points). Applies after reloading the UI.",244)
        local rank=journalCheck("suppressRankInfo","SuppressRankInfo","Hide Elite, Rare and Rare Elite text in creature info bar",30,270)
        tooltip(rank,"Creature rank text","Hide Elite, Rare and Rare Elite labels from the Bestiary info bar. Portrait dragon artwork remains visible. World Boss text is always shown. On by default; applies immediately.")
        local nameColour=journalCheck("dispositionNameColour","DispositionNameColour","Show hostility through creature name colour",30,302)
        tooltip(nameColour,"Creature hostility","Hide hostility text from the info bar and colour the creature name: red for hostile, yellow for neutral and green for friendly. Unknown disposition keeps the normal gold name. On by default; applies immediately.")
    end)

    section("General","Window behavior",function()
        journalCheck("creatureNotesFollowTarget","NotesFollowTarget","Creature notes follow target selection",30,26,470,model.followNotesTarget)
        journalCheck("alwaysAnchorToMain","AlwaysAnchorToMain","Always attempt to anchor to main window",30,64)
    end)
    section("General","Sharing",function()
        local block=journalCheck("blockIncomingOffers","BlockIncomingOffers","Block incoming offers",30,26)
        tooltip(block,"Block incoming offers","Automatically decline new offers and close unaccepted offers. Reports already accepted can still finish.")
    end)
    local function windowCheck(key,title,offset)
        local control=checkbox(key,title,30,offset,470,function() return journal:GetSpellIDWindowOption(key) end,
            function(value) journal:SetSpellIDWindowOption(key,value) end)
        options[key.."Label"]=control.label
    end
    section("General","Tooltips and cast IDs",function()
        journalCheck("killCountTooltips","KillCountTooltips","Show kill count in creature tooltips",30,26,460)
        local spellIDs=journalCheck("spellIDTooltips","SpellIDTooltips","Show spell IDs on tooltips if possible",30,52,460)
        tooltip(spellIDs,"Spell IDs on tooltips","Starts on. Applies WoW's client-wide spell/aura ID tooltip preference at login and when changed here, and controls Fieldbook tooltip IDs. Your choice is saved; a Bestiary settings reset restores the default.")
        journalCheck("displayCastIDs","DisplayCastIDs","Display Cast IDs",30,78,460)
        local traits=journalCheck("behaviourTooltips","BehaviourTooltips","Show behaviour traits in creature tooltips",30,104,460)
        tooltip(traits,"Behaviour traits in creature tooltips","Show checked Behaviour traits such as Melee, Patrols and Flees at low health. Disposition and unverified Rumours are excluded. On by default.")
        local master=journalCheck("tooltips","Tooltips","Enable all AFB tooltips",30,130,460)
        tooltip(master,"AFB tooltips","On by default. Controls creature abilities, behaviours, kills, Chronicle lore hints and spell IDs. Disabling also turns off the client-wide aura spell-ID preference. Individual tooltip choices are retained.")
        windowCheck("highlightRestrictedData","Highlight restricted data in pink",160)
    end)
    section("General","Spell ID window",function()
        windowCheck("displaySpellIDWindow","Display Spell ID window",26)
        windowCheck("spellIDWindowLocked","Lock Spell ID window",54)
        windowCheck("spellIDWindowIndefinite","Display Spell IDs in the ID window indefinitely",82)
        windowCheck("displayHoveredAuraSnapshots","Retain hovered aura tooltips",110)
        windowCheck("spellIDWindowAutoFade","Auto-fade when the Spell ID window contains no data",138)
        local alphaLabel=label("Window background opacity: 35%",58,176,460)
        local opacity=slider("spellIDWindowAlpha",30,196,0,1,0.05)
        opacity:SetScript("OnValueChanged",changed("spellIDWindowAlpha",function(_,value)
            journal:SetSpellIDWindowOption("spellIDWindowAlpha",value)
        end))
        readers.spellIDWindowAlpha=function()
            local value=journal:GetSpellIDWindowOption("spellIDWindowAlpha")
            opacity:SetValue(value)
            alphaLabel:SetText(string.format(Tr("Window background opacity: %d%%"),math.floor(value*100+0.5)))
        end
        description("Each row expires two minutes after observation unless kept indefinitely. The ID window is display-only. Automatic ability recording below works independently.",234)
    end)

    section("Journals","Bestiary entry locking",function()
        local kills=place(ui.Edit(body,166,-28,45,5),166,28)
        options.autoLockKills=kills
        kills:SetNumeric(true)
        kills:SetScript("OnEditFocusLost",changed("autoLockKills",function(self)
            journal:SetAutoLockKills(self:GetText())
        end))
        readers.autoLockKills=function() kills:SetText(tostring(journal:GetAutoLockKills())) end
        local lock=journalCheck("autoLockEnabled","AutoLockEnabled","Auto-lock after",30,26,100,nil,
            function(enabled) kills:SetEnabled(enabled) end)
        label("kills without recorded changes",226,32,300)
        for _,control in ipairs({kills,lock}) do
            tooltip(control,"Auto-lock after credited kills","Choose how many kills to allow for manually recording creature information before locking suppresses its observed spell-ID rows. Changes to recorded information restart the count; pending ability offers and restricted cast hints do not. New automatically recorded information also restarts the count. Manual unlocking starts a fresh count.")
        end
        local critters=journalCheck("lockNewCritters","LockNewCritters","Lock newly encountered critters",30,58)
        tooltip(critters,"Lock newly encountered critters","Start new critter entries locked after recording their basic information. Existing entries and manual unlocks are kept. Automatic [A] records still apply; unlock for manual edits.")
    end)
    section("Journals","Ability recording",function()
        journalCheck("autoRecordBuffs","AutoRecordAbilities","Automatically record verified creature abilities",30,26)
        description("Readable casts and player Loss of Control IDs with verified NPC aura sources work in combat; buffs require both units out of combat. New records get cyan [A] and chat/Event log messages. Fresh evidence restores removed or rejected abilities even on locked entries; turn off to keep them removed.",64)
    end)
    section("Journals","Expected immunities",function()
        journalCheck("expectedImmunities","ShowExpectedImmunities","Show expected immunities",30,26)
        description("Off by default. Optional creature-type guidance, not knowledge your character has observed. Hides or shows [Type] suggestions without changing recorded immunities or saved overrides.",64)
    end)
    section("Journals","Atlas and Almanac maps",function()
        journalCheck("mapClickNavigation","MapClickNavigation","World-map click navigation",30,26)
        description("Left-click a zone to enter it; right-click to view its parent map. Scroll-wheel zoom and marker actions remain available.",62)
    end)
    section("Journals","Lorekeeper's Chronicle",function()
        local function loreCheck(key,title,offset)
            return checkbox(key,title,30,offset,470,function() return ns.LoreSettings and ns.LoreSettings.Get(key) end,
                function(value) if ns.LoreSettings then ns.LoreSettings.Set(key,value) end end)
        end
        loreCheck("autoArchiveLore","Automatically archive readable lore",26)
        loreCheck("loreOnlyOpenedPages","Only archive pages I open",60)
        local mail=loreCheck("autoRecordMail","Automatically record mail I open",94)
        tooltip(mail,"Automatically record mail","Copy each letter you open to Lorekeeper's Chronicle. You can also use Copy beside Reply.")
        description("The first two options start on. Only displayed pages are archived by default. Disable the second option to archive the whole accessible book where supported. The original reader may turn pages. Keep the interaction open until archiving finishes. Automatically retrieved pages are labelled separately. Disabling capture or enabling the restriction stops automatic work and keeps stored text. Manual capture and transcription remain available. Mail recording starts off.",132)
    end)
    section("Journals","Traveller's Atlas",function()
        checkbox("legacySubzones","Legacy Fill",30,30,470,
            function() return ns.AtlasOptions and ns.AtlasOptions.GetLegacy() or false end,
            function(value) if ns.AtlasOptions then ns.AtlasOptions.SetLegacy(value) end end,
            function() options.legacySubzones:SetEnabled(ns.AtlasOptions and ns.AtlasOptions.Writable() or false) end)
        description("Uses less CPU to calculate simpler convex outlines, at the expense of sub-zone detail. Off uses traced fill. Applies to Atlas and the world map.",68)
    end)
    section("Journals","Adventurer's Annals",function()
        button("rebuildTimelineData","Rebuild timeline data",30,30,230,function()
            if ns.AnnalsController then ns.AnnalsController:RebuildTimelineData() end
        end)
        description("Rebuild the current timeline and journey view from recorded history. New events appear automatically; this preserves your filters, timeline page and playback position.",70)
        button("annalsReloadReminder","Reload reminder: 60 minutes",30,150,260,changed("annalsReloadReminder",function()
            local controller=ns.AnnalsController
            if controller then
                local nextValue={[0]=30,[30]=45,[45]=60,[60]=90,[90]=0}
                controller.tracking:SetReloadReminderMinutes(nextValue[controller.tracking:GetReloadReminderMinutes()])
            end
        end))
        readers.annalsReloadReminder=function()
            local controller=ns.AnnalsController
            local minutes=controller and controller.tracking:GetReloadReminderMinutes() or 60
            options.annalsReloadReminder:SetText(string.format(Tr("Reload reminder: %s"),minutes==0 and Tr("Off") or string.format(Tr("%d minutes"),minutes)))
        end
        description("Click to cycle Off, 30, 45, 60 or 90 minutes (default: 60). New Annals data triggers reminders after combat. Reloading or logging out normally saves all addon data to disk, including every Fieldbook journal.",190)
        local popup=checkbox("annalsReloadPopup","Show a popup for reload-to-save reminders",30,290,460,function()
            local controller=ns.AnnalsController
            return controller and controller.journal.db.settings.reloadReminderPopup==true or false
        end,function(enabled)
            local controller=ns.AnnalsController
            if controller then controller.journal.db.settings.reloadReminderPopup=enabled end
        end)
        tooltip(popup,"Save addon data to disk","Reloading commits all addon data to SavedVariables files, including every Fieldbook journal and settings. This helps protect recent data from a game crash or network outage. Normal logout also saves it. Data since the last save may otherwise be lost.",
            "Adds Reload now and Remind me later buttons. Remind me later snoozes for 10 minutes. Uses the reminder interval above; Off disables all reminders. Popups wait until combat ends.")
    end)

    section("Data","Account-wide journals",function()
        description("Choose which journals this character shares with your account. Checked means account-wide; unchecked means character-specific.",30)
        options.trackingSections={}
        for index,entry in ipairs(ns.TrackingSections) do
            local key,title=entry[1],entry[2]
            local offset=84+(index-1)*34
            local row=checkRow(title,30,offset,280,changed("storage",function(self)
                journal:SetAccountWideTracking(self:GetChecked()==true,key)
            end))
            row.status=label("",350,offset+6,185)
            options.trackingSections[key]=row
        end
        options.trackingReload=description("",330)
        description("Adventurer's Annals always stays character-specific. Each character journal imports once when enabled. Account and character journals then remain separate: disabling does not copy account data back, and re-enabling does not import later character-only changes.",360)
        readers.storage=function()
            for key,row in pairs(options.trackingSections) do
                local account=journal:GetAccountWideTracking(key)
                row:SetChecked(account)
                local scope
                if journal:IsTrackingChangePending(key) then scope=Tr("Pending reload")
                elseif key=="bestiary" then scope=journal:IsAccountWideTrackingActive() and Tr("Account-wide") or Tr("Character-specific")
                elseif ns.GetActiveStorageScope then scope=ns.GetActiveStorageScope(key) end
                row.status:SetText(scope or (account and Tr("Account-wide") or Tr("Character-specific")))
            end
            options.trackingReload:SetText(journal:IsTrackingChangePending() and Tr("Changes apply after /reload.") or Tr("Changes apply after reloading the UI."))
        end
        function options:RefreshStorageScope() self:RefreshValues("storage") end
    end)
    if ns.LoreverImport then
        section("Data","Lorever import",function()
            description("Imports this character's Lorever archive into Lorekeeper's Chronicle: writings, people, landmarks and found places. It goes into the Chronicle storage chosen above, account-wide or this character's. Preview writes nothing; a repeated import adds only what is missing. Enable Lorever once and log in so its data is loaded.",30)
            button("loreverPreview","Preview import",30,118,180,function() options.showLoreverResult(ns.LoreverImport.Run(false)) end)
            button("loreverImport","Import Lorever",222,118,180,function()
                if StaticPopup_Show then StaticPopup_Show("AZEROTHFIELDBOOK_LOREVER_IMPORT") end
            end)
            local result=description("",160)
            function options.showLoreverResult(lines) result:SetText(table.concat(lines,"\n")) end
            ns.LoreverImport.onResult=options.showLoreverResult
        end)
    end
    if ns.DiaryImport then
        section("Data","WoW Forever Diary",function()
            description("Imports this character's WoW Forever Diary herbs, fish, landmarks, traders and creatures into the Gatherer's Compendium, Angler's Almanac, Traveller's Atlas, Merchant's Ledger and Bestiary. Imported Bestiary kills count in the totals but earn no points. Each storage imports once. Enable WoW Forever Diary once, log in, then /reload before importing.",30)
            button("diaryPreview","Preview import",30,118,180,function() options.showDiaryResult(ns.DiaryImport.RunAll(false)) end)
            button("diaryImport","Import diary",222,118,180,function()
                if StaticPopup_Show then StaticPopup_Show("AZEROTHFIELDBOOK_DIARY_IMPORT") end
            end)
            local result=description("",160)
            function options.showDiaryResult(lines) result:SetText(table.concat(lines,"\n")) end
            ns.DiaryImport.onResult=options.showDiaryResult
        end)
    end
    -- Backup windows opened from a Blizzard canvas share its strata so the
    -- player can interact with them above Settings.
    local function windowStrata()
        if category then return options:GetFrameStrata() end
    end
    if ns.OpenFieldbookBackups then
        section("Data","Whole-Fieldbook backup and recovery",function()
            description("Protect all eight journals, including private notes, the account journals and this character's Annals. Export a copy outside the game. Reports are not backups.",34)
            button("fieldbookBackups","Fieldbook backups",30,90,200,function() ns.OpenFieldbookBackups(windowStrata()) end)
            description("Also available with /fieldbook backups, even if normal startup is blocked.",128)
        end)
    end
    if ns.FieldbookBackups and ns.FieldbookBackups.StageFullReset then
        section("Data","Reset entire Fieldbook",function()
            description("Deletes all account journals, this character's journals and settings, and saved backups. Other characters' separate saves are not accessible and may import again when those characters log in. Two confirmations are required; the UI then reloads.",34)
            button("fullReset","Reset entire Fieldbook",30,118,230,function()
                if StaticPopup_Show then StaticPopup_Show("AZEROTHFIELDBOOK_FULL_RESET_REVIEW") end
            end)
        end)
    end
    section("Data","Bestiary backup and reset",function()
        button("resetBestiary","Reset Bestiary",30,34,160,function()
            if StaticPopup_Show then StaticPopup_Show("AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM") end
        end)
        if model.backupWindow then
            button("backupButton","Backup Bestiary",208,34,160,function() model.backupWindow:Open(true,windowStrata()) end)
            button("restoreButton","Restore Bestiary",378,34,160,function() model.backupWindow:Open(false,windowStrata()) end)
        end
    end)

    function options:LayoutOptions()
        local top,count=0,0
        for _,group in ipairs(sections) do
            local visible=category~=nil or group.tab==self.activeTab
            if group.divider then group.divider:SetShown(visible and count>0) end
            if visible and count>0 then
                group.divider:ClearAllPoints()
                group.divider:SetPoint("TOPLEFT",30,-top-18)
                top=top+37
            end
            local bottom=0
            for _,item in ipairs(group.items) do
                local control=item.control
                control:SetShown(visible)
                if visible then
                    control:ClearAllPoints()
                    control:SetPoint("TOPLEFT",body,"TOPLEFT",item.x,-top-item.offset)
                    local height=control:GetHeight() or 0
                    if control.GetStringHeight then height=math.max(height,control:GetStringHeight() or 0) end
                    bottom=math.max(bottom,item.offset+height)
                end
            end
            if visible then
                top=top+bottom
                count=count+1
            end
        end
        body:SetHeight(top+18)
        if self.tabs then
            for name,tab in pairs(self.tabs) do tab:SetEnabled(name~=self.activeTab) end
        end
        self.scroll:UpdateScrollChildRect()
        self.scroll:RefreshScrollBar()
    end
    model.views[#model.views+1]=options
end

function ns.CreateFieldbookOptions(journal,shell,callbacks)
    local model={
        title="Forever Fieldbook",tabs={"General","Journals","Data"},
        journal=journal,shell=shell,views={},BuildView=buildOptionsView,
        followNotesTarget=callbacks.followNotesTarget,
    }
    function model:Refresh(key)
        for _,view in ipairs(self.views) do view:RefreshValues(key) end
    end
    if ns.CreateBackupWindow and journal.CreateBackup then
        model.backupWindow=ns.CreateBackupWindow(journal,{
            page=function(...) return shell:CreatePage(...) end,
            label=ns.FieldbookUI.Label,button=ns.FieldbookUI.Button,
        },callbacks.onRestored)
    end
    if type(StaticPopupDialogs) == "table" then
        StaticPopupDialogs.AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM = {
            text = string.format(Tr("Reset the %s Forever Fieldbook Bestiary? This deletes its creature entries, notes, abilities, damage records and sharing knowledge/history, plus this character's settings. Saved backups and the Event log are kept."),Tr(journal:IsAccountWideTrackingActive() and "account-wide" or "character")),
            button1 = YES, button2 = NO,
            OnAccept = function()
                if ns.InitializationBlocked then return end
                journal:ResetDatabase()
                if shell:GetFrame() then
                    shell:SetDarkMode(journal:GetDarkMode())
                    shell:SetBackgroundBrightness(journal:GetBackgroundBrightness())
                end
                callbacks.onReset()
                model:Refresh()
            end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        StaticPopupDialogs.AZEROTHFIELDBOOK_DIARY_IMPORT = {
            text = Tr("Import this character's WoW Forever Diary herbs and fish now? Each storage imports them once; nothing is removed."),
            button1 = YES, button2 = NO,
            OnAccept = function()
                if ns.InitializationBlocked or not ns.DiaryImport then return end
                local lines = ns.DiaryImport.RunAll(true)
                if ns.DiaryImport.onResult then ns.DiaryImport.onResult(lines) end
            end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        StaticPopupDialogs.AZEROTHFIELDBOOK_LOREVER_IMPORT = {
            text = Tr("Import this character's Lorever archive into the Chronicle now? Existing entries are merged and nothing is removed. Lorever's data stays unchanged."),
            button1 = YES, button2 = NO,
            OnAccept = function()
                if ns.InitializationBlocked or not ns.LoreverImport then return end
                local lines = ns.LoreverImport.Run(true)
                if ns.LoreverImport.onResult then ns.LoreverImport.onResult(lines) end
            end,
            timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        }
        if ns.FieldbookBackups and ns.FieldbookBackups.StageFullReset then
            StaticPopupDialogs.AZEROTHFIELDBOOK_FULL_RESET_REVIEW={
                text=Tr("Reset the entire Fieldbook? This deletes all account-wide journals, this character's journals and settings, and saved backups. Other characters' separate saves remain. Continue to the final confirmation?"),
                button1=Tr("Continue"),button2=NO,
                OnAccept=function()
                    if not ns.InitializationBlocked then StaticPopup_Show("AZEROTHFIELDBOOK_FULL_RESET_CONFIRM") end
                end,
                timeout=0,whileDead=true,hideOnEscape=true,preferredIndex=3,
            }
            StaticPopupDialogs.AZEROTHFIELDBOOK_FULL_RESET_CONFIRM={
                text=Tr("Final confirmation: permanently delete all accessible Fieldbook data, including saved backups, and reload now? This cannot be undone. Other characters' retained journals may import again when they log in."),
                button1=Tr("Delete and reload"),button2=NO,
                OnAccept=function()
                    if not ns.InitializationBlocked then ns.FieldbookBackups.StageFullReset() end
                end,
                timeout=0,whileDead=true,hideOnEscape=true,preferredIndex=3,
            }
        end
    end
    return model
end
