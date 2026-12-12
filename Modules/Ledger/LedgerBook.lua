local _, ns = ...
local Tr=ns.Tr
local function textFont(base) return ns.TextSize and ns.TextSize:Font(base) or base end
-- Stored counterparties stay English; contact names inside them are not translated.
local function counterpartyLabel(value)
    if type(value)~="string" then return value end
    for _,prefix in ipairs({"Merchant: ","Trainer: "}) do
        if value:sub(1,#prefix)==prefix then return Tr(prefix)..value:sub(#prefix+1) end
    end
    return Tr(value)
end
local L,U,R=ns.Ledger,ns.AtlasUI,ns.LedgerReports
local date=L.Date
local trainingColors={available="ff80e680",unavailable="ffff8080",used="ff999999",unknown="ffffd100"}
local function learnedTraining(lesson)
    -- Match spellbook names and ranks, rather than resolving a name to an
    -- arbitrary spell ID. Knowing Rank 1 must not mark Rank 2 as learned.
    if lesson.costUnit=="training points" then return false end
    local modern=C_SpellBook and type(C_SpellBook.GetSpellBookItemName)=="function"
    local count=L.Read(modern and C_SpellBook.GetNumSpellBookSkillLines or GetNumSpellTabs)
    if not L.Integer(count,0,100) then return false end
    local bank=modern and Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or (BOOKTYPE_SPELL or "spell")
    for tab=1,count do
        local offset,slots
        if modern then
            local info=L.Read(C_SpellBook.GetSpellBookSkillLineInfo,tab)
            if type(info)=="table" and L.Public(info) then offset,slots=info.itemIndexOffset,info.numSpellBookItems end
        elseif type(GetSpellTabInfo)=="function" then
            local ok,_,_,start,size=pcall(GetSpellTabInfo,tab)
            if ok then offset,slots=start,size end
        end
        if L.Integer(offset,0,10000) and L.Integer(slots,0,1000) then
            for index=offset+1,offset+slots do
                local fn=modern and C_SpellBook.GetSpellBookItemName or GetSpellBookItemName
                if type(fn)=="function" then
                    local ok,name,rank=pcall(fn,index,bank)
                    if ok and L.Name(name) and name==lesson.name and L.Public(rank) then
                        rank=L.Name(rank) or ""
                        local wanted=lesson.rank or ""
                        if wanted=="" or wanted==rank or (wanted=="Passive" and rank=="") then return true end
                        local a,b=wanted:match("^Rank (%d+)$"),rank:match("^Rank (%d+)$")
                        if a and b and tonumber(b)>=tonumber(a) then return true end
                    end
                end
            end
        end
    end
    return false
end
local function trainingAvailability(lesson,currentLevel)
    if learnedTraining(lesson) then return "used",Tr("Learned by this character") end
    if lesson.availability=="used" then return "used",Tr("Already known when inspected") end
    local level=L.Read(UnitLevel,"player")
    if L.Integer(currentLevel,1,255) then level=math.max(L.Integer(level,1,255) and level or 0,currentLevel) end
    if L.Integer(level,1,255) and L.Integer(lesson.requiredLevel,1,255) then
        if level<lesson.requiredLevel then return "unavailable",Tr("Cannot learn yet: requires level ")..lesson.requiredLevel end
        for _,requirement in ipairs(lesson.requirements or {}) do
            if requirement~="Required level: "..lesson.requiredLevel then
                return "unknown",Tr("Current level requirement met; additional requirements must be met")
            end
        end
        return "available",Tr("Can learn at your current level")
    end
    return "unknown",Tr("Current level eligibility unknown")
end
local function trainingIcon(v)
    if L.Integer(v.icon,1,2147483647) then return v.icon end
    -- Older observations and reports have no retained texture. Cached artwork
    -- is display-only; resolving it never adds spell identity or new knowledge.
    local identifier=v.name..(v.rank~="" and "("..v.rank..")" or "")
    local icon=L.Read(C_Spell and C_Spell.GetSpellTexture,identifier)
    if not L.Integer(icon,1,2147483647) then icon=L.Read(C_Spell and C_Spell.GetSpellTexture,v.name) end
    return L.Integer(icon,1,2147483647) and icon or 134400
end
local function goodsMoney(n)
    if n==nil then return Tr(Tr("Unknown")) end
    if n==0 then return Tr("Free") end
    local parts={}
    local gold,silver,copper=math.floor(n/10000),math.floor(n/100)%100,n%100
    if gold>0 then parts[#parts+1]=gold.."g" end
    if silver>0 then parts[#parts+1]=silver.."s" end
    if copper>0 then parts[#parts+1]=string.format("%.4f",copper):gsub("0+$", ""):gsub("%.$", "").."c" end
    return table.concat(parts," ")
end
local function sortedKeys(t) local keys={};for k in pairs(t) do keys[#keys+1]=k end;table.sort(keys);return keys end
function ns.CreateLedgerBook(journal,tracking,shell,eventJournal)
    local state=journal.state
    state.query=L.Text(state.query,200,true) and state.query or "";state.roles=type(state.roles)=="table" and state.roles or {}
    state.currentZone=state.currentZone==true or nil
    state.offset=L.Integer(state.offset,0,L.MAX_CONTACTS) and state.offset or 0
    state.detail=({goods=true,training=true,services=true})[state.detail] and state.detail or "services"
    state.trainingSort=state.trainingSort=="name" and "name" or "level"
    state.trainingHidden=type(state.trainingHidden)=="table" and state.trainingHidden or {}
    local c={journal=journal,tracking=tracking,shell=shell,state=state,panels={}}
    c.mapPins=ns.CreateLedgerWorldPins(journal)
    function c:Message(text) self.main.message:SetText(L.Safe(text or "")) end
    function c:Menu(button,build)
        if MenuUtil and type(MenuUtil.CreateContextMenu)=="function" then MenuUtil.CreateContextMenu(button,build) end
    end
    function c:Filter() state.offset=0;state.contactScroll=0;self:Refresh() end
    function c:Reset(zone)
        for _,k in ipairs({"currentZone","subzone","knowledge","favourites","recipes","duplicates"}) do state[k]=nil end
        state.zone=zone;state.roles={};state.query="";state.offset=0;state.contactScroll=0
        if zone then
            state.selected=nil;state.sightingKey=nil;state.focus=nil;state.focusReported=nil;state.detailScroll=0
            self:ClosePanel()
            self.main.search:ClearFocus()
        else
            state.sort=nil;self.main.search:SetText("")
        end
        self:Refresh()
    end
    function c:DefaultDetail(e)
        local roles=journal:Roles(e)
        if roles.merchant or next(e.goods) then return "goods" end
        if roles.trainer or next(e.lessons) then return "training" end
        return "services"
    end
    function c:Select(id,match)
        local e=journal:Get(id);if not e then return end
        if state.selected~=id then state.sighting=1;state.sightingKey=nil end
        state.selected=id;state.focus=match and match.key;state.focusReported=match and match.reported
        state.detail=match and match.kind or self:DefaultDetail(e)
        state.detailScroll=0;self.main.details:SetVerticalScroll(0);self:Refresh()
    end
    function c:OpenAtUnit(unit)
        if not shell:IsSectionEnabled("merchants") then return false end
        local observed=L.Unit(unit);if not observed then return false end
        local e=journal:Get(journal.db.aliases[observed.guid])
        if not e then
            -- Browsing a unique remembered template does not bind this new GUID
            -- or merge stock from a different individual.
            for _,candidate in pairs(journal.db.contacts) do
                if candidate.npcID==observed.npcID and candidate.name==observed.name then
                    if e then return false end
                    e=candidate
                end
            end
        end
        if not e then return false end
        shell:ShowSection("merchants");self:ClosePanel();self:Reset();self:Select(e.id)
        local top=0
        for i,found in ipairs(self.rows) do
            if found.contact.id==e.id then top=self.contactTops[i] or 0;break end
        end
        state.contactScroll=top;self:Refresh();return true
    end
    function c:Sighting(index)
        local e=journal:Get(state.selected);local p=e and journal:Locations(e)[index]
        if not p then return end
        state.sightingKey=L.Key(p.reported==true,p.origin.source,p.origin.key);state.sighting=index;self:Refresh()
    end
    function c:Details(e,rich,detail)
        if not e then return Tr("Select a contact to view its notes.") end
        detail=detail or state.detail
        if detail=="services" then
            local lines={}
            local roles=journal:Roles(e)
            for _,group in ipairs({{"personal",Tr("Auto-recorded services")},{"manual",Tr("Your service labels")},{"reported",Tr("Reported services")}}) do
                local names={}
                for _,role in ipairs(L.roleOrder) do if roles[role]==group[1] then names[#names+1]=L.roles[role] end end
                if #names>0 then lines[#lines+1]=group[2]..": "..table.concat(names,", ") end
            end
            if e.note~="" then lines[#lines+1]=Tr("Personal notes: ")..e.note end
            if e.travelling then lines[#lines+1]=Tr("Marked as a travelling merchant in your notes.") end
            local retained=journal:ImportedNotes(e);if retained~="" then lines[#lines+1]=retained end
            if e.migrationIssue then lines[#lines+1]=e.migrationIssue end
            for speciality,o in pairs(e.specialities) do
                lines[#lines+1]=(o.method=="recorded" and Tr("Your speciality label: ") or Tr("Auto-recorded speciality: "))..speciality
            end
            if e.ambiguous then lines[#lines+1]=Tr("Identity unresolved: another contact shares this NPC template. Use Link identity after reviewing both records.") end
            for _,report in ipairs(e.reports) do
                lines[#lines+1]=string.format(Tr("Report from %s, observed %s, received %s"),report.identity.origin.source,date(report.identity.origin.at),date(report.received))
                if report.notes then lines[#lines+1]=Tr("Reported note: ")..report.notes end
            end
            if rich then
                for i,line in ipairs(lines) do
                    line=L.Safe(line)
                    local label,value=line:match("^([^:\n]+:)(.*)$")
                    lines[i]=label and ("|cff80d0ff"..label.."|r"..value) or line
                end
            end
            return table.concat(lines,'\n')
        end
        local training=detail=="training";local kind=training and "lessons" or "goods"
        local inspection=e[training and "trainerInspection" or "merchantInspection"]
        local lines={training and Tr(Tr("Observed Training")) or Tr("Known goods")}
        if not training then lines[#lines+1]=Tr("Historical observations") end
        if inspection then lines[#lines+1]=Tr("Latest inspection: ")..date(inspection.at).." • "..(inspection.complete and Tr("Readable, unfiltered") or Tr(inspection.reason)) end
        local rows={};local headings={};local trainingHeadings={};local offeringHeadings={};local muted={};local prices={};local styled={}
        for key,v in pairs(e[kind]) do rows[#rows+1]={value=v,key=key} end
        for _,report in ipairs(e.reports) do for _,v in ipairs(report[kind]) do
            -- Personal observations supersede identical reported training.
            -- Retain the report itself for provenance and forwarding.
            if not training or not e.lessons[v.key] then
                local receipt=report.factReceipts and report.factReceipts[L.Key(v.origin.source,v.origin.key)]
                rows[#rows+1]={value=v,key=v.key,reported=true,received=receipt and receipt.received or report.received}
            end
        end end
        local query=self.panel and self.panel==self.panels.catalogue and self.panel.query or ""
        if query~="" then
            local matches={}
            for _,offering in ipairs(journal:Index(e).offerings) do
                if offering.kind==detail and offering.text:find(query:lower(),1,true) then matches[offering.key]=true end
            end
            local filtered={}
            for _,row in ipairs(rows) do if matches[row.key] then filtered[#filtered+1]=row end end
            rows=filtered
        end
        if training then
            local filtered={}
            for _,row in ipairs(rows) do
                local availability=trainingAvailability(row.value,self.currentPlayerLevel)
                local category=availability=="used" and "known" or (availability=="available" and "available" or "unknown")
                if not state.trainingHidden[category] then filtered[#filtered+1]=row end
            end
            rows=filtered
        end
        table.sort(rows,function(a,b)
            if training then
                -- An explicit lesson sort applies across personal and reported
                -- rows, even when the contact was selected via a search match.
                local an,bn=a.value.name:lower(),b.value.name:lower()
                local al,bl=a.value.requiredLevel or math.huge,b.value.requiredLevel or math.huge
                if state.trainingSort=="name" and an~=bn then return an<bn end
                if al~=bl then return al<bl end
                if an~=bn then return an<bn end
                local ar,br=a.value.rank or "",b.value.rank or ""
                if ar~=br then
                    local ai,bi=tonumber(ar:match("%d+")) or math.huge,tonumber(br:match("%d+")) or math.huge
                    if ai~=bi then return ai<bi end
                    return ar<br
                end
                if a.key~=b.key then return a.key<b.key end
                if not a.reported~=not b.reported then return not a.reported end
                return L.Key(a.value.origin.source,a.value.origin.key)<L.Key(b.value.origin.source,b.value.origin.key)
            end
            local af=a.key==state.focus and not a.reported==not state.focusReported
            local bf=b.key==state.focus and not b.reported==not state.focusReported
            if af~=bf then return af end
            if not a.reported~=not b.reported then return not a.reported end
            return (a.value.name or ""):lower()<(b.value.name or ""):lower()
        end)
        for _,row in ipairs(rows) do
            local v=row.value
            local availability,availabilityLabel
            if training then availability,availabilityLabel=trainingAvailability(v,self.currentPlayerLevel) end
            lines[#lines+1]="\n"..(row.reported and Tr("REPORTED: ") or "")..(v.name or (Tr("Item #")..tostring(v.itemID)..Tr(" — metadata pending")))..
                (training and v.rank~="" and " ("..v.rank..")" or "")..(v.recipe and Tr(" • Recipe")..(v.profession and " / "..v.profession or "") or "")
            offeringHeadings[#lines]=row
            if rich and training then
                trainingHeadings[#lines]=v
                headings[#lines]="\n"..(row.reported and "|cff80cfff"..Tr("REPORTED: ").."|r" or "")..
                    "|T"..trainingIcon(v)..":18:18:0:0|t |c"..(trainingColors[availability] or trainingColors.unknown)..
                    L.Safe(v.name).."|r"..(v.rank~="" and " |cffb0b0b0("..L.Safe(v.rank)..")|r" or "")
            elseif rich and L.Integer(v.itemID,1,2147483647) then
                local icon=v.icon or L.Read(C_Item and C_Item.GetItemIconByID,v.itemID)
                local art=L.Integer(icon,1,2147483647) and ("|T"..icon..":18:18:0:0|t ") or ""
                local quality
                if C_Item and type(C_Item.GetItemInfo)=="function" then
                    local ok,_,_,q=pcall(C_Item.GetItemInfo,v.itemID)
                    if ok and L.Integer(q,0,8) then quality=q end
                end
                local color=quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
                local hex=color and color.hex
                if L.Public(hex) and type(hex)=="string" then hex=hex:gsub("^|c","") end
                local tint=L.Public(hex) and type(hex)=="string" and hex:match("^ff%x%x%x%x%x%x$") and hex or "ffffffff"
                headings[#lines]="\n"..(row.reported and Tr("REPORTED: ") or "").."|Hitem:"..v.itemID.."|h"..art.."|c"..tint..
                    L.Safe(v.name or (Tr("Item #")..v.itemID..Tr(" — metadata pending"))).."|r|h"..
                    (v.recipe and Tr(" • Recipe")..(v.profession and " / "..L.Safe(v.profession) or "") or "")
            end
            if rich and not headings[#lines] then headings[#lines]=L.Safe(lines[#lines]) end
            if training then
                lines[#lines+1]=availabilityLabel
                styled[#lines]="|c"..(trainingColors[availability] or trainingColors.unknown)..lines[#lines].."|r"
                local cost=v.costUnit=="copper" and goodsMoney(v.price) or tostring(v.price or Tr(Tr("Unknown")))..(v.costUnit=="training points" and Tr(" training points") or Tr(" (unit unknown)"))
                lines[#lines+1]=Tr("Price: ")..cost;prices[#lines]=v.costUnit=="copper"
                local requirements={Tr("Level ")..(v.requiredLevel or Tr("unknown"))}
                local seen={}
                for _,requirement in ipairs(v.requirements or {}) do
                    if requirement~="Required level: "..tostring(v.requiredLevel) and not seen[requirement] then
                        requirements[#requirements+1]=requirement;seen[requirement]=true
                    end
                end
                lines[#lines+1]=Tr("Required: ")..table.concat(requirements,", ")
                styled[#lines]="|cffffd100"..L.Safe(lines[#lines]).."|r"
                if v.category and v.category~="" then
                    lines[#lines+1]=Tr("Category: ")..v.category;styled[#lines]="|cff80cfff"..L.Safe(lines[#lines]).."|r"
                end
            else
                local price=goodsMoney(v.price)..(v.bundle==1 and Tr(" each") or v.bundle and " / "..v.bundle or Tr(" • Bundle size unknown"))
                if v.price and v.price>0 and v.bundle and v.bundle>1 then
                    price=price.." ("..goodsMoney(v.price/v.bundle).." "..Tr("ea")..")"
                end
                lines[#lines+1]=Tr("Price: ")..price;prices[#lines]=true
                if not v.stock or v.stock.state~="unlimited" then
                    lines[#lines+1]=Tr("Last observed stock: ")..L.StockLabel(v.stock).." • "..date(v.stockAt)..(v.notSeen and Tr(" • Not seen on the latest inspection") or "")
                elseif v.notSeen then lines[#lines+1]=Tr("Not seen on the latest inspection") end
                for _,cost in ipairs(v.costs or {}) do lines[#lines+1]=Tr("Last additional quoted cost: ")..cost.quantity.." × "..(cost.name or Tr(cost.kind).." #"..cost.id).." • "..date(v.costsAt) end
                if not v.costsKnown then lines[#lines+1]=Tr("Additional costs on latest inspection: unknown or partially readable") end
                -- An unusable (for example, higher-level) item can still be bought.
                -- Keep the native requirements below without inventing a purchase restriction.
                if v.purchasable==false and v.usable==true then lines[#lines+1]=Tr("Not purchasable when inspected; reason unknown unless displayed below") end
            end
            for _,requirement in ipairs(v.requirements or {}) do
                if not training then lines[#lines+1]=requirement end
            end
            if not rich then
                lines[#lines+1]=Tr("First: ")..date(v.first)..Tr(" • Last: ")..date(v.last).." • "..v.origin.source.." / "..Tr(v.origin.method)
                muted[#lines]=true
                if row.reported then lines[#lines+1]=Tr("Report received: ")..date(row.received);muted[#lines]=training end
            end
        end
        if #rows==0 then lines[#lines+1]=(query~="" or (training and next(state.trainingHidden)~=nil)) and Tr("No offerings match your search and filters.") or (training and Tr("No training recorded. Open a trainer to remember readable lessons.") or Tr("No goods recorded. Open this merchant to remember visible offerings.")) end
        local blocks={};local pending={}
        local function flush()
            if #pending>0 then blocks[#blocks+1]={text=table.concat(pending,"\n")};pending={} end
        end
        if rich then for i,line in ipairs(lines) do
            local safe=styled[i] or L.Safe(line)
            if prices[i] then
                local colors={g="ffffd100",s="ffc7c7cf",c="ffb87333"}
                safe=safe:gsub("(%d+%.?%d*)([gsc])",function(amount,unit) return amount.."|c"..colors[unit]..unit.."|r" end)
            end
            lines[i]=headings[i] or (muted[i] and "|cff888888"..safe.."|r" or safe)
            if i==1 then
                flush();blocks[#blocks+1]={text=safe,catalogueTitle=true}
            elseif headings[i] then flush();blocks[#blocks+1]={text=headings[i]:gsub("^\n",""),heading=true,lesson=trainingHeadings[i],offering=offeringHeadings[i]}
            else pending[#pending+1]=lines[i] end
        end;flush() end
        return table.concat(lines,'\n'),blocks
    end
    function c:GoodsReadArea(parent,x,y,width,height)
        local area,body=U.Scroll(parent,x,y,width,height)
        local function scroll(_,delta)
            local range=math.max(0,body:GetHeight()-area:GetHeight())
            area:SetVerticalScroll(math.max(0,math.min(range,area:GetVerticalScroll()-delta*32)))
        end
        -- The hyperlink-enabled body can receive wheel input instead of the
        -- template scroll frame. Route every row surface to the same viewport.
        area:SetScript("OnMouseWheel",scroll)
        body:EnableMouseWheel(true);body:SetScript("OnMouseWheel",scroll)
        local text=U.Label(body,"",0,0,width,"GameFontHighlightSmall");text:SetWordWrap(true);text:SetSpacing(3)
        body:SetHyperlinksEnabled(true)
        body:SetScript("OnHyperlinkEnter",function(self,link)
            local id=type(link)=="string" and tonumber(link:match("^item:(%d+)$"))
            if not L.Integer(id,1,2147483647) or not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_CURSOR");GameTooltip:SetHyperlink("item:"..id);GameTooltip:Show()
        end)
        local function hide() if GameTooltip then GameTooltip:Hide() end end
        body:SetScript("OnHyperlinkLeave",hide);body:SetScript("OnHide",hide)
        area.blocks={text};area.headingViews={};area.rows={}
        function area:HeadingView(index,label)
            local view=self.headingViews[index]
            if view then return view end
            view=CreateFrame("ScrollFrame",nil,body);view:EnableMouse(true)
            local canvas=CreateFrame("Frame",nil,view);view:SetScrollChild(canvas)
            canvas:EnableMouse(false)
            canvas:SetHyperlinksEnabled(false)
            local hover=CreateFrame("Frame",nil,view)
            hover:SetAllPoints(view);hover:EnableMouse(true)
            view.hover=hover
            view.icon=hover:CreateTexture(nil,"ARTWORK")
            view.icon:SetSize(40,40)
            view.icon:SetPoint("TOPLEFT",hover,"TOPLEFT",0,0)
            local iconHover=CreateFrame("Frame",nil,body)
            iconHover:SetAllPoints(view.icon);iconHover:EnableMouse(true)
            view.iconHover=iconHover
            local function showHeadingTooltip(owner)
                if not GameTooltip then return end
                local lesson=view.lesson
                if lesson then
                    local identifier=lesson.name..(lesson.rank~="" and "("..lesson.rank..")" or "")
                    local link=L.Read(C_Spell and C_Spell.GetSpellLink or GetSpellLink,identifier)
                    GameTooltip:SetOwner(owner,"ANCHOR_CURSOR")
                    if type(link)=="string" and link:match("|Hspell:%d+") then
                        GameTooltip:SetHyperlink(link)
                    else
                        GameTooltip:SetText(L.Safe(lesson.name)..(lesson.rank~="" and " ("..L.Safe(lesson.rank)..")" or ""))
                        GameTooltip:AddLine(Tr("Ability details are unavailable in the local spell cache."),1,1,1,true)
                    end
                    GameTooltip:Show()
                else
                    local link=label:GetText():match("|H(item:%d+)")
                    if link then body:GetScript("OnHyperlinkEnter")(owner,link)
                    else GameTooltip:SetOwner(owner,"ANCHOR_CURSOR");GameTooltip:SetText(L.Safe(view.offering and view.offering.value.name or Tr("Unknown offering"))) end
                end
                local row=view.offering
                if row then
                    local v=row.value
                    GameTooltip:AddLine(Tr("First: ")..date(v.first),0.75,0.75,0.75,true)
                    GameTooltip:AddLine(Tr("Last: ")..date(v.last),0.75,0.75,0.75,true)
                    GameTooltip:AddLine(L.Safe(v.origin.source.." / "..Tr(v.origin.method)),0.75,0.75,0.75,true)
                    if row.reported then GameTooltip:AddLine(Tr("Report received: ")..date(row.received),0.75,0.75,0.75,true) end
                end
                GameTooltip:Show()
            end
            view.ShowOfferingTooltip=showHeadingTooltip
            iconHover:SetScript("OnEnter",showHeadingTooltip)
            iconHover:SetScript("OnLeave",hide);iconHover:SetScript("OnHide",hide)
            iconHover:EnableMouseWheel(true)
            iconHover:SetScript("OnMouseWheel",scroll)

            view.canvas=canvas;self.headingViews[index]=view
            local function stop(self)
                self:SetScript("OnUpdate",nil);self:SetHorizontalScroll(0);hide()
                label:SetWidth(self:GetWidth())
            end
            view:SetScript("OnLeave",stop);view:SetScript("OnHide",function(self) stop(self);iconHover:Hide() end)
            view:SetScript("OnEnter",function(self)
                local distance=math.max(0,(self.contentWidth or self:GetWidth())-self:GetWidth())
                if distance==0 then return end
                label:SetWidth(self.contentWidth)
                local elapsed=0;local travel=distance/24
                self:SetScript("OnUpdate",function(_,dt)
                    elapsed=(elapsed+dt)%(2*travel+2)
                    local position
                    if elapsed<0.8 then position=0
                    elseif elapsed<0.8+travel then position=(elapsed-0.8)*24
                    elseif elapsed<2+travel then position=distance
                    else position=distance-(elapsed-2-travel)*24 end
                    self:SetHorizontalScroll(position)
                end)
            end)
            -- A stationary hit area owns hover; moving hyperlink text must not
            -- steal mouse focus or restart the scroll's initial pause.
            hover:SetScript("OnEnter",function(self)
                view:GetScript("OnEnter")(view)
                showHeadingTooltip(self)
            end)
            hover:SetScript("OnLeave",function() stop(view) end)
            hover:SetScript("OnHide",function() stop(view) end)
            view:EnableMouseWheel(true)
            view:SetScript("OnMouseWheel",scroll)
            hover:EnableMouseWheel(true)
            hover:SetScript("OnMouseWheel",scroll)
            return view
        end
        function area:SetContact(e,reset,detail)
            detail=detail or state.detail
            local rich=(detail=="goods" or detail=="training") and e~=nil
            local content,blocks=c:Details(e,rich,detail)
            if not rich or not blocks or #blocks==0 then blocks={{text=L.Safe(content)}} end
            local y,inset=0,0
            local rowCount,currentRow=0,nil
            local function finishRow()
                if currentRow then
                    -- Icons sit below the name, beside the detail text. Short
                    -- price-only entries must still advance past the icon.
                    y=math.max(y,currentRow.minimumBottom,currentRow.top+48)
                    currentRow:SetHeight(y-currentRow.top);currentRow=nil
                end
            end
            for i,block in ipairs(blocks) do
                local label=self.blocks[i]
                if not label then label=U.Label(body,"",0,0,width,"GameFontHighlightSmall");self.blocks[i]=label end
                local fontName=block.catalogueTitle and "GameFontNormalLarge" or (block.heading and "GameFontNormal" or "GameFontHighlightSmall")
                label:SetFontObject(textFont(fontName))
                -- SetFont overrides survive SetFontObject. Always size from the
                -- shared base font, never from this reused label's current size.
                local base=textFont(_G[fontName])
                if base and type(base.GetFont)=="function" then
                    local path,size,flags=base:GetFont()
                    if type(path)=="string" and type(size)=="number" then
                        label:SetFont(path,block.catalogueTitle and 20 or (size+(block.heading and 2 or 0)+(rich and 1 or 0)),flags)
                    end
                end
                -- Leave the header's right edge clear for the training filters.
                label:SetWidth(i==1 and detail=="training" and width-30 or width)
                label:SetTextColor(1,1,1);label:SetWordWrap(not block.heading);label:SetSpacing(3)
                if block.catalogueTitle then label:SetTextColor(1,0.82,0);label:SetWordWrap(false) end
                label:SetText(block.text);label:Show()
                if block.heading then
                    finishRow()
                    y=y+8
                    local view=self:HeadingView(i,label);view.lesson=block.lesson;view.offering=block.offering
                    rowCount=rowCount+1
                    local row=self.rows[rowCount]
                    if not row then
                        row=CreateFrame("Button",nil,body,"BackdropTemplate");self.rows[rowCount]=row
                        row:SetFrameLevel(body:GetFrameLevel()+6)
                        ns.FieldbookUI.StyleMenuRow(row)
                        row.divider=ns.FieldbookUI.EntryDivider(row,1,width)
                        row:EnableMouseWheel(true);row:SetScript("OnMouseWheel",scroll)
                        row:SetScript("OnEnter",function(owner)
                            owner.view:GetScript("OnEnter")(owner.view)
                            owner.view.ShowOfferingTooltip(owner)
                        end)
                        row:SetScript("OnLeave",function(owner) owner.view:GetScript("OnLeave")(owner.view) end)
                        row:SetScript("OnHide",hide)
                    end
                    row.view=view;row.top=y-4;row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-row.top);row:SetWidth(width);row:Show()
                    for _,line in ipairs(row.divider) do line:SetShown(rowCount>1) end
                    currentRow=row
                    view:SetScript("OnUpdate",nil);view:SetHorizontalScroll(0)
                    local icon=block.text:match("|T(%d+):18:18:0:0|t ")
                    inset=icon and 46 or 0
                    local beside=detail=="goods" and icon~=nil
                    local headingInset=beside and inset or 0
                    local visibleWidth=width-headingInset
                    view.icon:SetTexture(icon and tonumber(icon) or nil)
                    view.icon:SetShown(icon~=nil);view.iconHover:SetShown(icon~=nil)
                    label:SetText((block.text:gsub("|T%d+:18:18:0:0|t ","",1)))
                    label:SetParent(view.canvas);label:ClearAllPoints();label:SetPoint("TOPLEFT",0,-1)
                    label:SetWidth(0)
                    local measured=label:GetUnboundedStringWidth()
                    if type(measured)~="number" then measured=label:GetStringWidth() end
                    local fullWidth=math.max(visibleWidth,type(measured)=="number" and math.ceil(measured)+1 or visibleWidth)
                    label:SetWidth(visibleWidth)
                    -- Keep the resting label constrained so WoW adds an ellipsis.
                    -- Expand to its full text width only during mouseover scrolling.
                    view.contentWidth=fullWidth
                    local lineHeight=math.max(20,label:GetStringHeight())
                    view:ClearAllPoints();view:SetPoint("TOPLEFT",headingInset,-y);view:SetSize(visibleWidth,lineHeight)
                    view.hover:ClearAllPoints()
                    view.hover:SetPoint("TOPLEFT",view,"TOPLEFT",0,0)
                    view.hover:SetPoint("BOTTOMRIGHT",view,"BOTTOMRIGHT",0,0)
                    view.canvas:SetSize(fullWidth,lineHeight);view:Show();view:UpdateScrollChildRect()
                    view.icon:ClearAllPoints()
                    if beside then
                        view.icon:SetParent(row);view.icon:SetPoint("TOPLEFT",0,-4)
                    else
                        view.icon:SetParent(view.hover);view.icon:SetPoint("TOPLEFT",view.hover,"TOPLEFT",0,-lineHeight-5)
                    end
                    y=y+lineHeight+(detail=="goods" and 2 or 5)
                    currentRow.minimumBottom=beside and (row.top+4+view.icon:GetHeight()+5)
                        or y+(icon and view.icon:GetHeight()+5 or 0)
                else
                    if self.headingViews[i] then self.headingViews[i]:Hide() end
                    label:SetParent(body);label:ClearAllPoints();label:SetPoint("TOPLEFT",inset,-y);label:SetWidth(width-inset)
                    y=y+label:GetStringHeight()+5
                end
            end
            finishRow()
            for i=rowCount+1,#self.rows do self.rows[i]:Hide() end
            for i=#blocks+1,#self.blocks do self.blocks[i]:Hide();if self.headingViews[i] then self.headingViews[i]:Hide() end end
            body:SetHeight(math.max(height,y+12))
            if reset then self:SetVerticalScroll(0) end
            self:UpdateScrollChildRect();self:RefreshScrollBar()
        end
        area.text=text;return area
    end
    function c:ClosePanel()
        for _,p in pairs(self.panels) do p:Hide();for _,input in ipairs(p.inputs or {}) do input:ClearFocus() end end
        self.main.directory:Show();self.panel=nil
        for _,button in ipairs(self.main.catalogueHiddenButtons or {}) do button:Show() end
        self.main.contactList:Show()
        self.main.contactList.topFade:Show();self.main.contactList.bottomFade:Show()
        self.switchingSearch=true;self.main.search:SetText(state.query);self.switchingSearch=nil
        self:UpdateDetailToggles()
    end
    function c:Panel(key,title)
        self:ClosePanel();local p=self.panels[key]
        if not p then
            p=CreateFrame("Frame",nil,self.main);p:SetPoint("TOPLEFT",38,-90);p:SetSize(260,615)
            p.title=U.Label(p,title,4,-4,245,"GameFontNormalSmall")
            if key~="catalogue" and key~="cashFlow" then p.back=U.Button(p,Tr("Back to contacts"),4,-584,250,function() c:ClosePanel() end) end
            self.panels[key]=p
        end
        if key=="catalogue" then
            p:ClearAllPoints();p:SetPoint("TOPLEFT",42,-170);p:SetSize(250,528)
            for _,button in ipairs(self.main.catalogueHiddenButtons or {}) do button:Hide() end
            self.main.contactList:Hide()
            self.main.contactList.topFade:Hide();self.main.contactList.bottomFade:Hide()
        else self.main.directory:Hide() end
        self.panel=p;p:Show();self:UpdateDetailToggles();return p
    end
    function c:RemoveContact()
        local e=journal:Get(state.selected);if not e or journal.readOnly then return end
        self:ClosePanel()
        local p=self.panels.remove
        if not p then
            p=ns.FieldbookUI.DeletePanel(self.main,shell,Tr("Delete Ledger contact"))
            self.panels.remove=p
            p:HookScript("OnHide",function(self)
                if c.panel==self then
                    c.panel=nil;c.main.directory:Show();c:UpdateDetailToggles()
                end
            end)
        end
        p.contact,p.entry=e.id,e
        self.main.directory:Hide();self.panel=p;self:UpdateDetailToggles()
        p:Open(string.format(Tr("Remove %s from the Ledger?"),e.name).."\n\n"..Tr("This deletes this contact’s saved goods, training, locations, notes and imported reports from the active journal.").."\n\n"..Tr("Future interactions can record this contact again. This does not blacklist the NPC."),function()
            if journal.readOnly then return nil,Tr("Newer Ledger schema is read-only.") end
            if state.selected~=p.contact or journal:Get(p.contact)~=p.entry then return nil,Tr("Selection changed; nothing deleted.") end
            tracking:Forget(p.contact)
            local ok,err=journal:Remove(p.contact)
            if ok then c:ClosePanel();c:Refresh();c:Message(Tr("Contact removed. A future interaction can record it again.")) end
            return ok,err
        end)
    end
    function c:Notes()
        if self.panel and self.panel==self.panels.notes then self:ClosePanel();return end
        local e=journal:Get(state.selected);if not e then return end
        local p=self:Panel("notes",Tr("Personal / access notes"))
        p.back:SetText(Tr("Back"))
        if not p.edit then
            p.edit,p.scroll=U.TextArea(p,9,-32,217,322,4000);p.inputs={p.edit}
            function p:Matches(note,roles,travelling)
                if note~=self.baselineNote then return false end
                if (travelling==true)~=(self.baselineTravelling==true) then return false end
                for role in pairs(roles) do if not self.baselineRoles[role] then return false end end
                for role in pairs(self.baselineRoles) do if not roles[role] then return false end end
                return true
            end
            function p:Load(e)
                self.contact=e.id;self.baselineEntry=e;self.baselineNote=e.note;self.baselineRoles={};self.roles={}
                self.baselineTravelling=e.travelling;self.travelling=e.travelling
                self.travellingButton:SetText(self.travelling and Tr("Travelling merchant: Yes") or Tr("Travelling merchant: No"))
                for role in pairs(e.manualRoles) do self.baselineRoles[role]=true;self.roles[role]=true end
                self.edit:SetText(e.note);self.speciality:SetText("");self:RefreshRoles()
            end
            U.Label(p,Tr("Manual service / speciality"),4,-375,240,"GameFontNormalSmall")
            function p:RefreshRoles()
                local names={}
                for _,role in ipairs(L.roleOrder) do if self.roles[role] then names[#names+1]=L.roles[role] end end
                self.role:SetText(#names==0 and Tr("Choose services") or table.concat(names,", "))
            end
            p.role=U.MenuButton(p,Tr("Choose services"),4,-398,250,function(self)
                c:Menu(self,function(_,root)
                    root:SetScrollMode(420)
                    for _,role in ipairs(L.roleOrder) do local k=role
                        root:CreateCheckbox(L.roles[k],function() return p.roles[k]==true end,function()
                            p.roles[k]=not p.roles[k] or nil;p:RefreshRoles()
                        end)
                    end
                end)
            end)
            p.speciality=U.Edit(p,10,-438,230,160);p.inputs[#p.inputs+1]=p.speciality
            U.Label(p,Tr("Optional speciality; explicitly your annotation."),4,-466,245,"GameFontDisableSmall")
            p.travellingButton=U.Button(p,Tr("Travelling merchant: No"),4,-488,250,function()
                p.travelling=not p.travelling or nil
                p.travellingButton:SetText(p.travelling and Tr("Travelling merchant: Yes") or Tr("Travelling merchant: No"))
            end)
            p.travellingButton:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_LEFT");GameTooltip:SetText(Tr("Travelling merchant"))
                GameTooltip:AddLine(Tr("Save a personal note that this merchant travels. The Ledger groups sightings in the same zone automatically."),1,1,1,true)
                GameTooltip:Show()
            end)
            p.travellingButton:SetScript("OnLeave",function() GameTooltip:Hide() end)
            p.save=U.Button(p,Tr("Save"),4,-514,122,function()
                local current=journal:Get(p.contact)
                if current~=p.baselineEntry or not current or not p:Matches(current.note,current.manualRoles,current.travelling) then
                    c:Message(Tr("Saved notes changed. Your draft is retained; copy it before reloading saved notes."));return
                end
                local ok,err=journal:Annotate(p.contact,p.edit:GetText(),p.roles,p.speciality:GetText(),p.travelling==true)
                c:Message(ok and Tr("Personal notes saved.") or err);if ok then p:Load(current);c:ClosePanel() end
            end)
            U.Button(p,Tr("Reload saved notes"),132,-514,122,function()
                local current=journal:Get(p.contact);if current then p:Load(current) end
            end)
        end
        if p.contact~=e.id or p:Matches(p.edit:GetText(),p.roles,p.travelling) and p.speciality:GetText()=="" then p:Load(e) end
    end
    function c:Manual()
        local p=self:Panel("manual",Tr("Record a contact manually"))
        if not p.name then
            U.Label(p,Tr(Tr("Name")),4,-39,240,"GameFontNormalSmall");p.name=U.Edit(p,10,-61,230,160)
            U.Label(p,Tr("Displayed NPC sublabel"),4,-101,240,"GameFontNormalSmall");p.sublabel=U.Edit(p,10,-123,230,160)
            U.Label(p,Tr("Creates a labelled manual record without goods, service claims or invented coordinates. Add roles and access notes afterwards."),4,-173,240,"GameFontHighlightSmall")
            U.Button(p,Tr(Tr("Record contact")),4,-285,250,function()
                local e,err=journal:Manual({name=p.name:GetText(),sublabel=p.sublabel:GetText()})
                if e then c:ClosePanel();c:Reset();c:Select(e.id);c:Notes() else c:Message(err) end
            end);p.inputs={p.name,p.sublabel}
        end
    end
    function c:Identity()
        local e=journal:Get(state.selected);if not e then return end
        local p=self:Panel("identity",Tr("Resolve contact identity"))
        if not p.choice then
            p.description=U.ReadArea(p,7,-35,221,265)
            p.choice=U.Button(p,Tr("Choose the same contact"),4,-327,250,function(self)
                c:Menu(self,function(_,root)
                    root:SetScrollMode(420);local source=journal:Get(p.contact)
                    for _,row in ipairs(journal:List({})) do local target=row.contact
                        if source and target.id~=source.id and (not source.npcID or not target.npcID or source.npcID==target.npcID) then
                            local id=target.id;local location=journal:Locations(target)[1]
                            root:CreateButton(target.name.." • "..(location and location.zone or Tr("Unknown zone")).." • "..id,function()
                                p.destination=id;p.choice:SetText(target.name.." • "..id)
                                p.description:SetText(Tr("You are identifying these two records as the same individual contact:\n\n")..source.name.." • "..source.id.."\n"..target.name.." • "..target.id..
                                    Tr("\n\nTheir personal observations will be combined, preserving the newest quoted stock and earliest observation of each offering. Reported facts remain reported. Notes are combined. Use this only when you recognize the same individual; a matching name or NPC template is insufficient."),true)
                            end)
                        end
                    end
                end)
            end)
            U.Button(p,Tr("Confirm same individual"),4,-476,250,function()
                if not p.destination then c:Message(Tr("Choose the other record first."));return end
                local e,err=journal:Link(p.contact,p.destination)
                if e then
                    for _,visit in pairs(tracking.visits) do if visit.contact==p.contact or visit.contact==p.destination then
                        -- Close old visit contexts. The next readable interface update starts a fresh inspection.
                        visit.closed=true
                    end end
                    for _,job in pairs(tracking.pending) do if job.contact==p.contact then job.contact=e.id end end
                    for kind,visit in pairs(tracking.visits) do if visit.closed then tracking.visits[kind]=nil;tracking:Begin(kind) end end
                    c:ClosePanel();c:Reset();c:Select(e.id);c:Message(Tr("Identity linked by your explicit annotation; reports remain reported."))
                else c:Message(err) end
            end)
        end
        p.contact=e.id;p.destination=nil;p.choice:SetText(Tr("Choose the same contact"))
        p.description:SetText(Tr("Choose an earlier record if you recognize this NPC. Confirming combines the two contacts’ goods, notes and locations.\n\nYou can also link a personal encounter to an imported report. The report keeps its original source."),true)
    end
    function c:UpdateDetailToggles()
        if self.main.cashFlowButton then self.main.cashFlowButton:SetSelected(self.panel~=nil and self.panel==self.panels.cashFlow) end
        for key,button in pairs(self.main.detailButtons or {}) do
            if button.SetSelected then
                local active=self.panel~=nil and ((key=="services" and self.panel==self.panels.notes) or
                    (self.panel==self.panels.catalogue and self.panel.kind==key))
                button:SetSelected(active)
            end
        end
    end
    function c:RefreshCashFlow()
        local p=self.panels.cashFlow
        if not p or self.panel~=p or not self.main or not self.main:IsVisible() then return end
        local function money(value,amountColour)
            local text=value==0 and "0c" or goodsMoney(value)
            local colours={g="ffffd100",s="ffc7c7cf",c="ffb87333"}
            return (text:gsub("([gsc])",function(unit)
                return "|c"..colours[unit]..unit.."|r"..(amountColour and "|c"..amountColour or "")
            end))
        end
        local cash=ForeverFieldbookLedgerDB and ForeverFieldbookLedgerDB.cashFlow or {}
        local income,expense=cash.income or 0,cash.expense or 0
        local net=income-expense
        p.character:SetText(L.Safe(L.Player()))
        local lines={
            "|cff80e680"..Tr("Gold in:").."|r "..money(income),
            "|cffff8080"..Tr("Gold out:").."|r "..money(expense),
            "|cff71d5ff"..Tr("Net change:").."|r "..(net<0 and "-" or "")..money(math.abs(net)),"",
            Tr("All observed balance changes are recorded. Login differences from the last saved balance appear as discrepancies, including changes while this addon was disabled. Other sources remain unverified unless identified."),"",
            "|cffffd100"..Tr("Recent activity").."|r"}
        if #(cash.entries or {})==0 then lines[#lines+1]=Tr("No gold changes recorded yet.") end
        local header=table.concat(lines,"\n")
        local transactions,keys={},{}
        local matches=0
        local query=(p.search:GetText() or ""):lower()
        for _,entry in ipairs(cash.entries or {}) do
            local stamp=L.Safe(date(entry.at))
            if entry.last and entry.last~=entry.at then stamp=stamp.." – "..L.Safe(date(entry.last)) end
            local iso=L.Read(_G.date,"%Y-%m-%d %H:%M",entry.at) or ""
            if entry.last then iso=iso.." "..(L.Read(_G.date,"%Y-%m-%d %H:%M",entry.last) or "") end
            local party=entry.source=="loot" and ((entry.context and Tr(entry.context) or Tr("Looted cash"))..(entry.counterparty and (" — "..entry.counterparty) or "")) or entry.source=="discrepancy" and Tr("Login balance discrepancy")
                or (entry.counterparty and counterpartyLabel(entry.counterparty)) or (entry.context and Tr("Purchase / training")) or (entry.amount>0 and Tr("Unidentified income") or Tr("Unidentified expenditure"))
            local searchable=(stamp.." "..iso.." "..(entry.context or "").." "..party):lower()
            if (not p.direction or (p.direction=="income" and entry.amount>0) or (p.direction=="expense" and entry.amount<0))
                and searchable:find(query,1,true) then
                matches=matches+1
                lines={}
                local firstLine=1
                lines[#lines+1]="|cffffffff"..stamp.."|r\n"..(entry.amount>0 and "|cff80e680+" or "|cffff8080-")..money(math.abs(entry.amount),entry.amount>0 and "ff80e680" or "ffff8080").."|r  •  "..(entry.amount>0 and "|cff80e680"..Tr("Balance:").."|r " or "|cffff8080"..Tr("Balance:").."|r ").."|cffffffff"..money(entry.balance,"ffffffff").."|r"
                lines[#lines+1]="|cff71d5ff"..(entry.amount>0 and Tr("From: ") or Tr("To: ")).."|r"..L.Safe(party)
                if entry.context and entry.source~="loot" and entry.source~="discrepancy" then lines[#lines+1]="|cff71d5ff•|r |cffffffff"..L.Safe(Tr(entry.context)).."|r" end
                if entry.source=="discrepancy" then lines[#lines+1]="|cffffd100"..Tr("Login balance discrepancy").."|r\n"..Tr("Previously recorded: ")..money(entry.previousBalance or 0) end
                if entry.source=="loot" then lines[#lines+1]=L.Safe(entry.context and Tr(entry.context) or Tr("Looted cash")).." • "..tostring(entry.lootCount or 1)..Tr(" collections") end
                transactions[#transactions+1]=table.concat(lines,"\n",firstLine,#lines)
                keys[#keys+1]=entry
            end
        end
        if matches==0 and #(cash.entries or {})>0 then
            lines[#lines+1]=Tr("No activity matches your search and filter.")
            header=header.."\n"..lines[#lines]
        end
        local function size(value,depth)
            if type(value)=="string" then return #string.format("%q",value) end
            if type(value)~="table" then return #tostring(value) end
            local bytes=3+depth
            for key,item in pairs(value) do bytes=bytes+depth+size(key,depth+1)+size(item,depth+1)+8 end
            return bytes
        end
        local bytes=size(cash,0)
        local usage=bytes>=1048576 and string.format("%.2f MB",bytes/1048576) or string.format("%.1f KB",bytes/1024)
        p.usage:SetText(string.format(Tr("%d rows • ~%s saved\nOngoing history • No row limit"),#(cash.entries or {}),usage))
        local filter=query..":"..tostring(p.direction)
        if p.read.filter~=filter then p.read.first=1;p.read.keys=nil;p.read.filter=filter end
        p.read:SetTransactions(header,transactions,keys)
    end
    function c:CashFlow()
        if self.panel and self.panel==self.panels.cashFlow then self:ClosePanel();return end
        local p=self:Panel("cashFlow",Tr("Cash Flow"))
        p.title:Hide()
        p:SetHeight(646)
        if not p.read then
            p.character=ns.FieldbookUI.EntryCount(p)
            p.character:ClearAllPoints();p.character:SetPoint("TOPLEFT",self.main,"TOPLEFT",37,-88)
            p.usage=U.Label(p,"",4,-614,250,"GameFontDisableSmall")
            p.usage:SetWordWrap(true)
            p.search=U.Search(p,32,-20,168,200)
            p.search:HookScript("OnTextChanged",function() c:RefreshCashFlow();if p.read then p.read:SetVerticalScroll(0) end end)
            p.inputs={p.search}
            p.filters=ns.FieldbookUI.FilterButton(p,206,-20,function(button)
                p.search:ClearFocus()
                c:Menu(button,function(_,root)
                    root:CreateTitle(Tr("Cash Flow"))
                    for _,choice in ipairs({{"all",Tr("All activity")},{"income",Tr("Gold in")},{"expense",Tr("Gold out")}}) do
                        local key=choice[1]
                        root:CreateButton(choice[2],function() p.direction=key~="all" and key or nil;c:RefreshCashFlow();p.read:SetVerticalScroll(0) end)
                    end
                end)
            end,function() p.direction=nil;c:RefreshCashFlow() end)
            local body
            p.read,body=U.ReadArea(p,4,-65,228,506)
            p.fadeHost=CreateFrame("Frame",nil,p);p.fadeHost:SetAllPoints(self.main)
            U.ContactListFades(p.read,shell,p.fadeHost,42,-155)
            -- This view assembles its own colour markup and escapes dynamic names.
            -- The ordinary ReadArea setter escapes all pipes for untrusted prose.
            function p.read:SetText(text,reset)
                self.text:SetText(text)
                body:SetHeight(math.max(506,self.text:GetStringHeight()+12))
                if reset then self:SetVerticalScroll(0) end
                self:UpdateScrollChildRect();self:RefreshScrollBar()
            end
            p.read.transactionRows={}
            p.read.header=U.Label(body,"",0,0,228,"GameFontHighlightSmall")
            p.read.header:SetWordWrap(true);p.read.header:SetSpacing(3)
            local pageSize=25
            p.page=U.Label(p,"",72,-584,100,"GameFontHighlightSmall")
            p.page:SetWordWrap(false);p.page:SetJustifyH("CENTER")
            p.previous=U.Button(p,Tr("Newer"),4,-579,64,function() p.read:TurnPage(-1) end)
            p.next=U.Button(p,Tr("Older"),172,-579,64,function() p.read:TurnPage(1) end)
            function p.read:TurnPage(direction)
                self.first=math.max(1,math.min(math.max(1,#(self.transactions or {})),(self.first or 1)+direction*pageSize))
                self.keys=nil
                self:SetTransactions(self.headerText,self.transactions,self.transactionKeys)
                self:SetVerticalScroll(0)
            end
            function p.read:SetTransactions(header,transactions,keys)
                local first=self.first or 1
                local anchor=(first>1 or self:GetVerticalScroll()>0) and self.keys and self.anchor
                if anchor and keys then for i,key in ipairs(keys) do if key==anchor then first=i;break end end end
                first=math.max(1,math.min(first,math.max(1,#transactions)))
                self.first,self.keys,self.transactionKeys=first,keys,keys
                self.anchor=keys and keys[first]
                self.headerText,self.transactions=header,transactions
                local last=math.min(#transactions,first+pageSize-1)
                p.page:SetText(#transactions==0 and Tr("0 entries") or (first.."-"..last.." / "..#transactions))
                p.previous:SetEnabled(first>1);p.next:SetEnabled(last<#transactions)
                self.text:Hide()
                self.header:SetText(header)
                local y=self.header:GetStringHeight()+12
                for index=first,last do
                    local i,text=index-first+1,transactions[index]
                    local row=self.transactionRows[i]
                    if not row then
                        row=CreateFrame("Frame",nil,body);row:SetWidth(228)
                        row.text=U.Label(row,"",0,0,228,"GameFontHighlightSmall")
                        row.text:SetWordWrap(true);row.text:SetSpacing(3)
                        row.dividerHost=CreateFrame("Frame",nil,row)
                        row.dividerHost:SetSize(228,1)
                        row.divider=ns.FieldbookUI.EntryDivider(row.dividerHost,0,228)
                        self.transactionRows[i]=row
                    end
                    row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y)
                    row.text:SetText(text)
                    row.text:SetTextColor(1,1,1)
                    local height=row.text:GetStringHeight()+16
                    row:SetHeight(height)
                    row.dividerHost:ClearAllPoints()
                    row.dividerHost:SetPoint("TOPLEFT",row,"TOPLEFT",0,-height+8)
                    row:Show();y=y+height
                end
                for i=math.max(0,last-first+1)+1,#self.transactionRows do self.transactionRows[i]:Hide() end
                body:SetHeight(math.max(506,y+4))
                self:UpdateScrollChildRect();self:RefreshScrollBar()
            end
        end
        self:RefreshCashFlow()
    end
    function c:HasOfferings(e,kind)
        if not e then return false end
        for _,offering in ipairs(journal:Index(e).offerings) do
            if offering.kind==kind then return true end
        end
        return false
    end
    function c:Catalogue(kind)
        kind=kind or (state.detail=="training" and "training" or "goods")
        if self.panel and self.panel==self.panels.catalogue and self.panel.kind==kind then self:ClosePanel();return end
        if not self:HasOfferings(journal:Get(state.selected),kind) then return end
        local query=self.panel==self.panels.catalogue and self.panel and self.panel.query or ""
        state.detail=kind
        local p=self:Panel("catalogue",kind=="training" and Tr(Tr("Observed Training")) or Tr("Known Goods"))
        p.kind=kind;p.title:Hide()
        p.query=query
        self.switchingSearch=true;self.main.search:SetText(query);self.switchingSearch=nil
        if not p.read then
            p.read=self:GoodsReadArea(p,0,-4,228,524)
            -- Reserve the scrollbar's top corner for the training controls.
            if p.read.ScrollBar then
                p.read.ScrollBar:ClearAllPoints()
                p.read.ScrollBar:SetPoint("TOPLEFT",p.read,"TOPRIGHT",4,-40)
                p.read.ScrollBar:SetPoint("BOTTOMLEFT",p.read,"BOTTOMRIGHT",4,16)
            end
            -- Match the full-page parchment coordinates while inheriting the
            -- catalogue's visibility, so its fades disappear with the panel.
            p.fadeHost=CreateFrame("Frame",nil,p);p.fadeHost:SetAllPoints(self.main)
            U.ContactListFades(p.read,shell,p.fadeHost,42,-174)
        end
        if not p.sort then
            p.title:SetWidth(218)
            p.sort=U.Button(p,"",228,-4,22,function(button)
                c:Menu(button,function(_,root)
                    root:CreateTitle(Tr("Sort training by"))
                    for _,choice in ipairs({{"level",Tr("Level")},{"name",Tr(Tr("Name"))}}) do
                        local value,label=choice[1],choice[2]
                        root:CreateButton(state.trainingSort==value and label..Tr(" (selected)") or label,function()
                            state.trainingSort=value;p.read:SetContact(journal:Get(state.selected),true,"training")
                        end)
                    end
                end)
            end)
            p.sort:SetSize(22,22)
            for row=0,4 do
                local stroke=p.sort:CreateTexture(nil,"OVERLAY")
                stroke:SetSize(9-row*2,1);stroke:SetPoint("CENTER",0,2-row);stroke:SetColorTexture(1,0.82,0.14,1)
            end
            p.sort:SetScript("OnEnter",function(button)
                if GameTooltip then
                    GameTooltip:SetOwner(button,"ANCHOR_RIGHT");GameTooltip:SetText(Tr("Sort training"))
                    GameTooltip:AddLine(state.trainingSort=="name" and Tr("Name: A–Z") or Tr("Required level: lowest first; unknown last"),1,1,1,true)
                    GameTooltip:Show()
                end
            end)
            local function hide() if GameTooltip then GameTooltip:Hide() end end
            p.sort:SetScript("OnLeave",hide);p.sort:SetScript("OnHide",hide)
        end
        if not p.filters then
            local function refreshTraining()
                p.filters:SetSelected(next(state.trainingHidden)~=nil)
                p.read:SetContact(journal:Get(state.selected),true,"training")
            end
            p.filters=ns.FieldbookUI.FilterButton(p,202,-4,function(button)
                c:Menu(button,function(_,root)
                    root:CreateTitle(Tr("Show training"))
                    for _,choice in ipairs({{"known",Tr("Known")},{"available",Tr("Available")},{"unknown",Tr(Tr("Unknown"))}}) do
                        local key,label=choice[1],choice[2]
                        root:CreateCheckbox(label,function() return not state.trainingHidden[key] end,function()
                            state.trainingHidden[key]=not state.trainingHidden[key] or nil
                            refreshTraining()
                        end)
                    end
                    root:CreateDivider()
                    root:CreateButton(Tr("Clear"),function() state.trainingHidden={};refreshTraining() end)
                end)
            end)
            p.filters.ResetFilters=function() state.trainingHidden={};refreshTraining() end
            U.StyleSelection(p.filters)
            p.filters:SetScript("OnEnter",function(button)
                if GameTooltip then
                    GameTooltip:SetOwner(button,"ANCHOR_RIGHT");GameTooltip:SetText(Tr("Filter training"))
                    GameTooltip:AddLine(Tr("Known: already learned. Available: current level eligibility met. Unknown: not learned and unavailable or eligibility uncertain."),1,1,1,true)
                    GameTooltip:AddLine(Tr("Right-click to reset filters."),1,1,1,true);GameTooltip:Show()
                end
            end)
            local function hide() if GameTooltip then GameTooltip:Hide() end end
            p.filters:SetScript("OnLeave",hide);p.filters:SetScript("OnHide",hide)
        end
        p.filters:SetShown(kind=="training")
        p.filters:SetSelected(next(state.trainingHidden)~=nil)
        p.sort:SetShown(kind=="training")
        p.read:SetContact(journal:Get(state.selected),true,kind)
        self:UpdateDetailToggles()
    end
    function c:Reports()
        local p=self:Panel("reports",Tr("Prepare / import contact report"))
        if not p.data then
            local function resetPrepared()
                p.part=0;p.batchQuery=nil
                if p.prepare then p.prepare:SetText(Tr("Prepare")) end
                if p.data then p.data:SetText("") end
                if p.preview then p.preview:SetText(Tr("Selections changed. Prepare the report again."),true) end
                R.Cancel(p.ticket);p.ticket=nil
                if p.accept then p.accept:Disable() end
            end
            p.source=U.Button(p,Tr("Personal / manual facts"),4,-28,250,function()
                local e=journal:Get(p.contact);local n=e and #e.reports or 0;p.report=(p.report or 0)+1;if p.report>n then p.report=0 end
                p.source:SetText(p.report==0 and Tr("Personal / manual facts") or Tr("Forward received report ")..p.report)
                resetPrepared()
            end)
            p.notes=U.Check(p,Tr("Include notes (opt in)"),4,-59,220,resetPrepared)
            p.goods=U.Check(p,Tr(Tr("Goods")),4,-85,80,resetPrepared);p.goods:SetChecked(true)
            p.training=U.Check(p,Tr("Training"),119,-85,100,resetPrepared);p.training:SetChecked(true)
            p.locations=U.Check(p,Tr("Locations"),4,-111,100,resetPrepared);p.locations:SetChecked(true)
            p.prepare=U.Button(p,Tr("Prepare"),137,-111,115,function()
                if p.batchQuery~=state.query then p.part=0 end
                local selection
                if state.query~="" then
                    selection={};local e=journal:Get(p.contact)
                    if e then for _,o in ipairs(journal:Index(e).offerings) do if o.text:find(state.query:lower(),1,true) then selection[o.key]=true end end end
                end
                local report,err,total,index=R.Build(journal,p.contact,{report=p.report and p.report>0 and p.report or nil,notes=p.notes:GetChecked()==true,
                    goods=p.goods:GetChecked()==true,lessons=p.training:GetChecked()==true,locations=p.locations:GetChecked()==true,selection=selection,part=(p.part or 0)+1})
                local data;if report then data,err=R.Encode(report) end
                if data then
                    p.part=index;p.batchQuery=state.query
                    p.prepare:SetText(total>1 and (index<total and (Tr("Next ")..(index+1).."/"..total) or (Tr("Restart 1/")..total)) or Tr("Prepare"))
                    p.data:SetText(data);p.preview:SetText(R.Preview(report),true)
                    c:Message(total>1 and string.format(Tr("Part %d/%d ready. Copy, then Next; import each part separately."),index,total)
                        or Tr("Report prepared for copying. No Ledger addon-message delivery exists."))
                else c:Message(err) end
            end)
            p.data,p.dataScroll=U.TextArea(p,9,-147,217,92,R.MAX_BYTES);p.inputs={p.data}
            local changed=p.data:GetScript("OnTextChanged")
            p.data:SetScript("OnTextChanged",function(...) if changed then changed(...) end;R.Cancel(p.ticket);p.ticket=nil;if p.accept then p.accept:Disable() end end)
            p.review=U.Button(p,Tr("Preview pasted data"),4,-252,250,function()
                R.Cancel(p.ticket);local ticket,err=R.Prepare(p.data:GetText());p.ticket=ticket
                if ticket then
                    local summary,canAccept=R.Preflight(journal,ticket,p.attach:GetChecked() and p.contact or nil)
                    p.preview:SetText(summary.."\n\n"..ticket.preview,true);p.accept:SetEnabled(canAccept)
                    c:Message(Tr("Review reported claims before accepting."))
                else p.preview:SetText(err,true);p.accept:Disable() end
            end)
            p.preview=U.ReadArea(p,7,-287,221,190)
            p.attach=U.Check(p,Tr("Attach to selected contact"),4,-486,217,function()
                R.Cancel(p.ticket);p.ticket=nil;p.accept:Disable()
                p.preview:SetText(Tr("Attachment changed. Preview pasted data again."),true)
            end)
            p.accept=U.Button(p,Tr("Accept reported facts"),4,-521,250,function()
                local e,err=R.Accept(journal,p.ticket,p.attach:GetChecked() and p.contact or nil)
                if e then p.ticket=nil;p.accept:Disable();c:ClosePanel();c:Reset();c:Select(e.id);c:Message(Tr("Report accepted; personal evidence and notes preserved.")) else c:Message(err) end
            end);p.accept:Disable()
            U.Label(p,Tr("Copy/paste boundary; no points or delivery."),4,-554,250,"GameFontDisableSmall")
        end
        if p.contact~=state.selected then
            p.contact=state.selected;p.report=0;p.part=0;p.batchQuery=nil;p.prepare:SetText(Tr("Prepare"))
            p.source:SetText(Tr("Personal / manual facts"));p.notes:SetChecked(false);p.attach:SetChecked(false)
            p.data:SetText("");p.preview:SetText(Tr("Notes are excluded by default. Current item/lesson search limits prepared offerings. Report sources are claims, not authentication."),true)
        end
    end
    local function createPortrait(host,parent,x,y,scale)
        host.portraitFrame=CreateFrame("Frame",nil,parent)
        host.portraitFrame:SetScale(scale);host.portraitFrame:SetSize(42,42)
        host.portraitFrame:SetPoint("TOPLEFT",x/scale,y/scale)
        host.portrait=host.portraitFrame:CreateTexture(nil,"ARTWORK")
        host.portrait:SetPoint("CENTER");host.portrait:SetSize(38,38)
        if type(host.portraitFrame.CreateMaskTexture)=="function" and type(host.portrait.AddMaskTexture)=="function" then
            local mask=host.portraitFrame:CreateMaskTexture()
            if mask then
                mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
                mask:SetAllPoints(host.portrait);host.portrait:AddMaskTexture(mask);host.portraitMask=mask
            end
        end
        local function portraitCircle(size,r,g,b,layer)
            local texture=host.portraitFrame:CreateTexture(nil,"BACKGROUND",nil,layer)
            texture:SetSize(size,size);texture:SetPoint("CENTER");texture:SetColorTexture(r,g,b,1)
            local mask=host.portraitFrame:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(texture);texture:AddMaskTexture(mask)
            return texture
        end
        -- Low-opacity concentric layers soften the shadow below the portrait.
        host.portraitShadow={}
        for i,spec in ipairs({{51,0.04},{48,0.07},{45,0.13}}) do
            local shadow=portraitCircle(spec[1],0,0,0,-6+i)
            shadow:ClearAllPoints();shadow:SetPoint("CENTER",host.portraitFrame,"CENTER",1,-2)
            shadow:SetAlpha(spec[2]);host.portraitShadow[i]=shadow
        end
        host.portraitRim=portraitCircle(45,0.20,0.12,0.055,-2)
        host.portraitRing=portraitCircle(43,0.67,0.43,0.19,-1)
        host.portraitBacking=portraitCircle(38,0.035,0.025,0.015,0)
        host.portraitUnknown=U.Label(host.portraitFrame,"?",0,-7,42,"GameFontNormalLarge")
        host.portraitUnknown:SetJustifyH("CENTER")
        -- Resolve an offline NPC's display ID without displaying a 3D widget.
        host.portraitResolver=CreateFrame("PlayerModel",nil,parent)
        host.portraitResolver:SetSize(1,1);host.portraitResolver:SetPoint("TOPLEFT");host.portraitResolver:SetAlpha(0)
        host.portraitResolver:EnableMouse(false)
        host.portraitResolver:SetScript("OnModelLoaded",function() c:ResolvePortrait(host) end)
    end
    function c:RefreshPortrait(e,host)
        local m=host or self.main;local token,guid
        if e then for _,unit in ipairs({"npc","target","mouseover"}) do
            local candidate=L.Read(UnitGUID,unit)
            if L.Text(candidate,160) and e.aliases[candidate] then token,guid=unit,candidate;break end
        end end
        local key=guid or (e and e.npcID and ("npc:"..e.npcID)) or "unknown"
        if m.portraitKey==key then return end
        m.portraitKey=key;m.portraitResolver.key=nil;m.portraitResolver:ClearModel()
        m.portrait:Hide();m.portraitUnknown:Show()
        if token and type(SetPortraitTexture)=="function" then
            local ok=pcall(SetPortraitTexture,m.portrait,token)
            if ok then m.portrait:Show();m.portraitUnknown:Hide();return end
        end
        if e and L.Integer(e.npcID,1,10000000) then
            m.portraitResolver.key=key
            pcall(m.portraitResolver.SetCreature,m.portraitResolver,e.npcID)
            self:ResolvePortrait(m)
        end
    end
    function c:ResolvePortrait(host)
        local m=host or self.main;local resolver=m.portraitResolver
        if not resolver.key or resolver.key~=m.portraitKey then return end
        local displayID=L.Read(resolver.GetDisplayInfo,resolver)
        if L.Integer(displayID,1,2147483647) and type(SetPortraitTextureFromCreatureDisplayID)=="function" then
            local ok=pcall(SetPortraitTextureFromCreatureDisplayID,m.portrait,displayID)
            if ok then m.portrait:Show();m.portraitUnknown:Hide() end
        end
    end
    local function firstSighting(locations)
        if state.zone then
            for i,p in ipairs(locations) do
                if p.zone==state.zone and (not state.subzone or p.subzone==state.subzone) then return i end
            end
        end
        return 1
    end
    function c:Refresh(preserveTop)
        if not self.main then return end;local m=self.main
        local top=preserveTop and self.rows and self.rows[state.offset+1];local topID=top and top.contact.id
        local rows,total=journal:List(state);self.rows=rows
        local oldTop=self.contactTops and self.contactTops[state.offset+1] or 0
        local within=math.max(0,(state.contactScroll or 0)-oldTop)
        local tops={};local fullHeight=0
        for i,found in ipairs(rows) do
            tops[i]=fullHeight;fullHeight=fullHeight+(journal:Sublabel(found.contact)=="" and 63 or 77)
        end
        local scroll=state.contactScroll or 0
        if topID then for i,found in ipairs(rows) do if found.contact.id==topID then scroll=tops[i]+within;break end end end
        local listHeight=m.contactList:GetHeight()
        scroll=math.max(0,math.min(scroll,math.max(0,fullHeight-listHeight)))
        state.contactScroll=scroll;state.offset=0;self.contactTops=tops
        for i=1,#rows do if tops[i]<=scroll then state.offset=i-1 else break end end
        m.updatingList=true;m.listBody:SetHeight(math.max(listHeight,fullHeight));m.contactList:SetVerticalScroll(scroll)
        m.contactList:UpdateScrollChildRect();m.contactList:RefreshScrollBar();m.updatingList=nil
        m.count:SetCounts(total,#rows)
        m.empty:SetText(state.zone and (Tr("No matching contacts in ")..L.Safe(state.zone)..Tr(".\nUse Filters > Clear to show your known directory."))
            or total==0 and Tr("Your Ledger begins empty.\n\nMeet a service provider and open its interface, record a contact manually, or import a labelled report.") or Tr("No matching contacts.\nUse Filters > Clear to show your known directory."))
        m.empty:SetShown(#rows==0)
        local rowTop=tops[state.offset+1] or 0
        local hasGreen=false
        for i,row in ipairs(m.rows) do
            local found=rows[state.offset+i];row:Hide();row.id=nil
            if found then
                local e=found.contact;local locations=journal:Index(e).locations
                local p=locations[firstSighting(locations)];row.id=e.id;row.match=found.match
                row.name:SetText((e.favourite and U.SavedIcon(true) or "")..L.Safe(e.name))
                if not e.personal and #e.reports>0 then
                    row.name:SetTextColor(114/255,214/255,91/255)
                    if rowTop<scroll+listHeight and rowTop+76>scroll then hasGreen=true end
                else row.name:SetTextColor(unpack(row.normalNameColor)) end
                local sublabel=journal:Sublabel(e);local lineOffset=sublabel=="" and 14 or 0
                row.portraitFrame:ClearAllPoints();row.portraitFrame:SetPoint("TOPLEFT",9/0.7,(-37+lineOffset)/0.7)
                row.sublabel:SetText(L.Safe(sublabel));row.sublabel:SetShown(sublabel~="")
                row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-rowTop);row:SetSize(228,76-lineOffset)
                rowTop=rowTop+77-lineOffset
                row.zone:SetText(L.Safe((p and p.zone or Tr("Unknown zone"))..(p and p.subzone~="" and " / "..p.subzone or "")))
                row.roles:SetText(L.Safe(journal:RoleText(e)))
                row.reason:SetText(found.match and L.Safe((found.match.reported and Tr("Report: ") or Tr("Offers: "))..found.match.name) or (not e.personal and e.recorded and Tr("Manually recorded") or ""))
                local textHeight=0
                for _,key in ipairs({"zone","roles","reason"}) do
                    local label=row[key];local shown=label:GetText()~=""
                    label:SetShown(shown)
                    if shown then textHeight=textHeight+label:GetStringHeight() end
                end
                local textTop=37-lineOffset+42*0.7/2-textHeight/2
                for _,key in ipairs({"zone","roles","reason"}) do
                    local label=row[key];label:ClearAllPoints();label:SetPoint("TOPLEFT",45,-textTop)
                    if label:IsShown() then textTop=textTop+label:GetStringHeight() end
                end
                row:SetSelected(e.id==state.selected);row:Show();self:RefreshPortrait(e,row)
            end
        end
        m.rumourKey:SetShown(hasGreen)
        m.filters:SetSelected(next(state.roles)~=nil or state.currentZone==true or state.zone~=nil or state.subzone~=nil
            or state.knowledge~=nil or state.favourites==true or state.recipes==true or state.duplicates==true)
        local e=journal:Get(state.selected)
        if not e and rows[1] then
            state.selected=rows[1].contact.id;state.sighting=1;state.sightingKey=nil;e=rows[1].contact;if m.rows[1].id==e.id then m.rows[1]:SetSelected(true) end
            state.detail=self:DefaultDetail(e)
        end
        for i,row in ipairs(m.rows) do
            local previous=rows[state.offset+i-1]
            local show=row.id~=nil and state.offset+i>1 and row.id~=state.selected
                and not (previous and previous.contact.id==state.selected)
            for _,line in ipairs(row.divider) do line:SetShown(show) end
        end
        m.remove:SetEnabled(e~=nil and not journal.readOnly)
        self:RefreshPortrait(e)
        m.name:SetText(L.Safe(e and e.name or Tr("Merchant’s Ledger")))
        local sublabel=e and journal:Sublabel(e) or Tr("Your directory of encountered help")
        m.sublabel:SetText(L.Safe(sublabel));m.sublabel:SetShown(sublabel~="")
        local lineOffset=sublabel=="" and 23 or 0
        for key,y in pairs({services=-108,location=-128,dates=-158}) do
            m[key]:ClearAllPoints();m[key]:SetPoint("TOPLEFT",key=="services" and 392 or 342,y+(key=="location" and math.min(lineOffset,8) or lineOffset))
        end
        m.services:SetText(e and L.Safe(journal:RoleText(e)) or "")
        local sightings=e and journal:Locations(e) or {};state.sighting=1
        local explicitlySelected=false
        if state.sightingKey then for i,p in ipairs(sightings) do
            if state.sightingKey==L.Key(p.reported==true,p.origin.source,p.origin.key) then
                state.sighting=i;explicitlySelected=true;break
            end
        end end
        if not explicitlySelected then
            state.sighting=firstSighting(sightings)
            local latest=sightings[state.sighting]
            if latest and not L.Position(latest) then
                -- Passive sightings know the zone, not the NPC's coordinates.
                -- Prefer the latest positioned sighting in that same area so
                -- the header describes the recorded point shown on the map.
                for i,p in ipairs(sightings) do
                    if L.Position(p) and p.mapID==latest.mapID and p.zone==latest.zone and p.subzone==latest.subzone
                        and not p.reported==not latest.reported then state.sighting=i;break end
                end
            end
        end
        local p=sightings[state.sighting]
        m.location:SetText(L.Safe((p and p.reported and Tr("REPORTED • ") or "")..L.PositionLabel(p)))
        m.dates:SetText(e and (Tr("First encounter: ")..date(e.first)..Tr(" • Last: ")..date(e.last)..Tr("\nShop: ")..date(e.merchantInspection and e.merchantInspection.at)..Tr(" • Trainer: ")..date(e.trainerInspection and e.trainerInspection.at)) or "")
        local locationCount=0
        for _,sighting in ipairs(sightings) do if L.Position(sighting) then locationCount=locationCount+1 end end
        m.sightings:SetText((locationCount==1 and Tr("NPC Location") or Tr("NPC Locations")).." ("..locationCount..")");m.sightings:SetEnabled(locationCount>0)
        m.favourite:SetSaved(e and e.favourite,e~=nil);m.favourite:SetEnabled(e~=nil)
        for key,button in pairs(m.detailButtons) do button:SetEnabled(e~=nil) end
        local left=42
        for _,kind in ipairs({"goods","training"}) do
            local button=m.detailButtons[kind];local available=self:HasOfferings(e,kind)
            button:SetEnabled(available);button:Show()
            button:SetWidth(122)
            button:ClearAllPoints();button:SetPoint("TOPLEFT",left,-140)
            left=left+128
        end
        self:UpdateDetailToggles()
        m.details:SetText(self:Details(e,false,"services"));m.details.text:SetText(self:Details(e,true,"services"));m.map:Render()
        if self.panel==self.panels.catalogue and self.panel then self.panel.read:SetContact(e,false,self.panel.kind) end
    end
    local function build(content)
        c.frame=content
        -- Match the Bestiary's lower-left parchment illustration treatment.
        local mill=content:CreateTexture(nil,"BACKGROUND",nil,3)
        mill:SetTexture("Interface\\AddOns\\Forever-Fieldbook\\Artwork\\LedgerCoinSketch.png")
        mill:SetSize(296,296)
        mill:SetPoint("BOTTOMLEFT",content,"BOTTOMLEFT",6,31)
        mill:SetTexCoord(24/320,1,0,296/320)
        mill:SetRotation(-math.rad(10))
        mill:SetAlpha(0.23)
        shell:AddBackgroundLayer(mill,1,1,1,true)
        c.coinIllustration=mill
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
            fadeStrip(5+i,31,1,296,alpha)
            fadeStrip(6,30+i,296,1,alpha)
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
        c.coinCornerFade=ns.FieldbookUI.IllustrationCornerFade(content,shell,31)
        local m=CreateFrame("Frame",nil,content);m:SetAllPoints();c.main=m
        local spine=ns.FieldbookUI.PageDivider(m)
        m.pageTitle=ns.FieldbookUI.SectionTitle(m,Tr("Merchant’s Ledger"))
        m.directory=CreateFrame("Frame",nil,m);m.directory:SetAllPoints();local d=m.directory
        m.search=U.Search(d,70,-110,168,200);m.search:SetText(state.query)
        m.search:HookScript("OnTextChanged",function()
            if c.switchingSearch then return end
            if c.panel and c.panel==c.panels.catalogue then
                c.panel.query=m.search:GetText()
                c.panel.read:SetContact(journal:Get(state.selected),true,c.panel.kind)
            else state.query=m.search:GetText();c:Filter() end
        end)
        m.filters=ns.FieldbookUI.FilterButton(d,244,-110,function(button)
            m.search:ClearFocus()
            c:Menu(button,function(_,root)
                local function checkbox(parent,label,checked,action)
                    local item=parent:CreateCheckbox(label,checked,function() action();c:Filter() end)
                    item:SetResponse(MenuResponse.Refresh)
                end
                local roles=root:CreateButton(Tr("Roles"))
                checkbox(roles,Tr("All roles"),function() return next(state.roles)==nil end,function() state.roles={} end)
                for _,role in ipairs(L.roleOrder) do local k=role
                    checkbox(roles,L.roles[k],function() return state.roles[k]==true end,function() state.roles[k]=not state.roles[k] or nil end)
                end
                root:CreateDivider();root:CreateTitle(Tr("Filters"))
                checkbox(root,Tr("Current Zone"),function() return state.currentZone==true end,function()
                    state.currentZone=not state.currentZone or nil
                    if state.currentZone then state.zone=nil;state.subzone=nil end
                end)
                local locations=root:CreateButton(Tr("Zone / location"));locations:SetScrollMode(400)
                checkbox(locations,Tr("All zones"),function() return not state.currentZone and state.zone==nil and state.subzone==nil end,function() state.currentZone=nil;state.zone=nil;state.subzone=nil end)
                local zones=journal:Zones()
                if state.zone then zones[state.zone]=zones[state.zone] or {} end
                for _,zone in ipairs(sortedKeys(zones)) do
                    local name=zone;local sub=locations:CreateButton(L.Safe(name));sub:SetScrollMode(400)
                    checkbox(sub,Tr("All of ")..L.Safe(name),function() return not state.currentZone and state.zone==name and state.subzone==nil end,function() state.currentZone=nil;state.zone=name;state.subzone=nil end)
                    for _,s in ipairs(sortedKeys(zones[name])) do local subzone=s
                        checkbox(sub,L.Safe(s),function() return not state.currentZone and state.zone==name and state.subzone==subzone end,function() state.currentZone=nil;state.zone=name;state.subzone=subzone end)
                    end
                end
                local knowledge=root:CreateButton(Tr("Contact source"))
                for _,choice in ipairs({{"",Tr("All contacts")},{"personal",Tr("Personal")},{"reported",Tr("Reported only")}}) do
                    local value=choice[1]~="" and choice[1] or nil
                    checkbox(knowledge,choice[2],function() return state.knowledge==value end,function() state.knowledge=value end)
                end
                for _,choice in ipairs({{"favourites",Tr("Favourites")},{"recipes",Tr("Recipes")},{"duplicates",Tr("Duplicates")}}) do local key=choice[1]
                    checkbox(root,choice[2],function() return state[key]==true end,function() state[key]=not state[key] or nil end)
                end
                root:CreateDivider()
                local clear=root:CreateButton(Tr("Clear"),function() c:Reset() end)
                clear:SetResponse(MenuResponse.Refresh)
            end)
        end)
        m.filters.ResetFilters=function() c:Reset() end
        U.StyleSelection(m.filters)
        m.sort=U.Button(d,"",270,-110,22,function(button)
            m.search:ClearFocus()
            c:Menu(button,function(_,root)
                root:CreateTitle(Tr("Sort by"))
                for _,choice in ipairs({{"name",Tr(Tr("Name"))},{"recent",Tr("Last encounter")}}) do
                    root:CreateButton((state.sort or "name")==choice[1] and choice[2]..Tr(" (selected)") or choice[2],function() state.sort=choice[1]~="" and choice[1] or nil;c:Filter() end)
                end
            end)
        end)
        m.sort:SetSize(22,22)
        for row=0,4 do
            local stroke=m.sort:CreateTexture(nil,"OVERLAY")
            stroke:SetSize(9-row*2,1);stroke:SetPoint("CENTER",0,2-row);stroke:SetColorTexture(1,0.82,0.14,1)
        end
        for _,item in ipairs({{m.filters,Tr("Filter contacts\nRight-click to reset filters.")},{m.sort,Tr("Sort")}}) do
            item[1]:SetScript("OnEnter",function(self)
                if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(item[2]);GameTooltip:Show() end
            end)
            item[1]:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        end
        m.reports=U.ShareButton(d,function() c:Reports() end)
        m.count=ns.FieldbookUI.EntryCount(d);m.rows={}
        m.contactList,m.listBody=U.Scroll(d,42,-170,228,462)
        U.ContactListFades(m.contactList,shell,d,42,-170)
        m.contactList:HookScript("OnVerticalScroll",function(self,value)
            if not m.updatingList then state.contactScroll=value or self:GetVerticalScroll();c:Refresh() end
        end)
        for i=1,10 do
            local row=CreateFrame("Button",nil,m.listBody,"BackdropTemplate");row:SetPoint("TOPLEFT",0,-(i-1)*77);row:SetSize(228,76)
            ns.FieldbookUI.StyleMenuRow(row)
            row.divider=ns.FieldbookUI.EntryDivider(row,1)
            createPortrait(row,row,9,-23,0.7)
            row.name=U.Label(row,"",7,-5,214,"GameFontNormalSmall")
            row.normalNameColor={row.name:GetTextColor()}
            local namePath,nameSize,nameFlags=row.name:GetFont()
            if namePath and type(nameSize)=="number" then row.name:SetFont(namePath,nameSize+4,nameFlags) end
            row.sublabel=U.Label(row,"",7,-21,214,"GameFontHighlightSmall")
            local tagPath,tagSize,tagFlags=row.sublabel:GetFont()
            if tagPath and type(tagSize)=="number" then row.sublabel:SetFont(tagPath,tagSize+1,tagFlags) end
            row.zone=U.Label(row,"",45,-33,176,"GameFontDisableSmall")
            row.roles=U.Label(row,"",45,-45,176,"GameFontHighlightSmall")
            row.reason=U.Label(row,"",45,-57,176,"GameFontDisableSmall")
            for _,k in ipairs({"name","sublabel","zone","roles","reason"}) do row[k]:SetWordWrap(false) end
            row:SetScript("OnClick",function(self) c:Select(self.id,self.match) end);m.rows[i]=row
        end
        m.empty=U.Label(d,"",49,-197,235,"GameFontHighlight");m.empty:SetWordWrap(true);m.empty:SetSpacing(5)
        m.manual=U.Button(d,Tr(Tr("Record contact")),174,-638,120,function() c:Manual() end)
        m.remove=U.Button(d,Tr("Delete"),174,-672,120,function() c:RemoveContact() end)
        m.rumourKey=U.Label(d,"|cff72d65b"..Tr("Green:").."|r |cff888888"..Tr("unverified player report").."|r",42,-704,250,"GameFontHighlightSmall")
        m.rumourKey:SetWordWrap(true)
        createPortrait(m,m,342,-60,1)
        m.name=U.Label(m,"",392,-60,376,"GameFontNormalLarge");m.name:SetWordWrap(false)
        m.name:SetShadowColor(0,0,0,0.85);m.name:SetShadowOffset(1,-1)
        local titlePath,titleSize,titleFlags=m.name:GetFont()
        if titlePath and titleSize then m.name:SetFont(titlePath,titleSize+2,titleFlags) end
        m.cashFlowButton=U.Button(m,Tr("Cash Flow"),700,-60,104,function() c:CashFlow() end)
        U.StyleSelection(m.cashFlowButton)
        ns.RefreshLedgerCashFlow=function() c:RefreshCashFlow() end
        m.favourite=U.SavedButton(m,Tr("Favourite"),812,-60,110,function() journal:Favourite(state.selected) end)
        m.sublabel=U.Label(m,"",392,-85,254,"GameFontHighlight");m.sublabel:SetWordWrap(false)
        m.services=U.Label(m,"",392,-108,254,"GameFontHighlightSmall");m.services:SetWordWrap(false)
        m.location=U.Label(m,"",342,-128,580,"GameFontHighlightSmall");m.location:SetWordWrap(true)
        m.dates=U.Label(m,"",342,-158,580,"GameFontDisableSmall");m.dates:SetWordWrap(false)
        m.sightings=U.MenuButton(m,Tr("NPC Locations"),342,-174,256,function(self)
            local e=journal:Get(state.selected);if not e then return end
            c:Menu(self,function(_,root)
                root:SetScrollMode(400)
                for i,p in ipairs(journal:Locations(e)) do
                    -- Keep the original sighting index shared with map pins.
                    -- Zone-only observations remain evidence, not selectable locations.
                    if L.Position(p) then
                        local index=i
                        root:CreateButton((p.reported and Tr("Reported: ") or Tr("Personal: "))..L.PositionLabel(p).." • "..date(p.last),function() c:Sighting(index) end)
                    end
                end
            end)
        end)
        m.link=U.Button(m,Tr("Link identity"),654,-89,268,function() c:Identity() end)
        m.link:SetScript("OnEnter",function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self,"ANCHOR_LEFT");GameTooltip:SetText(Tr("Link identity"))
            GameTooltip:AddLine(Tr("Combine two Ledger entries that you recognize as the same NPC. Choose the matching contact and confirm to merge their observations, goods, training and notes. Reported information stays marked as reported. Contacts sharing a name may be different NPCs."),1,1,1,true)
            GameTooltip:Show()
        end)
        m.link:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        m.map=ns.CreateLedgerMap(m,journal,function() return state.selected,state.sighting end,function(index) c:Sighting(index) end)
        m.map:SetPoint("TOP",m,"TOPLEFT",632,-205)
        m.detailButtons={}
        for _,v in ipairs({{"goods",Tr(Tr("Goods")),654,116},{"training",Tr("Training"),776,146},{"services",Tr("Edit"),42,120}}) do
            local key=v[1];local button=U.Button(m,v[2],v[3],-89,v[4],function()
                if key=="services" then c:Notes() else c:Catalogue(key) end
            end)
            if key=="services" then button:SetParent(d);button:ClearAllPoints();button:SetPoint("TOPLEFT",42,-638);button:SetWidth(120) end
            if key~="services" then button:SetParent(d) end
            m.detailButtons[key]=button
            U.StyleSelection(button)
            if key~="services" then
                button:SetScript("OnEnter",function(self)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(key=="goods" and Tr(Tr("Goods")) or Tr("Training"))
                    GameTooltip:AddLine(key=="goods"
                        and Tr("Goods you have personally observed being offered are listed here. Shared observations are marked as reported.")
                        or Tr("Skills you have personally observed being offered are listed here. Shared observations are marked as reported."),1,1,1,true)
                    GameTooltip:Show()
                end)
                local function hideTooltip() if GameTooltip then GameTooltip:Hide() end end
                button:SetScript("OnLeave",hideTooltip);button:HookScript("OnHide",hideTooltip)
            end
        end
        m.catalogueHiddenButtons={m.detailButtons.services,m.manual,m.remove,m.reports}
        m.name:SetWidth(0);m.name:SetPoint("TOPRIGHT",m.cashFlowButton,"TOPLEFT",-8,0)
        m.footerBackground=U.FooterBackground(m,shell)
        m.details=U.ReadArea(m,342,-594,555,107)
        U.AlignFooterScrollBar(m.details,m.footerBackground,nil)
        U.FooterFades(m.details,shell,10)
        local path,size,flags=m.details.text:GetFont()
        if path and type(size)=="number" then m.details.text:SetFont(path,size+2,flags) end
        m.message=U.Label(m,"",342,-712,580,"GameFontHighlightSmall");m.message:SetWordWrap(false)
        for _,event in ipairs({"ZONE_CHANGED","ZONE_CHANGED_INDOORS","ZONE_CHANGED_NEW_AREA","PLAYER_ENTERING_WORLD","PLAYER_LEVEL_UP","SPELLS_CHANGED"}) do m:RegisterEvent(event) end
        m:SetScript("OnEvent",function(_,event,level)
            if event=="SPELLS_CHANGED" then c:Refresh();return end
            if event=="PLAYER_LEVEL_UP" then
                if L.Integer(level,1,255) then c.currentPlayerLevel=level end
                c:Refresh();return
            end
            if state.currentZone and m:IsVisible() then c:Filter() end
        end)
        content:SetScript("OnHide",function()
            state.detailScroll=m.details:GetVerticalScroll();m.map:SuspendPlayer();m.search:ClearFocus()
            for _,p in pairs(c.panels) do for _,input in ipairs(p.inputs or {}) do input:ClearFocus() end end
            if GameTooltip then GameTooltip:Hide() end
        end)
        c:Refresh();m.details:SetVerticalScroll(state.detailScroll or 0)
        if journal.readOnly then c:Message(Tr("Newer Ledger schema: read-only; saved data is untouched.")) end
    end
    shell:RegisterSection("merchants",{title=Tr("Merchant’s Ledger"),icon="Interface\\Icons\\INV_Misc_Coin_01",frameName="ForeverFieldbookLedgerSection",build=build,
        getFilteredZone=function() return journal:GetLocationFilter(state) end,
        help=L.VISION.."\n\n"..
            "|cffffd100"..Tr("Directory").."|r\n"..Tr("Find remembered merchants, trainers and services by name, goods, training, zone or notes. Use role, location and recipe filters to narrow the directory. Tick Current Zone to combine searches such as repair with sightings in your current zone; it follows zone changes. Choosing a fixed zone or Filters > Clear turns it off. Record contact adds a contact manually. Known Goods and Observed Training sit below Search, above the contact list; both always share the row equally and are greyed out when no offerings are recorded. Link identity sits in the contact header.\n\n")..
            "|cffffd100"..Tr("Observation").."|r\n"..Tr("Open a merchant or trainer to record readable offerings without buying. Supported service interactions also record contacts; recognizable class-trainer titles can reveal a trainer before you open its services.\n\nGoods, prices and stock describe past inspections, not live availability. A partial or filtered view may miss offerings. Something absent from the latest inspection is not proof it is no longer sold.\n\n")..
            "|cffffd100"..Tr("Locations and identity").."|r\n"..Tr("The Ledger groups sightings of the same NPC across a zone. Select a contact to see its recorded patrol stops on the map. Encountered near marks your position during an interaction. A distant sighting can record the area without a pin.\n\nFilters > Duplicates finds remaining entries with the same NPC ID and name, including contacts from different zones. Use Link identity if you recognize two records as the same contact.\n\n")..
            "|cffffd100"..Tr("Access notes and details").."|r\n"..Tr("Use Edit for entrances, floors, personal notes or a manual role annotation. Known Goods and Observed Training open offering lists; click the same button again to return to the directory.\n\n")..
            "|cffffd100"..Tr("Share").."|r\n"..Tr("Select a contact and open Share. Choose what to include, then Prepare text for copying. When preparing your own observations, the current search limits included offerings. Notes start excluded. To import, use Preview pasted data, review it, then Accept reported facts. Received facts remain Reported with their original source and observation dates; receiving them is not a personal encounter. Reports use copy and paste and cost no Knowledge.\n\n")..
            "|cffffd100"..Tr("Your journal").."|r\n"..Tr("Contacts, notes and browsing settings follow the global Account-wide tracking option. It starts on in Options; turn it off to use this character's separate journal after /reload. Existing character records import once; later changes in the two scopes stay separate."),
        onOpen=function(context)
            if not c.main then return end
            if context and context.zone then c:Reset(context.zone) else c:Refresh() end
            c:RefreshCashFlow();c.main.details:SetVerticalScroll(state.detailScroll or 0)
        end})
    journal.onContactDiscovered=function(entry,updated)
        if eventJournal and eventJournal:GetCreatureAnnouncement() and DEFAULT_CHAT_FRAME then
            local role=entry.roles.trainer and Tr("Trainer") or entry.roles.merchant and Tr("Merchant")
            if not role then
                for _,key in ipairs(L.roleOrder) do
                    if entry.roles[key] then role=key=="repair" and Tr("Repairer") or L.roles[key];break end
                end
            end
            DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffFFB:|r |cffffd100["..Tr(updated and "Entry updated" or "New discovery!").."]|r |cff80d0ff"..shell.sections.merchants.definition.title..":|r |cffffffff"..
                L.Safe(entry.name).."|r |cff999999("..(role or Tr("Contact"))..")|r")
        end
    end
    journal.onChange=function()
        if not c.main or shell.active~="merchants" or not shell:GetFrame():IsShown() or c.refreshQueued then return end
        c.refreshQueued=true
        local function refresh() c.refreshQueued=false;if shell.active=="merchants" and shell:GetFrame():IsShown() then c:Refresh(true) end end
        if C_Timer and type(C_Timer.After)=="function" then C_Timer.After(0.1,refresh) else refresh() end
    end
    return c
end
function ns.InitializeLedger(shell,eventJournal)
    if type(ForeverFieldbookLedgerDB)~="table" then ForeverFieldbookLedgerDB={} end
    local storage=ns.SelectSectionStorage and ns.SelectSectionStorage("ledger",ForeverFieldbookLedgerDB) or ForeverFieldbookLedgerDB
    local journal=ns.CreateLedgerJournal(storage)
    return ns.CreateLedgerBook(journal,ns.CreateLedgerTracking(journal),shell,eventJournal)
end
