local _,ns=...
local Tr=ns.Tr
local A,U=ns.Annals,ns.AtlasUI
local PAGE_SIZE=8
local HELP=Tr("Your character writes this history automatically: quest acceptance, removal and confirmed turn-in, plus deaths, flight departures, Hearthstone/teleport casts, cross-continent crossings, battleground transfers, dungeon/raid visits and lightweight links to Fieldbook discoveries. Existing quests are not backfilled. Removed does not always mean abandoned.\n\nJourney Trail is a separate approximate route. Uncheck Record Journey and choose Yes to stop future breadcrumbs; No keeps recording. Re-enabling is immediate; events and their locations remain. No history is erased. While Annals is open, changed recorded trail data updates Journey at most once per second without rebuilding the event list or storage estimate. Idle frames do no trail redraws. Balanced recording checks every two seconds but keeps ordinary points roughly 15–60 seconds apart while moving; stationary players add no periodic points. Events, confirmed stops and segment endpoints are exceptions. Stop arrival/departure times are retained without periodic idle samples. Loading and missing positions leave gaps. Successful Hearthstone, Astral Recall, Classic capital teleports and Moonglade casts record departures. Loading transitions record arrivals, battleground entry/exit and cross-continent travel with separate icons. Ship icons indicate observed continent crossings, not a confirmed vessel. Real logins and normal logouts are recorded with separate icons and filters. Logout is confirmed on the next real login; UI reloads create neither event. A red X marks possible missing history when two logins lack an intervening logout or recorded levels increase without the corresponding level-up events. Its timestamp is the later observation. A quiet interval alone supplies no evidence of missing play. Login/reload do not invent journeys. Ordinary same-continent loading does not create travel events. Dungeon, raid and scenario visits record entry/exit and hold the arrow at the last observed outdoor entrance while inside, including across reloads. Interior events remain in the timeline but do not move the outdoor arrow or create route lines. Exits and hearths out jump to the observed outdoor arrival. If the entrance was not observed, its position remains unknown. Unrecognized portal uses are not automatically identified. Subzone names do not interrupt flights.\n\nSearch matches partial words without case sensitivity across quest names, event details, dates, places and offered/received rewards. Multiple words can match different fields: sword Westfall finds recorded sword rewards in Westfall. Client item types, equipment slots, descriptions and readable tooltip text are included when available; results refresh when item data loads. Search combines with date/level/event filters and filters map markers without hiding the historical route or arrow. Clear it with the red cross or Now / reset. Enter dates as YYYY-MM-DD, optionally a character level, then Apply. Dates use your computer's local calendar. Select an event and Around event to inspect its surrounding hour, or Quest interval for discoveries during its observed acceptance-to-removal/turn-in period. Temporal overlap never means a quest caused those discoveries.\n\nThe timeline opens newest first at the top each session. The sort button beside the filter toggles newest first / oldest first. Use Latest, page buttons or the mouse wheel. Journey opens on This session by default, with all historical events on the left. The highlighted All history toggle beside Latest keeps the full timeline visible. Turn it off to match the list to the Journey dates or time window. Search, level and event-type filters apply in both modes. Selecting a timeline event pauses and seeks its recorded time and map; selecting an older event outside the Journey dates expands Journey to All time. Show detail sits in the left pane and glows while its scrollable detail overlay covers the timeline. Turn it off to restore the same timeline page and selection. The Journey map and playback remain available while details are open. Around selected event, Trail age contrast and Map icon size are in the right pane. The map footer shows date and time above the position, state and recorded level. Right-click either filter funnel to clear date, level, search and event filters. Hover the contrast slider for an explanation. Choose zone above the map selects a historical map. Combat entry and exit are saved with Journey Trail, without timeline rows or extra map pins. While in combat, your historical arrow and trail turn orange; the footer also says in combat or out of combat. The arrow turns grey after 90 seconds standing still out of combat, and yellow during observed Herbalism or Mining casts. Movement, gathering or combat ends idle; stopping again starts a fresh ten-second timer. Gathering completion, failure and interruption restore the normal colour. These activity colours affect the arrow, not the trail, and are recorded without timeline rows. Death, ghost and flight colours take priority, followed by combat. Combat colour describes your own recorded state, not nearby enemies or confirmed kills. Standing still preserves the combat interval without periodic idle points. Older history has no combat information and keeps its existing colours. Combat transitions follow Record Journey; existing events still retain their observed location and state. The Legend button opens compact Journey and Events tabs: Journey explains arrows and trail colours, while Events shows the map icons. Legend and Follow player glow while active. Instance icons show a green entry arrow or an orange exit arrow. Drag the time slider to browse. Confirmed logout-to-login gaps are skipped by playback and scrubbing, and excluded from elapsed / total time. Historical dates remain unchanged; missing logout markers leave unknown gaps intact. Play advances one logged-in second per real second at 1x; choose 8x, 32x, 64x, 128x or 256x to speed up, or enter a Custom speed (0.1-4096x) and press Enter. Use the arrow / pause symbol to start or stop playback. Pause, scrub or leave Journey to stop playback. Playback stops at the range end; Play there restarts from the beginning. Now / reset returns to the current time, clears search/date/level/event filters, restores This session, All history and 1x speed, disables Follow player, and returns to the current map (or the known outdoor entrance during an instance visit). Choose This session for Journey history since your last login (preserved across UI reloads). With All history off, the timeline matches that session too. Choose All time, 3 hours, 1 hour or 15 minutes to change slider resolution and show only that duration of trail behind the selected playback time. The mouse wheel makes precise second-by-second adjustments. Find player pauses at the selected time and centers its historical position, switching to the recorded map if needed. It keeps a closer zoom or zooms in to locate the arrow. Follow player keeps the historical arrow in view during playback, switching recorded zones and continents and jumping directly to observed hearth/teleport arrivals. Turn it off to pan freely while playback continues. Playback estimates movement between connected samples using their timestamps, with smooth arrow updates and a progressively revealed route. Estimates are labelled; no new positions are saved. Routes and markers also project onto continent and world maps where the client supplies map rectangles. Existing saved gaps are preserved. The clock uses recorded timestamps; the arrow moves between connected samples and holds at the last known position through gaps. Old recordings may lack stop timing; new recordings preserve it during simplification. Its heading follows recorded movement, not camera facing. Mount trails use Rare blue for 60% and Epic purple for 100%; these require newly recorded mount observations. Green means flight, red means dead, blue means ghost, orange means in combat, yellow means gathering, grey means idle and white means active or unknown. Level-ups record the observed new level, with a golden Holy Nova icon and a separate Level ups filter. Earlier levels are not backfilled. Event filter checkboxes combine types without hiding the arrow. Map icon size adjusts markers and the arrow.\n\nLarge map ranges display at most 64 recent chunks, 2,048 lines and the latest 15 located events at the selected time; the oldest five icons progressively fade. Scrub earlier or narrow dates for older geometry. The timeline always retains all matching events.\n\nAccepted quests retain the observed quest text and objectives alongside the potential item choices and guaranteed rewards observed in the quest dialogue, plus readable XP, money, currency and spell offers. If accepted before reward data loads, the new entry waits up to ten seconds for the matching quest log rewards; its original time and location stay fixed. The selected quest is restored after reads. Missing data stays explicitly unknown after the retry window or quest removal, and older entries are not backfilled. Completed quests retain observed quest text and objectives too, using the same recorded acceptance when turn-in text is unavailable. They show the chosen reward when the reward request and turn-in were observed; guaranteed items are separate. Hover reward icons or names for tooltips. Reward names are enlarged and use quality colours; single items omit the count. Timeline icons have drop shadows. Money uses gold, silver and copper units. Actual XP and money come from the turn-in event. Currency and spell offers are not proof of balance changes or learned spells. Reputation rewards are not captured. Older entries and unreadable offers remain explicitly unknown; opening them does not rewrite history. Source inspection and mock tests still require in-game API validation.\n\nAll history is local and character-specific, regardless of account tracking. SavedVariables persist on a successful logout or /reload; a client crash may lose the current session, as with other journals.")
HELP=HELP..Tr('\n\nNew deaths retain a killer name and observed level when a fatal combat event or fresh death recap identifies the source. Player killers also retain race and class when available. The killing-blow ability is retained when readable, with ordinary swings labelled Melee attack. Environmental causes are recorded separately. Missing or restricted details remain unknown; your current target alone is never treated as the killer. Older deaths are not backfilled. Killer details appear in map tooltips and Show detail and can be searched.')
function A.ParseDate(text,ending)
    if not A.Text(text,10) then return end
    local y,m,d=text:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$');y,m,d=tonumber(y),tonumber(m),tonumber(d)
    if not y or y<1970 or y>2200 or m<1 or m>12 or d<1 or d>31 or type(time)~='function' then return end
    local stamp=A.Read(time,{year=y,month=m,day=d,hour=ending and 23 or 0,min=ending and 59 or 0,sec=ending and 59 or 0})
    if not A.Int(stamp,0,9999999999) or (date and date('%Y-%m-%d',stamp)~=text) then return end
    return stamp
end
local function detailArea(parent)
    local area,body=U.Scroll(parent,0,0,228,422)
    area.rows={};area.requests={};area.body=body
    local function hideTooltip() if GameTooltip then GameTooltip:Hide() end end
    local function scroll(_,delta)
        area:SetVerticalScroll(math.max(0,math.min(math.max(0,body:GetHeight()-area:GetHeight()),area:GetVerticalScroll()-delta*32)))
    end
    area:EnableMouseWheel(true);area:SetScript('OnMouseWheel',scroll)
    body:EnableMouseWheel(true);body:SetScript('OnMouseWheel',scroll)
    function area:SetEvent(e,reset)
        hideTooltip();self.event=e;self.visibleItems={}
        local blocks={}
        local function add(text,kind) blocks[#blocks+1]={text=text,kind=kind or 'text'} end
        if not e then add(A.Paint(Tr('Select an event to read its historical details.'),'999999'))
        else
            add(A.Paint(A.LocalTitle(e.title),'ffd100'),'title')
            add(A.Paint(A.eventNames[e.kind] or e.kind,A.eventColours[e.kind] or '55ddee'),'status')
            add(A.Paint(U.Date(e.at)..(e.level and (Tr(' • Level ')..e.level) or ''),'999999'))
            if e.zone or e.subzone then
                local location=e.zone or e.subzone
                if e.zone and e.subzone and e.subzone~='' and e.subzone~=e.zone then location=location..' — '..e.subzone end
                add(A.Paint(location,'dddddd'))
            end
            if A.Int(e.x,0,10000) and A.Int(e.y,0,10000) then add(A.Paint(string.format(Tr('Coordinates: %.1f, %.1f'),e.x/100,e.y/100),'999999')) end
            if e.removal=='abandoned' then add(A.Paint(Tr('Abandon request observed.'),'999999')) end
            local death=A.DeathText(e);if death then add(A.Paint(death,'ee7777')) end
            local instanceNote=A.InstanceNote(e);if instanceNote then add(A.Paint(instanceNote,'999999')) end
            for _,block in ipairs(A.QuestTextBlocks(e,true)) do blocks[#blocks+1]=block end
            for _,block in ipairs(A.RewardBlocks(e,true)) do blocks[#blocks+1]=block end
            if e.link then add(A.Paint('Fieldbook discovery','55ddee'),'heading');add(A.Paint(e.link.section..Tr(' • Recorded during the journey.'),'dddddd')) end
        end
        local y=0
        for i,block in ipairs(blocks) do
            local row=self.rows[i]
            if not row then
                row=CreateFrame('Button',nil,body);row:SetWidth(228)
                row.label=U.Label(row,'',0,0,228,'GameFontHighlightSmall');row.label:SetWordWrap(true);row.label:SetSpacing(3)
                row.icon=row:CreateTexture(nil,'ARTWORK');row.icon:SetSize(24,24);row.icon:SetPoint('TOPLEFT',0,0)
                row:EnableMouseWheel(true);row:SetScript('OnMouseWheel',scroll)
                row:SetScript('OnEnter',function(self)
                    if not self.link or not GameTooltip then return end
                    GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetHyperlink(self.link);GameTooltip:Show()
                end)
                row:SetScript('OnLeave',hideTooltip);row:SetScript('OnHide',hideTooltip)
                self.rows[i]=row
            end
            local font=block.kind=='title' and 'GameFontNormalLarge' or block.kind=='heading' and 'GameFontNormal' or 'GameFontHighlightSmall'
            local fontObject=ns.TextSize and ns.TextSize:Font(font) or font
            row.label:SetFontObject(fontObject)
            local base=type(fontObject)=='string' and _G[fontObject] or fontObject
            if base and type(base.GetFont)=='function' then
                local path,size,flags=base:GetFont()
                if path and type(size)=='number' then row.label:SetFont(path,size+(block.item and 2 or 0),flags) end
            end
            row.block=block;row.link=nil;row.label:ClearAllPoints()
            row.label:SetPoint('TOPLEFT',block.item and 32 or 0,0);row.label:SetWidth(block.item and 196 or 228)
            row.label:SetText(block.text);row.icon:SetShown(block.item~=nil);row:EnableMouse(block.item~=nil)
            if block.item then
                local _,_,icon,link=A.RewardPresentation(block.item);row.icon:SetTexture(icon);row.link=link
                local id=block.item.itemID
                if id then self.visibleItems[id]=true end
                if id and not self.requests[id] and C_Item and type(C_Item.RequestLoadItemDataByID)=='function' then
                    self.requests[id]=true;A.Read(C_Item.RequestLoadItemDataByID,id)
                end
            end
            if block.kind=='heading' then y=y+10 end
            row:ClearAllPoints();row:SetPoint('TOPLEFT',0,-y)
            row:SetHeight(math.max(block.item and 26 or 0,row.label:GetStringHeight()))
            row:Show();y=y+row:GetHeight()+(block.kind=='title' and 6 or 5)
        end
        for i=#blocks+1,#self.rows do self.rows[i].link=nil;self.rows[i].block=nil;self.rows[i]:Hide() end
        body:SetHeight(math.max(364,y+8))
        self:SetVerticalScroll(reset and 0 or math.min(self:GetVerticalScroll(),math.max(0,body:GetHeight()-self:GetHeight())))
        self:UpdateScrollChildRect();self:RefreshScrollBar()
    end
    area:SetScript('OnHide',hideTooltip)
    area:SetScript('OnShow',function(self) if self.event then self:SetEvent(self.event,false) end end)
    area:RegisterEvent('GET_ITEM_INFO_RECEIVED')
    area:SetScript('OnEvent',function(self,_,id,success)
        if success and self.visibleItems[id] and self:IsVisible() and self.event then self:SetEvent(self.event,false) end
    end)
    area:SetEvent(nil,true)
    return area
end
function ns.CreateAnnalsBook(j,shell)
    local c={journal=j,shell=shell,offset=0,newestFirst=true,allHistory=true,filter='all',rows={},showDetail=false,query='',searchCache={}}
    local eventKinds={'accepted','removed','completed','discovery','flight','death','levelup','hearth','teleport','crossing','battleground','instance','login','logout','gap'}
    c.filter={}
    for _,kind in ipairs(eventKinds) do
        c.filter[kind]=type(j.db.settings.eventFilters)~='table' or j.db.settings.eventFilters[kind]~=false
    end
    function c:TimelineBounds()
        if self.allHistory then return 0,9999999999 end
        if self.sliderSpan then
            local at=math.floor(self.at or self.last)
            return math.max(self.first,at-self.sliderSpan),math.min(self.last,at)
        end
        return self.first,self.last
    end
    function c:ToggleAllHistory()
        self.allHistory=not self.allHistory;self.offset=0
        self:Refresh(true)
    end
    function c:LatestOffset()
        return self.newestFirst and 0 or math.max(0,math.floor((#self.rows-1)/PAGE_SIZE)*PAGE_SIZE)
    end
    function c:ToggleSort()
        self.newestFirst=not self.newestFirst
        self:ShowTimelinePage(0,true)
    end
    function c:SetEventFilter(kind,enabled)
        for _,key in ipairs(eventKinds) do if kind=='all' or key==kind then self.filter[key]=enabled end end
        if not j.readOnly and not ns.InitializationBlocked then j.db.settings.eventFilters=A.Copy(self.filter) end
        self.offset=0;self:Refresh(true)
    end
    function c:QueueSearchRefresh()
        if self.searchPending then return end
        if C_Timer and type(C_Timer.After)=='function' then
            self.searchPending=true
            C_Timer.After(0.15,function()
                self.searchPending=false
                if self.main:IsVisible() then self:Refresh(true) end
            end)
        else self:Refresh(true) end
    end
    function c:SyncDetailOverlay()
        if not self.main then return end
        local m=self.main
        m.detailPane:SetShown(self.showDetail);m.timeline:SetShown(not self.showDetail);m.paging:SetShown(not self.showDetail)
        m.show:SetSelected(self.showDetail)
    end
    c.playbackSpeed=1
    function c:SyncPlayButton()
        if not self.main or not self.main.play then return end
        local button=self.main.play
        button.symbol:SetShown(not self.playing)
        for _,bar in ipairs(button.pauseBars) do bar:SetShown(self.playing==true) end
        button.tooltipText=self.playing and Tr('Pause playback') or Tr('Play journey')
    end
    function c:SetPlaybackSpeed(rate)
        if not ns.Atlas.Number(rate,0.1,4096) then return false end
        self.playbackSpeed=rate
        if self.main and self.main.customSpeed then self.main.customSpeed:SetText(tostring(rate)) end
        if self.main then for value,button in pairs(self.main.speeds) do button:SetEnabled(value~=rate) end end
    end
    function c:PausePlayback()
        self.playing=false;self.playbackElapsed=0
        self:SyncPlayButton()
    end
    function c:PlaybackClock()
        local clock=self.playbackClock
        if not clock or clock.first~=self.first or clock.last~=self.last or clock.revision~=j.revision then
            clock=j:PlaybackClock(self.first,self.last);clock.revision=j.revision;self.playbackClock=clock
        end
        return clock
    end
    function c:SyncSlider()
        if not self.main or not self.first then return end
        local clock=self:PlaybackClock()
        local first,last=0,clock.total
        local position=clock:Offset(self.at or self.last)
        local span=self.sliderSpan
        if span and last-first>span then
            local start=self.sliderStart
            if not start or position<start or position>start+span then start=position-span/2 end
            first=math.max(0,math.min(clock.total-span,start));last=first+span
        end
        self.sliderStart=first
        local total=math.floor(math.max(0,last-first))
        local current=math.floor(math.max(0,math.min(total,position-first)))
        local showDays=total>=86400
        local function elapsed(value)
            local hours=math.floor(value%86400/3600)
            local minutes=math.floor(value%3600/60)
            if showDays then
                return string.format(Tr('%dd%02dh%02dm'),math.floor(value/86400),hours,minutes)
            elseif value>=3600 then
                return string.format(Tr('%dh%02dm%02ds'),hours,minutes,value%60)
            elseif value>=60 then
                return string.format(Tr('%dm%02ds'),minutes,value%60)
            end
            return string.format('%02ds',value%60)
        end
        self.main.rangeDuration:SetText(elapsed(current)..' / '..elapsed(total))
        local slider=self.main.slider;slider.syncing=true
        -- Native sliders use floats: epoch timestamps can lose whole minutes.
        -- Small offsets retain second-level precision, especially when zoomed.
        slider:SetMinMaxValues(0,math.max(1,last-first));slider:SetValue(position-first)
        slider.syncing=false
        if not self.allHistory and self.sliderSpan then
            local first,last=self:TimelineBounds()
            if first~=self.timelineFirst or last~=self.timelineLast then self:RefreshTimeline(true) end
        end
        self:SyncPlayheadRow()
    end
    function c:Seek(at)
        self:PausePlayback();self.follow=false
        self.at=math.max(self.first,math.min(self.last,at));self:SyncSlider();self:Journey()
    end
    function c:TogglePlayback()
        if self.playing then self:PausePlayback();return end
        if self.last<=self.first then return end
        self.follow=false
        if not self.at or self.at>=self.last then self.at=self.first;self.sliderStart=nil end
        self.playing=true;self.playbackElapsed=0;self:SyncPlayButton()
        self:SyncSlider();self:Journey()
    end
    function c:TickPlayback(elapsed)
        if not self.playing then return end
        local clock=self:PlaybackClock()
        self.at=clock:Stamp(clock:Offset(self.at)+elapsed*self.playbackSpeed)
        self.playbackElapsed=(self.playbackElapsed or 0)+elapsed
        if self.playbackElapsed>=0.1 or self.at>=self.last or (self.followPlayer and self.followBoundary and self.at>=self.followBoundary) then
            self.playbackElapsed=0;self:SyncSlider();self:Journey()
        elseif not self.main.map:AdvanceHistoricalPlayer(self.at) then
            self.playbackElapsed=0;self:SyncSlider();self:Journey()
        end
        if self.followPlayer then self.main.map:PanToHistoricalPlayer() end
        if self.at>=self.last then self:PausePlayback() end
    end
    function c:Message(text) if self.main then self.main.message:SetText(ns.Atlas.Safe(text or '')) end end
    function c:Maps()
        local known={};local rows={}
        local function add(id,zone) if A.Int(id,1,2147483647) and not known[id] then
            known[id]=true;local info=A.Read(C_Map and C_Map.GetMapInfo,id)
            rows[#rows+1]={mapID=id,zone=zone or (type(info)=='table' and info.name) or (Tr('Map ')..id)}
        end end
        for _,s in ipairs(j.db.segments) do if type(s)=='table' then add(s.mapID) end end
        for _,row in ipairs(j.events) do add(row.event.mapID,row.event.zone) end
        return rows
    end
    function c:SetRange(first,last)
        self:PausePlayback();self.sliderStart=nil
        self.follow=false;self.liveRange=false;self.sessionRange=false
        if self.main and self.main.timeZoom then self.main.timeZoom:SetText(self.sliderSpan and self.main.timeZoom:GetText() or Tr('All time')) end
        self.first,self.last=first,last;self.at=last;self.offset=0;self.index=nil
        if self.main then
            self.main.from:SetText(date and date('%Y-%m-%d',first) or '')
            self.main.to:SetText(date and date('%Y-%m-%d',last) or '')
        end
        self:Refresh(true)
    end
    function c:SetTimeWindow(label,span)
        self.sliderSpan=type(span)=='number' and span or nil;self.sliderStart=nil
        if span=='session' or self.sessionRange then
            self:PausePlayback();self.offset=0
            self.sessionRange=span=='session'
            self.liveRange=true;self.follow=true
        end
        self.main.timeZoom:SetText(label);self:Refresh(true)
    end
    function c:ResetNow()
        self:PausePlayback();self:SetPlaybackSpeed(1)
        self.followPlayer=false;self.followBoundary=nil;self.main.followPlayer:SetSelected(false)
        self.level=nil;self.selected=nil;self.sliderSpan=nil;self.sliderStart=nil;self.sessionRange=true;self.allHistory=true
        self.query='';self.searchCache={};self.searchSync=true;self.main.search:SetText('');self.searchSync=false
        self.main.level:SetText('');self.main.timeZoom:SetText(Tr('This session'));self.main.detail:SetEvent(nil,true)
        for _,kind in ipairs(eventKinds) do self.filter[kind]=true end
        if not j.readOnly and not ns.InitializationBlocked then j.db.settings.eventFilters=A.Copy(self.filter) end
        self.mapID=A.Location().mapID or self.mapID
        self.first=j.sessionStart or A.Now();self.last=A.Now();self.at=self.last
        local held=A.JourneyPosition(A.JourneyIndex(j,self.first,self.last,nil),self.last)
        if held and held.instanceName then self.mapID=held.mapID end
        self.follow=true;self.liveRange=true;self.index=nil;self.offset=self.newestFirst and 0 or math.huge
        self.main.map.zoom,self.main.map.panX,self.main.map.panY=1,0,0
        self:Refresh(true)
    end
    function c:SyncRowSelection()
        for i,row in ipairs(self.main.rows) do
            local selected=row.record~=nil and row.record.id==self.selected
            row:SetSelected(selected)
            local previous=self.main.rows[i-1]
            local previousSelected=previous and previous.record and previous.record.id==self.selected
            for _,line in ipairs(row.divider or {}) do
                line:SetShown(row.record~=nil and not selected and not previousSelected)
            end
        end
    end
    function c:SyncPlayheadRow()
        local lo,hi=1,#self.rows
        local at=self.at or self.last
        while lo<=hi do
            local mid=math.floor((lo+hi)/2)
            if self.rows[mid].event.at<=at then lo=mid+1 else hi=mid-1 end
        end
        local id=self.rows[hi] and self.rows[hi].id
        self.playheadID=id
        if not self.selected then
            local event=id and j:GetEvent(id) or nil
            if self.main.detail.event~=event then self.main.detail:SetEvent(event,true) end
        end
        for _,row in ipairs(self.main.rows) do
            local active=row.record~=nil and row.record.id==id
            row.playheadHighlight:SetShown(active)
        end
    end
    local function staleRecording(index)
        return index and (index.eventRevision~=j.revision or index.trailRevision~=(j.trail and j.trail.revision))
    end
    function c:Select(id,preserveJourney)
        id=tonumber(id);local e=id and j:GetEvent(id);if not A.ValidEvent(e) then return end
        if self.selected==id then
            self.selected=nil
            if self.main then self:SyncRowSelection();self:SyncPlayheadRow() end
            return
        end
        self.selected=id
        if self.main then
            self.main.detail:SetEvent(e,true)
            self:SyncRowSelection()
        end
        if not preserveJourney then
            self.mapID=e.mapID or self.mapID
            if self.main then
                if e.at<self.first or e.at>self.last then
                    -- A visible historical row must seek its actual timestamp.
                    self.sessionRange=false;self.liveRange=true
                    local first,last=j:Bounds()
                    self.first=math.min(first,e.at);self.last=math.max(last,A.Now(),e.at)
                    if not self.sliderSpan then self.main.timeZoom:SetText(Tr('All time')) end
                    self.main.from:SetText(date and date('%Y-%m-%d',self.first) or '')
                    self.main.to:SetText(date and date('%Y-%m-%d',self.last) or '')
                end
                -- A click can arrive before the next coalesced recording update.
                if staleRecording(self.index) then self.index=nil end
                if staleRecording(self.positionIndex) then self.positionIndex=nil end
                self:Seek(e.at)
            end
        end
    end
    function c:Around(quest)
        local e=self.selected and j:GetEvent(self.selected);if not e then self:Message(Tr('Select an event first.'));return end
        local first,last=e.at-1800,e.at+1800
        if quest and e.questID then
            first,last=e.at,e.at
            if e.kind=='accepted' then
                last=A.Now()
                for id=self.selected+1,#j.db.events do local nextEvent=j.db.events[id]
                    if A.ValidEvent(nextEvent) and nextEvent.questID==e.questID and (nextEvent.kind=='removed' or nextEvent.kind=='completed') then last=nextEvent.at;break end
                end
            else
                for id=self.selected-1,1,-1 do local previous=j.db.events[id]
                    if A.ValidEvent(previous) and previous.questID==e.questID then if previous.kind=='accepted' then first=previous.at end;break end
                end
            end
        end
        self:SetRange(math.max(0,first),last)
    end
    function c:FindPlayer()
        self:PausePlayback();self.follow=false
        local at=self.at or self.last
        -- Search all recorded maps, independently of marker filters. A nil map
        -- keeps source coordinates, so a stale arrow on the viewed map cannot win.
        local all=A.JourneyIndex(j,self.first,self.last,nil,nil,self.level)
        local p=A.JourneyPosition(all,at)
        if not p then self:Message(Tr('No recorded player position at this time in the selected range.'));return end
        if not A.MapTransform(p.mapID,self.mapID) then self.mapID=p.mapID end
        self.index=nil;self:Journey()
        if not self.main.map:CenterHistoricalPlayer() then self:Message(Tr('Player position found, but map artwork is unavailable.'));return end
        p=self.main.map.historicalPlayer
        self:Message(p.interpolated and Tr('Centered on the estimated player position at the selected time.') or Tr('Centered on the last recorded player position at or before the selected time.'))
    end
    function c:ToggleFollowPlayer()
        self.followPlayer=not self.followPlayer;self.followBoundary=nil
        self.main.followPlayer:SetSelected(self.followPlayer)
        if self.followPlayer then self:Journey() end
    end
    local function matchesRange(index,first,last,level)
        return index and index.first==first and index.last==last and index.level==level
    end
    function c:Journey()
        if not self.main then return end
        local followPosition;local zoom=self.main.map.zoom
        if self.followPlayer then
            local index=self.positionIndex
            if not matchesRange(index,self.first,self.last,self.level) then
                index=A.JourneyIndex(j,self.first,self.last,nil,nil,self.level);self.positionIndex=index
            end
            followPosition,self.followBoundary=A.JourneyPosition(index,self.at or self.last)
            if followPosition then self.mapID=followPosition.mapID end
        end
        self.mapID=self.mapID or (self:Maps()[1] or {}).mapID
        if not matchesRange(self.index,self.first,self.last,self.level) or self.index.mapID~=self.mapID or self.index.query~=self.query then
            self.index=A.JourneyIndex(j,self.first,self.last,self.mapID,self.filter,self.level,self.query,self.searchCache)
        end
        self.index.trailSpan=self.sliderSpan
        local cursor,limited,invalid=self.main.map:ShowJourney(self.index,self.at or self.last)
        if followPosition then self.main.map:CenterHistoricalPlayer(zoom) end
        local stamp=math.floor(self.at or self.last)
        self.main.clock:SetText((date and date('%Y-%m-%d %H:%M:%S',stamp) or U.Date(stamp))..(cursor and string.format(' • %.1f, %.1f',cursor.x/100,cursor.y/100) or ''))
        self.main.sampleStatus:SetText(cursor and (Tr('Last sample: ')..U.Date(cursor.sampleAt or cursor.at)) or Tr('No sample on this map yet'))
        local level=cursor and cursor.level;local lo,hi=1,#self.rows
        while lo<=hi do local mid=math.floor((lo+hi)/2);if self.rows[mid].event.at<=(self.at or self.last) then lo=mid+1 else hi=mid-1 end end
        if not level and self.rows[hi] then level=self.rows[hi].event.level end
        self.main.map.recordedLevel=level;self.main.map:ShowHistoricalPlayer()
        self:Message((limited and Tr('Dense range: recent geometry shown. Scrub earlier or narrow dates. ') or Tr('Recorded routes projected onto this map. '))
            ..(invalid>0 and (invalid..Tr(' malformed segments preserved but not drawn. ')) or '')
            ..(self.main.map.linesAvailable==false and Tr('Line rendering unavailable; markers and stored history remain.') or ''))
    end
    function c:RebuildTimelineData()
        self.index=nil;self.positionIndex=nil;self.searchCache={}
        self:Refresh(true)
    end
    function c:RefreshTrail()
        self.trailRevision=j.trail and j.trail.revision or 0
        self.index=nil;self.positionIndex=nil
        if self.liveRange or self.follow then
            self.last=A.Now()
            if self.follow then self.at=self.last end
            if not self.allHistory then self:RefreshTimeline(false) end
        end
        self:SyncSlider();self:Journey()
    end
    function c:Refresh(requery)
        if not self.main then return end
        if self.liveRange or self.follow then
            local previousLast=self.last
            self.first=self.sessionRange and (j.sessionStart or A.Now()) or math.min(j:Bounds(),A.Now());self.last=A.Now()
            if self.follow then self.at=self.last end
            if previousLast~=self.last then requery=true end
        end
        if not self.first then local lo,hi=j:Bounds();self.first,self.last=lo,hi;self.at=hi end
        if requery or self.revision~=j.revision then
            self.revision=j.revision;self.index=nil;self.positionIndex=nil
        end
        self.trailRevision=j.trail and j.trail.revision or 0
        self:RefreshTimeline(requery)
        self.main.record:SetChecked(j.db.settings.trail~=false)
        self:SyncSlider()
        self:Journey()
    end
    function c:RefreshTimeline(requery)
        local first,last=self:TimelineBounds()
        if requery or self.timelineRevision~=j.revision or first~=self.timelineFirst or last~=self.timelineLast then
            self.rows=A.SearchEvents(j:Range(first,last,self.filter,self.level),self.query,self.searchCache)
            self.timelineFirst,self.timelineLast=first,last;self.timelineRevision=j.revision
        end
        local m=self.main
        m.allHistory:SetSelected(self.allHistory)
        local filtered=false
        for _,kind in ipairs(eventKinds) do if not self.filter[kind] then filtered=true;break end end
        m.filter:SetSelected(filtered);m.mapFilter:SetSelected(filtered)
        if self.follow then
            m.from:SetText(date and date('%Y-%m-%d',self.first) or '');m.to:SetText(date and date('%Y-%m-%d',self.last) or '')
        end
        self:SyncDetailOverlay()
        m.emptySearch:SetShown(#self.rows==0)
        m.emptySearch:SetText(self.query~='' and Tr('No matching events. Try a broader search or reset the filters.') or Tr('No events match the current filters.'))
        self:ShowTimelinePage(self.offset,true)
    end
    function c:ShowTimelinePage(offset,force)
        local count=#self.rows
        local lastPage=math.max(0,math.floor((count-1)/PAGE_SIZE))
        offset=math.max(0,math.min(offset,lastPage*PAGE_SIZE))
        if offset==self.offset and not force then return end
        self.offset=offset
        local m=self.main
        for i,line in ipairs(m.sort.lines) do line:SetSize(self.newestFirst and (11-i*2) or (i*2-1),1) end
        m.timelineScroll.syncing=true
        m.timelineScroll:SetMinMaxValues(0,lastPage)
        m.timelineScroll:SetValue(offset/PAGE_SIZE);m.timelineScroll:SetShown(lastPage>0)
        m.timelineScroll.syncing=false
        m.page:SetText(string.format(Tr('%d–%d / %d events'),count>0 and offset+1 or 0,math.min(offset+PAGE_SIZE,count),count))
        for i,row in ipairs(m.rows) do
            local index=offset+i
            local source=self.rows[self.newestFirst and (count-index+1) or index]
            row:StopTitleScroll();row:SetShown(source~=nil);row.record=source
            row.playheadHighlight:SetShown(source~=nil and source.id==self.playheadID)
            if source then
                local e=source.event;row.icon:SetTexture(A.icons[e.kind]);row.iconShadow:SetTexture(A.icons[e.kind]);A.InstanceDirection(row,row.icon,e,0.6);row.label:SetText(A.Paint(A.LocalTitle(e.title),'ffd100'))
                row.status:SetText(A.Paint(A.eventNames[e.kind],A.eventColours[e.kind])..A.Paint(' • '..U.Date(e.at),'999999'))
                row.location:SetText(A.Paint((e.zone or 'Unknown location')..(e.level and (Tr(' • Level ')..e.level) or ''),'bbbbbb'))
            end
        end
        self:SyncRowSelection()
    end
    local function build(content)
        c.main=content;local m=content;m.rows={}
        local borrowedTime=content:CreateTexture(nil,"BACKGROUND",nil,0)
        borrowedTime:SetTexture("Interface\\AddOns\\Forever-Fieldbook\\Artwork\\AnnalsBorrowedTimeSketch.png")
        borrowedTime:SetSize(296,296)
        borrowedTime:SetTexCoord(24/320,1,0,296/320)
        borrowedTime:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",6,61)
        borrowedTime:SetAlpha(0.23)
        shell:AddBackgroundLayer(borrowedTime,1,1,1,true)
        m.borrowedTimeIllustration=borrowedTime
        local fades={}
        local function fadeStrip(x,y,width,height,alpha)
            local strip=content:CreateTexture(nil,"BACKGROUND",nil,4)
            strip:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",x,y)
            strip:SetSize(width,height)
            strip:SetTexture("Interface\\AddOns\\Forever-Fieldbook\\Artwork\\ParchmentBook.png")
            strip:SetAlpha(alpha)
            shell:AddBackgroundLayer(strip,0.504,0.504,0.48888)
            fades[#fades+1]={texture=strip,x=x,y=y,width=width,height=height}
        end
        for i=1,28 do
            local alpha=1-(i-1)/27
            fadeStrip(5+i,61,1,296,alpha)
            fadeStrip(6,60+i,296,1,alpha)
        end
        local function updateMillFade()
            local width,height=content:GetWidth()-8,content:GetHeight()-15
            if width<=0 or height<=0 then return end
            for _,fade in ipairs(fades) do
                local x,y=fade.x-6,fade.y-6
                fade.texture:SetTexCoord(x/width,(x+fade.width)/width,
                    1-(y+fade.height)/height,1-y/height)
            end
        end
        content:HookScript("OnSizeChanged",updateMillFade)
        updateMillFade()
        m.borrowedTimeCornerFade=ns.FieldbookUI.IllustrationCornerFade(content,shell,61)
        m.spine=ns.FieldbookUI.PageDivider(m)
        ns.FieldbookUI.SectionTitle(m,Tr("Adventurer's Annals"))
        m.search=U.Search(m,70,-110,168,200);m.search:SetText(c.query)
        m.search:HookScript('OnTextChanged',function(self)
            if c.searchSync then return end
            c.query=self:GetText();c.offset=0;c.selected=nil
            if #A.SearchTerms(c.query)==0 then c.searchCache={} end
            m.detail:SetEvent(nil,true);c:QueueSearchRefresh()
        end)
        m:RegisterEvent('GET_ITEM_INFO_RECEIVED')
        m:SetScript('OnEvent',function(_,_,id,success)
            local cache=c.searchCache;local keys=cache.itemKeys and cache.itemKeys[id]
            if not keys or not success then return end
            for key in pairs(keys) do cache.items[key]=nil end
            if c.query~='' and m:IsVisible() then c:QueueSearchRefresh() end
        end)
        m.from=U.Field(m,Tr('From date'),342,-71,130,10);m.to=U.Field(m,Tr('Through date'),480,-71,130,10)
        m.level=U.Field(m,'Level',618,-71,60,3)
        U.Button(m,Tr('Apply'),686,-91,75,function()
            local first,last=A.ParseDate(m.from:GetText()),A.ParseDate(m.to:GetText(),true)
            local levelText=m.level:GetText();local level=levelText~='' and tonumber(levelText) or nil
            if not first or not last or first>last or (levelText~='' and not A.Int(level,1,1000)) then c:Message(Tr('Use valid YYYY-MM-DD dates, earliest first, and an optional level.'));return end
            c.level=level;c:SetRange(first,last)
        end)
        m.now=U.Button(m,Tr('Now / reset'),342,-143,106,function() c:ResetNow() end)
        local function showFilters(owner)
            m.search:ClearFocus()
            if not MenuUtil then return end
            MenuUtil.CreateContextMenu(owner,function(_,root)
                local function allSelected()
                    for _,key in ipairs(eventKinds) do if not c.filter[key] then return false end end;return true
                end
                local all=root:CreateCheckbox(Tr('All events'),allSelected,function() c:SetEventFilter('all',not allSelected()) end)
                all:SetResponse(MenuResponse.Refresh)
                for _,kind in ipairs(eventKinds) do local key=kind
                    local label='|T'..A.icons[key]..':16:16:0:0|t '..A.eventNames[key]
                    local item=root:CreateCheckbox(label,function() return c.filter[key] end,function() c:SetEventFilter(key,not c.filter[key]) end)
                    item:SetResponse(MenuResponse.Refresh)
                end
            end)
        end
        m.filter=ns.FieldbookUI.FilterButton(m,244,-110,showFilters)
        m.filter.ResetFilters=function()
            c.level=nil;c.query='';c.searchCache={};c.searchSync=true;m.search:SetText('');c.searchSync=false
            m.level:SetText('')
            for _,kind in ipairs(eventKinds) do c.filter[kind]=true end
            if not j.readOnly and not ns.InitializationBlocked then j.db.settings.eventFilters=A.Copy(c.filter) end
            c:SetRange(math.min(j:Bounds(),A.Now()),A.Now())
        end
        U.StyleSelection(m.filter)
        m.filter:SetScript('OnEnter',function(self)
            if GameTooltip then GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(Tr('Filter events\nRight-click to reset filters.'));GameTooltip:Show() end
        end)
        m.filter:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
        m.sort=U.Button(m,'',270,-110,22,function(button)
            m.search:ClearFocus();c:ToggleSort()
            if GameTooltip and GameTooltip:IsOwned(button) then button:GetScript('OnEnter')(button) end
        end)
        m.sort:SetSize(22,22);m.sort.lines={}
        for row=0,4 do
            local stroke=m.sort:CreateTexture(nil,'OVERLAY')
            stroke:SetPoint('CENTER',0,2-row);stroke:SetColorTexture(1,0.82,0.14,1)
            m.sort.lines[row+1]=stroke
        end
        m.sort:SetScript('OnEnter',function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
                GameTooltip:SetText(c.newestFirst and Tr('Newest first') or Tr('Oldest first'))
                GameTooltip:AddLine(c.newestFirst and Tr('Click for oldest first.') or Tr('Click for newest first.'),1,1,1)
                GameTooltip:Show()
            end
        end)
        m.sort:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)

        m.show=U.Button(m,Tr('Show detail'),42,-140,250,function() c.showDetail=not c.showDetail;c:SyncDetailOverlay() end)
        U.StyleSelection(m.show)
        m.timeline=CreateFrame('Frame',nil,m);m.timeline:SetPoint('TOPLEFT',42,-169);m.timeline:SetSize(228,488)
        m.detailPane=CreateFrame('Frame',nil,m);m.detailPane:SetPoint('TOPLEFT',42,-169);m.detailPane:SetSize(250,493)
        m.detailPane:SetFrameLevel(m.timeline:GetFrameLevel()+5);m.detailPane:EnableMouse(true);m.detailPane:Hide()
        m.journey=CreateFrame('Frame',nil,m);m.journey:SetAllPoints()
        m.emptySearch=U.Label(m.timeline,'',0,-5,250,'GameFontDisableSmall');m.emptySearch:SetWordWrap(true);m.emptySearch:Hide()
        for i=1,PAGE_SIZE do
            local row=CreateFrame('Button',nil,m.timeline,'BackdropTemplate');row:SetPoint('TOPLEFT',0,-(i-1)*61);row:SetSize(228,60)
            ns.FieldbookUI.StyleMenuRow(row)
            row.playheadHighlight=row:CreateTexture(nil,'BACKGROUND',nil,1)
            row.playheadHighlight:SetPoint('TOPLEFT',1,-1);row.playheadHighlight:SetPoint('BOTTOMRIGHT',-1,1)
            row.playheadHighlight:SetTexture('Interface\\QuestFrame\\UI-QuestTitleHighlight')
            row.playheadHighlight:SetBlendMode('ADD')
            row.playheadHighlight:SetDesaturated(true)
            row.playheadHighlight:SetVertexColor(0.25,0.85,1,0.8);row.playheadHighlight:Hide()
            if i>1 then row.divider=ns.FieldbookUI.EntryDivider(row,1) end
            row.icon=row:CreateTexture(nil,'ARTWORK');row.icon:SetSize(22,22);row.icon:SetPoint('TOPLEFT',2,-8)
            row.iconShadow=row:CreateTexture(nil,'BACKGROUND');row.iconShadow:SetSize(22,22);row.iconShadow:SetPoint('TOPLEFT',row.icon,'TOPLEFT',2,-2);row.iconShadow:SetVertexColor(0,0,0,0.6)
            row.label=U.Label(row,'',32,-6,192,'GameFontNormal');row.label:SetWordWrap(false)
            -- Scroll the original font string so its font, rich colours and
            -- shadow remain identical; the viewport clips without gradients.
            row.titleViewport=CreateFrame('ScrollFrame',nil,row)
            row.titleViewport:SetPoint('TOPLEFT',32,-6);row.titleViewport:SetSize(192,18);row.titleViewport:EnableMouse(false)
            row.titleBody=CreateFrame('Frame',nil,row.titleViewport)
            row.titleBody:SetSize(192,18);row.titleBody:EnableMouse(false);row.titleViewport:SetScrollChild(row.titleBody)
            row.label:SetParent(row.titleBody);row.label:ClearAllPoints();row.label:SetPoint('TOPLEFT',0,0)
            function row:StopTitleScroll()
                self:SetScript('OnUpdate',nil);self.titleViewport:SetHorizontalScroll(0)
                self.titleBody:SetWidth(192);self.label:SetWidth(192)
                if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            end
            row:SetScript('OnEnter',function(self)
                if not self.record then return end
                if GameTooltip then
                    GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
                    GameTooltip:SetText(self.label:GetText())
                    GameTooltip:AddLine(self.status:GetText(),1,1,1,true)
                    GameTooltip:AddLine(self.location:GetText(),1,1,1,true)
                    GameTooltip:Show()
                end
                local width=self.label:GetUnboundedStringWidth()
                if type(width)~='number' then width=self.label:GetStringWidth() end
                if type(width)~='number' or width<=192 then return end
                width=math.ceil(width)+1;self.titleBody:SetWidth(width);self.label:SetWidth(width)
                local elapsed,distance=0,width-192
                local travel=distance/24
                self:SetScript('OnUpdate',function(_,dt)
                    elapsed=(elapsed+dt)%(travel*2+2)
                    local position
                    if elapsed<0.8 then position=0
                    elseif elapsed<0.8+travel then position=(elapsed-0.8)*24
                    elseif elapsed<2+travel then position=distance
                    else position=distance-(elapsed-2-travel)*24 end
                    self.titleViewport:SetHorizontalScroll(position)
                end)
            end)
            row:SetScript('OnLeave',function(self) self:StopTitleScroll() end)
            row:SetScript('OnHide',function(self) self:StopTitleScroll() end)
            row.status=U.Label(row,'',32,-24,192,'GameFontHighlightSmall');row.status:SetWordWrap(true);row.status:SetHeight(20)
            row.location=U.Label(row,'',32,-46,192,'GameFontHighlightSmall');row.location:SetWordWrap(false)
            row:SetScript('OnClick',function(self) if self.record then c:Select(self.record.id) end end)
            m.rows[i]=row
        end
        m.timeline:EnableMouseWheel(true);m.timeline:SetScript('OnMouseWheel',function(_,delta)
            c:ShowTimelinePage(c.offset+(delta<0 and PAGE_SIZE or -PAGE_SIZE))
        end)
        m.timelineScroll=CreateFrame('Slider',nil,m.timeline,'UIPanelScrollBarTemplate')
        m.timelineScroll.scrollStep=1;m.timelineScroll:ClearAllPoints()
        -- Match the Ledger's 462-high viewport and native 16-unit end insets.
        m.timelineScroll:SetPoint('TOPLEFT',m,'TOPLEFT',276,-186);m.timelineScroll:SetSize(16,430)
        m.timelineScroll:SetValueStep(1);m.timelineScroll:SetObeyStepOnDrag(true)
        ns.StyleScrollBarTrack(m.timelineScroll,0.4)
        m.timelineScroll:SetScript('OnValueChanged',function(self,value)
            if self.syncing then return end
            c:ShowTimelinePage(math.floor(value+0.5)*PAGE_SIZE)
        end)
        m.detail=detailArea(m.detailPane)
        U.Button(m.detailPane,Tr('Around event'),0,-435,112,function() c:Around(false) end)
        U.Button(m.detailPane,Tr('Quest interval'),118,-435,132,function() c:Around(true) end)
        U.Button(m.detailPane,Tr('Open linked journal'),0,-469,250,function()
            local e=c.selected and j:GetEvent(c.selected)
            if not e or not e.link then c:Message(Tr('Select a linked discovery first.'));return end
            local ok,message=c:OpenLink(e.link);if not ok then c:Message(message) end
        end)
        m.paging=CreateFrame('Frame',nil,m);m.paging:SetPoint('TOPLEFT',42,-638);m.paging:SetSize(250,58)
        m.allHistory=U.Button(m.paging,Tr('All history'),0,-34,126,function() c:ToggleAllHistory() end)
        U.StyleSelection(m.allHistory)
        m.allHistory:SetScript('OnEnter',function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self,'ANCHOR_TOP');GameTooltip:SetText(Tr('All history'))
                GameTooltip:AddLine(Tr('On: show events from all times. Off: match the Journey time window. Search, level and event-type filters apply in both modes.'),1,1,1,true)
                GameTooltip:Show()
            end
        end)
        m.allHistory:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
        U.Button(m.paging,Tr('Latest'),132,-34,118,function() c:ShowTimelinePage(c:LatestOffset()) end)
        m.page=ns.FieldbookUI.EntryCount(m)
        m.map=ns.CreateAnnalsMap(m.journey,j,function(id) c:Select(id,true);c.showDetail=true;c:SyncDetailOverlay() end,function(id) c.mapID=id;c.index=nil;c:Journey() end)
        m.mapFilter=ns.FieldbookUI.FilterButton(m.map,0,0,showFilters)
        m.mapFilter.ResetFilters=m.filter.ResetFilters
        m.mapFilter:ClearAllPoints();m.mapFilter:SetPoint('TOPLEFT',m.map,'TOPLEFT',8,-8)
        m.mapFilter:SetFrameLevel(m.map:GetFrameLevel()+25);U.StyleSelection(m.mapFilter)
        m.mapFilter:SetScript('OnEnter',m.filter:GetScript('OnEnter'));m.mapFilter:SetScript('OnLeave',m.filter:GetScript('OnLeave'))
        m.map:SetPoint('TOP',m.journey,'TOPLEFT',632,-205)
        m.zoneMenu=U.ZoneMenu(m.journey,0,0,256,function() return c:Maps() end,function(id) c.mapID=id;c.index=nil;c:Journey() end,function()
            local location=A.Location()
            if not location.mapID then c:Message(Tr('Current zone is not available yet.'));return end
            c.mapID=location.mapID;c.index=nil;c:Journey()
        end)
        m.zoneMenu:ClearAllPoints();m.zoneMenu:SetPoint('TOPLEFT',m.journey,'TOPLEFT',342,-174)
        m.legend=CreateFrame('Frame',nil,m.map,'BackdropTemplate');m.legend:SetSize(500,344)
        m.legend:SetPoint('CENTER',m.map,'CENTER',0,0);m.legend:SetFrameLevel(m.map:GetFrameLevel()+20);m.legend:EnableMouse(true)
        m.legend:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8',edgeFile='Interface\\DialogFrame\\UI-DialogBox-Border',edgeSize=16})
        m.legend:SetBackdropColor(0.06,0.045,0.025,0.97);m.legend:Hide()
        U.Label(m.legend,Tr('Journey legend'),16,-16,410,'GameFontNormal')
        m.legend.icons={};m.legend.arrows={};m.legend.trails={}
        m.legend.journey=CreateFrame('Frame',nil,m.legend);m.legend.journey:SetAllPoints()
        m.legend.events=CreateFrame('Frame',nil,m.legend);m.legend.events:SetAllPoints()
        function m.legend:SelectPage(page)
            self.journey:SetShown(page=='journey');self.events:SetShown(page=='events')
            self.journeyTab:SetSelected(page=='journey');self.eventsTab:SetSelected(page=='events')
        end
        m.legend.journeyTab=U.Button(m.legend,Tr('Journey'),16,-39,100,function() m.legend:SelectPage('journey') end)
        m.legend.eventsTab=U.Button(m.legend,Tr('Events'),122,-39,100,function() m.legend:SelectPage('events') end)
        U.StyleSelection(m.legend.journeyTab);U.StyleSelection(m.legend.eventsTab)
        m.legend:SelectPage('journey')
        U.Label(m.legend.journey,Tr('Player arrow'),16,-76,208,'GameFontNormalSmall')
        U.Label(m.legend.journey,'Trail',262,-76,208,'GameFontNormalSmall')
        local legendEntries={}
        for _,kind in ipairs(eventKinds) do
            if kind=='instance' then
                legendEntries[#legendEntries+1]={kind=kind,instanceAction='enter',label=Tr('Instance entry')}
                legendEntries[#legendEntries+1]={kind=kind,instanceAction='exit',label=Tr('Instance exit')}
            else legendEntries[#legendEntries+1]={kind=kind,label=A.eventNames[kind]} end
        end
        local legendRows=math.ceil(#legendEntries/2)
        for i,entry in ipairs(legendEntries) do
            local x=16+math.floor((i-1)/legendRows)*246;local y=-78-((i-1)%legendRows)*28
            local holder=CreateFrame('Frame',nil,m.legend.events);holder:SetSize(20,20);holder:SetPoint('TOPLEFT',x,y)
            local icon=holder:CreateTexture(nil,'ARTWORK');icon:SetTexture(A.icons[entry.kind]);icon:SetAllPoints();A.InstanceDirection(holder,icon,entry)
            m.legend.icons[entry.instanceAction or entry.kind]=icon;U.Label(m.legend.events,entry.label,x+28,y-3,208,'GameFontHighlightSmall')
        end
        U.Label(m.legend.events,Tr('Click map icons for details; repeat to cycle overlapping events.'),16,-311,468,'GameFontDisableSmall'):SetWordWrap(true)
        for i,entry in ipairs({{Tr('Active / unknown'),'alive'},{'Flying','flight'},{'Dead','dead'},{'Ghost','ghost'},{Tr('In combat'),'alive',true},{Tr('Idle (90s at rest)'),'alive',false,'idle'},{'Gathering','alive',false,'gathering'}}) do
            local icon=m.legend.journey:CreateTexture(nil,'ARTWORK');icon:SetTexture('Interface\\Minimap\\MinimapArrow');icon:SetVertexColor(A.PlayerColor(entry[2],entry[3],entry[4]))
            icon:SetSize(20,20);icon:SetPoint('TOPLEFT',16,-98-(i-1)*26);m.legend.arrows[i]=icon
            U.Label(m.legend.journey,entry[1],44,-101-(i-1)*26,208,'GameFontHighlightSmall')
        end
        for i,entry in ipairs({{Tr('Recent travel'),0,false},{Tr('Older travel (1 hour)'),3600,false},{'Flight',0,true},{Tr('60% mount (Rare)'),0,false,60},{Tr('100% mount (Epic)'),0,false,100},{Tr('Dead / ghost'),0,false,nil,'dead'},{Tr('In combat'),0,false,nil,'alive',true}}) do
            local line=m.legend.journey:CreateTexture(nil,'ARTWORK');line:SetSize(25,3);line:SetPoint('TOPLEFT',262,-106-(i-1)*26)
            m.legend.trails[i]={texture=line,age=entry[2],flight=entry[3],mount=entry[4],state=entry[5],combat=entry[6]}
            U.Label(m.legend.journey,entry[1],294,-101-(i-1)*26,190,'GameFontHighlightSmall')
        end
        U.Label(m.legend.journey,Tr('Arrow: grey after 90s at rest; yellow while gathering.\nOrange marks combat. Instance visits hold at the entrance.'),16,-294,468,'GameFontDisableSmall'):SetWordWrap(true)
        function m.legend:RefreshTrails()
            for _,entry in ipairs(m.legend.trails) do
                local r,g,b,alpha=A.TrailColor(entry.age,0,j.db.settings.trailContrast,entry.flight,entry.mount,entry.state,entry.combat);entry.texture:SetColorTexture(r,g,b,alpha)
            end
        end
        m.legendButton=U.Button(m.journey,Tr('Legend'),0,0,65,function()
            m.legend:RefreshTrails()
            m.legend:SetShown(not m.legend:IsShown())
            m.legendButton:SetSelected(m.legend:IsShown())
        end)
        U.StyleSelection(m.legendButton)
        m.legend:SetScript('OnHide',function() m.legendButton:SetSelected(false) end)
        m.legendButton:ClearAllPoints();m.legendButton:SetPoint('TOPLEFT',m.journey,'TOPLEFT',857,-174)
        m.followPlayer=U.Button(m.journey,Tr('Follow player'),0,0,110,function() c:ToggleFollowPlayer() end);U.StyleSelection(m.followPlayer)
        m.followPlayer:ClearAllPoints();m.followPlayer:SetPoint('RIGHT',m.legendButton,'LEFT',-6,0)
        m.findPlayer=U.Button(m.journey,Tr('Find player'),0,0,100,function() c:FindPlayer() end)
        m.findPlayer:ClearAllPoints();m.findPlayer:SetPoint('RIGHT',m.followPlayer,'LEFT',-6,0)
        m.journey:SetScript('OnHide',function() m.legend:Hide() end)
        m.around=U.Button(m.journey,Tr('Around selected event'),456,-143,200,function() c:Around(false) end)
        m.around:SetScript('OnEnter',function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,'ANCHOR_TOP');GameTooltip:SetText(Tr('Around selected event'))
            GameTooltip:AddLine(Tr('Selects a one-hour window: 30 minutes before and 30 minutes after the selected event. Pauses playback.'),1,1,1,true)
            local e=c.selected and j:GetEvent(c.selected)
            if e then GameTooltip:AddLine(U.Date(math.max(0,e.at-1800))..' — '..U.Date(e.at+1800),1,0.82,0.14,true)
            else GameTooltip:AddLine(Tr('Select a timeline event or map marker first.'),0.6,0.6,0.6,true) end
            GameTooltip:Show()
        end)
        m.around:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
        m.around:SetScript('OnHide',function() if GameTooltip then GameTooltip:Hide() end end)
        m.footerBackground=U.FooterBackground(m.journey,shell)
        m.slider=CreateFrame('Slider',nil,m.journey,'OptionsSliderTemplate');m.slider:SetPoint('TOPLEFT',355,-618);m.slider:SetSize(545,18)
        m.slider.track=m.slider:CreateTexture(nil,'BACKGROUND')
        m.slider.track:SetPoint('TOPLEFT',2,-4);m.slider.track:SetPoint('BOTTOMRIGHT',-2,4)
        m.slider.track:SetColorTexture(0,0,0,1)
        m.slider:SetValueStep(1);m.slider:SetObeyStepOnDrag(true)
        for _,key in ipairs({'Low','High','Text'}) do local region=m.slider[key];if type(region)=='table' or type(region)=='userdata' then region:Hide() end end
        m.slider:SetScript('OnValueChanged',function(self,value)
            if self.syncing then return end;c:PausePlayback();c.follow=false
            c.at=c:PlaybackClock():Stamp(c.sliderStart+math.floor(value+0.5))
            c:SyncSlider()
            if c.scrubPending then return end
            if C_Timer and C_Timer.After then c.scrubPending=true;C_Timer.After(0.1,function() c.scrubPending=false;if m:IsVisible() then c:Journey() end end)
            else c:Journey() end
        end)
        m.slider:EnableMouseWheel(true)
        m.slider:SetScript('OnMouseWheel',function(_,delta) local clock=c:PlaybackClock();c:Seek(clock:Stamp(clock:Offset(c.at or c.last)+(delta>0 and 1 or -1),delta<0)) end)
        m.play=U.Button(m.journey,'',350,-671,24,function() c:TogglePlayback() end)
        m.play:SetSize(24,24)
        m.play.symbol=m.play:CreateTexture(nil,'OVERLAY');m.play.symbol:SetTexture('Interface\\ChatFrame\\ChatFrameExpandArrow')
        m.play.symbol:SetSize(14,16);m.play.symbol:SetPoint('CENTER',1,0)
        m.play.pauseBars={}
        for i=1,2 do
            local bar=m.play:CreateTexture(nil,'OVERLAY');bar:SetColorTexture(1,0.82,0.14,1)
            bar:SetSize(3,10);bar:SetPoint('CENTER',i==1 and -3 or 3,0);m.play.pauseBars[i]=bar
        end
        m.play:SetScript('OnEnter',function(self) if GameTooltip then GameTooltip:SetOwner(self,'ANCHOR_TOP');GameTooltip:SetText(self.tooltipText);GameTooltip:Show() end end)
        m.play:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
        c:SyncPlayButton()
        m.speeds={}
        for i,speed in ipairs({1,8,32,64,128,256}) do local rate=speed
            m.speeds[rate]=U.Button(m.journey,tostring(rate)..'x',380+(i-1)*47,-671,45,function() c:SetPlaybackSpeed(rate) end)
        end
        m.speeds[1]:SetEnabled(false)
        m.timeZoom=U.MenuButton(m.journey,Tr('This session'),792,-671,128,function()
            if not MenuUtil then return end
            MenuUtil.CreateContextMenu(m.timeZoom,function(_,root)
                for _,choice in ipairs({{Tr('All time'),false},{Tr('This session'),'session'},{Tr('3 hours'),10800},{Tr('1 hour'),3600},{Tr('15 minutes'),900}}) do
                    local label,span=choice[1],choice[2]
                    root:CreateButton(label,function() c:SetTimeWindow(label,span) end)
                end
            end)
        end)
        m.customSpeed=U.Field(m.journey,'',665,-650,47,7)
        m.customSpeed:SetJustifyH('RIGHT')
        m.customSpeed:SetTextInsets(2,5,0,0)
        m.customSpeed.fieldLabel:Hide()
        m.customSpeedUnit=U.Label(m.journey,'x',714,-677,16,'GameFontNormalSmall')
        m.customSpeed:SetText('1')
        m.customSpeed:SetScript('OnEnterPressed',function(self)
            if c:SetPlaybackSpeed(tonumber(self:GetText()))==false then
                c:Message(Tr('Enter a playback speed from 0.1 to 4096.'));self:SetText(tostring(c.playbackSpeed))
            end
            self:ClearFocus()
        end)
        m.customSpeed:SetScript('OnEscapePressed',function(self) self:SetText(tostring(c.playbackSpeed));self:ClearFocus() end)
        m.clock=U.Label(m.journey,'',350,-641,545,'GameFontHighlightSmall')
        m.clock:SetWordWrap(false)
        m.clock:SetHeight(14)
        m.sampleStatus=U.Label(m.journey,'',350,-656,545,'GameFontHighlightSmall')
        m.sampleStatus:SetWordWrap(false);m.sampleStatus:SetHeight(14)
        m.sampleStatus:SetTextColor(0.6,0.6,0.6)
        m.rangeDuration=U.Label(m.journey,'',0,0,260,'GameFontNormalSmall')
        m.rangeDuration:SetJustifyH('RIGHT')
        m.rangeDuration:ClearAllPoints();m.rangeDuration:SetPoint('TOPRIGHT',m.slider,'BOTTOMRIGHT',0,-5)
        U.Label(m.journey,Tr('Map icon size'),646,-594,92,'GameFontNormalSmall'):SetWordWrap(false)
        m.iconSize=CreateFrame('Slider',nil,m.journey,'OptionsSliderTemplate')
        m.iconSize:SetPoint('TOPLEFT',746,-591);m.iconSize:SetSize(110,18)
        m.iconSize.track=m.iconSize:CreateTexture(nil,'BACKGROUND')
        m.iconSize.track:SetPoint('TOPLEFT',2,-4);m.iconSize.track:SetPoint('BOTTOMRIGHT',-2,4)
        m.iconSize.track:SetColorTexture(0,0,0,1)
        m.iconSize:SetMinMaxValues(6,40);m.iconSize:SetValueStep(1);m.iconSize:SetObeyStepOnDrag(true)
        for _,key in ipairs({'Low','High','Text'}) do local region=m.iconSize[key];if type(region)=='table' or type(region)=='userdata' then region:Hide() end end
        local iconSize=ns.Atlas.Number(j.db.settings.iconSize,6,40) and j.db.settings.iconSize or 20
        m.iconSize:SetValue(iconSize)
        m.iconSizeValue=U.Label(m.journey,tostring(iconSize),868,-594,48,'GameFontHighlightSmall')
        m.iconSize:SetScript('OnValueChanged',function(_,value)
            if j.readOnly or ns.InitializationBlocked or not ns.Atlas.Number(value,6,40) then return end
            value=math.floor(value+0.5);j.db.settings.iconSize=value;m.iconSizeValue:SetText(tostring(value));c:Journey()
        end)
        U.Label(m.journey,Tr('Trail age contrast'),350,-594,118,'GameFontNormalSmall'):SetWordWrap(false)
        m.contrast=CreateFrame('Slider',nil,m.journey,'OptionsSliderTemplate')
        m.contrast:SetPoint('TOPLEFT',476,-591);m.contrast:SetSize(98,18)
        m.contrast.track=m.contrast:CreateTexture(nil,'BACKGROUND')
        m.contrast.track:SetPoint('TOPLEFT',2,-4);m.contrast.track:SetPoint('BOTTOMRIGHT',-2,4)
        m.contrast.track:SetColorTexture(0,0,0,1)
        for _,key in ipairs({'Low','High','Text'}) do local region=m.contrast[key];if type(region)=='table' or type(region)=='userdata' then region:Hide() end end
        m.contrast:SetMinMaxValues(0,100);m.contrast:SetValueStep(5);m.contrast:SetObeyStepOnDrag(true)
        local contrast=ns.Atlas.Number(j.db.settings.trailContrast,0,1) and j.db.settings.trailContrast or 0.75
        m.contrast:SetValue(contrast*100)
        m.contrastValue=U.Label(m.journey,math.floor(contrast*100+0.5)..'%',582,-594,44,'GameFontHighlightSmall')
        m.contrast:SetScript('OnEnter',function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,'ANCHOR_TOP');GameTooltip:SetText(Tr('Trail age contrast'))
            GameTooltip:AddLine(Tr('0%: uniform gold\n100%: strongest cooling and fading\nRecent: warm gold • Older: cool blue\nHalf cooled after 30 minutes.'),1,1,1,true)
            GameTooltip:Show()
        end)
        m.contrast:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
        m.contrast:SetScript('OnHide',function() if GameTooltip then GameTooltip:Hide() end end)
        m.contrast:SetScript('OnValueChanged',function(_,value)
            if j.readOnly or ns.InitializationBlocked or not ns.Atlas.Number(value,0,100) then return end
            value=math.floor(value/5+0.5)*5
            j.db.settings.trailContrast=value/100;m.contrastValue:SetText(value..'%')
            if m.legend:IsShown() then m.legend:RefreshTrails() end
            c:Journey()
        end)
        m.recordConfirm=CreateFrame('Frame',nil,m);m.recordConfirm:SetAllPoints();m.recordConfirm:SetFrameLevel(m:GetFrameLevel()+40);m.recordConfirm:EnableMouse(true);m.recordConfirm:Hide()
        local shade=m.recordConfirm:CreateTexture(nil,'BACKGROUND');shade:SetAllPoints();shade:SetColorTexture(0,0,0,0.45)
        local dialog=CreateFrame('Frame',nil,m.recordConfirm,'BackdropTemplate');dialog:SetSize(360,132);dialog:SetPoint('CENTER');dialog:EnableMouse(true)
        dialog:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8',edgeFile='Interface\\DialogFrame\\UI-DialogBox-Border',edgeSize=20});dialog:SetBackdropColor(0.09,0.065,0.035,1)
        U.Label(dialog,Tr('Stop recording your Journey?'),24,-26,312,'GameFontNormal')
        m.recordConfirm.yes=U.Button(dialog,Tr('Yes'),70,-82,95,function()
            j.trail:SetEnabled(false);m.record:SetChecked(j.db.settings.trail~=false);m.recordConfirm:Hide()
        end)
        m.recordConfirm.no=U.Button(dialog,Tr('No'),195,-82,95,function() m.recordConfirm:Hide() end)
        m.record=U.Check(m,Tr('Record Journey'),773,-91,140,function(value)
            if value then j.trail:SetEnabled(true)
            elseif j.db.settings.trail~=false then m.recordConfirm:Show() end
            m.record:SetChecked(j.db.settings.trail~=false)
        end)
        m.capacity=U.Label(m,Tr('Archive: calculating…'),42,-701,250,'GameFontDisableSmall');m.capacity:SetWordWrap(false)
        m.capacityHover=CreateFrame('Frame',nil,m);m.capacityHover:SetPoint('TOPLEFT',42,-699);m.capacityHover:SetSize(250,20)
        m.capacityHover:EnableMouse(true)
        local storageJob,storageDetail
        local function storageTooltip()
            if GameTooltip then
                GameTooltip:SetOwner(m.capacityHover,'ANCHOR_RIGHT');GameTooltip:SetText(m.capacity:GetText())
                GameTooltip:AddLine(storageDetail or Tr('Calculating estimated saved-data size…'),1,1,1,true);GameTooltip:Show()
            end
        end
        function c:RefreshStorage()
            if storageJob and storageJob.thread then return end
            storageJob=ns.AtlasSubzones.Queue(function(checkpoint)
                local title,detail=j:StorageStatus(checkpoint)
                return {title=title,detail=detail}
            end,function(ok,result)
                storageJob=nil
                m.capacity:SetText(ok and result.title or Tr('Archive: usage unavailable'))
                storageDetail=ok and result.detail or Tr('Could not estimate saved data.')
                if GameTooltip and GameTooltip:IsOwned(m.capacityHover) then storageTooltip() end
            end,m)
        end
        m.capacityHover:SetScript('OnEnter',function() storageTooltip();c:RefreshStorage() end)
        m.capacityHover:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
        -- Journey samples can grow without a new event. Only poll while visible.
        local storageElapsed,liveElapsed,trailElapsed=0,0,0
        m:SetScript('OnUpdate',function(_,elapsed)
            c:TickPlayback(elapsed)
            liveElapsed=liveElapsed+elapsed
            if liveElapsed>=0.2 then
                liveElapsed=0
                if c.revision~=j.revision then c:Refresh(true) end
            end
            trailElapsed=trailElapsed+elapsed
            if trailElapsed>=1 then
                trailElapsed=0
                if j.trail and c.trailRevision~=j.trail.revision then c:RefreshTrail() end
            end
            storageElapsed=storageElapsed+elapsed
            if storageElapsed>=30 then storageElapsed=0;c:RefreshStorage() end
        end)
        m.message=U.Label(m,'',342,-712,580,'GameFontHighlightSmall');m.message:SetWordWrap(false)
        m:SetScript('OnHide',function()
            ns.AtlasSubzones.Cancel(storageJob);storageJob=nil;storageElapsed=0
            c:PausePlayback();m.from:ClearFocus();m.to:ClearFocus();m.level:ClearFocus();m.search:ClearFocus()
            c.searchCache={};c.index=nil
            m.recordConfirm:Hide();m.legend:Hide()
            if GameTooltip then GameTooltip:Hide() end
        end)
        c.sessionRange=true;c.liveRange=true;c.follow=true
    end
    shell:RegisterSection('annals',{title=Tr("Adventurer's Annals"),icon='Interface\\Icons\\INV_Misc_PocketWatch_02',
        frameName='ForeverFieldbookAnnalsSection',help=HELP,build=build,onOpen=function()
            c:Refresh(true)
            c:RefreshStorage()
            if j.readOnly then c:Message(Tr('Unsupported or malformed Annals store: recording disabled; original data preserved.')) end
        end})
    return c
end
