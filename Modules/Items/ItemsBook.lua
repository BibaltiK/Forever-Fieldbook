local _, ns = ...
local Tr=ns.Tr
local I,U=ns.Items,ns.AtlasUI
local ROW_HEIGHT=44
local sources={creature=Tr("Creature drops"),pickpocket=Tr("Pickpocket"),container=Tr("Containers / finds"),quest=Tr("Quest rewards"),inventory=Tr("Bags and bank"),vendor=Tr("Sold by merchants")}
local sorts={name=Tr("Name"),recent=Tr("Newest first"),finds=Tr("Most finds"),quantity=Tr("Most items")}

local function sourceLine(s)
    local label=I.kinds[s.kind] or s.kind
    local where=s.name~="" and s.name or Tr("Unknown source")
    if s.zone~="" then where=where.." ("..s.zone..")" end
    if s.kind=="vendor" then return label..": "..where end
    local line=label..": "..where.."\n"..string.format(Tr("%d finds • %d items observed"),s.count,s.quantity)
    if s.imported then line=line..Tr(" • imported from Bestiary") end
    return line
end

local function details(journal,id)
    local e=journal.items[id];if not e then return "" end
    local totals=journal:Totals(e)
    local lines={U.DetailPaint(journal:ItemName(id),"ffd100")}
    for _,line in ipairs(journal:CategoryLines(e)) do lines[#lines+1]=line end
    lines[#lines+1]=""
    lines[#lines+1]=Tr("Total: ")..totals.finds..Tr(" finds • ")..totals.quantity..Tr(" items observed")
    if totals.pickpocket>0 then lines[#lines+1]=Tr("Pickpocket finds are listed separately below.") end
    lines[#lines+1]=Tr("Quest item: ")..((e.quest and e.quest.value) and Tr("yes (quest item class)") or Tr("not observed"))
    if e.recipe then
        lines[#lines+1]=Tr("Profession: ")..(e.recipe.profession~="" and e.recipe.profession or Tr("unknown"))
        if e.recipe.state=="observed" then
            lines[#lines+1]=Tr("Creates: ")..journal:ItemName(e.recipe.product)
            local reagents={}
            for _,r in ipairs(e.recipe.reagents or {}) do reagents[#reagents+1]=journal:ItemName(r.itemID).." × "..r.quantity end
            lines[#lines+1]=Tr("Reagents: ")..table.concat(reagents,", ")
        else
            lines[#lines+1]=Tr("Creates / reagents: not observed on this client yet")
        end
    end
    for _,recipeID in ipairs(journal:MadeBy(id)) do lines[#lines+1]=Tr("Made by recipe: ")..I.RecipeLabel(journal,recipeID) end
    for _,need in ipairs(journal:NeededFor(id)) do
        lines[#lines+1]=Tr("Needed for recipe: ")..I.RecipeLabel(journal,need.recipe).." × "..need.quantity
    end
    lines[#lines+1]=""
    lines[#lines+1]=U.DetailPaint(Tr("Sources"),"ffd100")
    local list=journal:Sorted(e)
    if #list==0 then lines[#lines+1]=Tr("No sources recorded yet.") end
    for _,s in ipairs(list) do lines[#lines+1]=sourceLine(s) end
    return table.concat(lines,"\n")
end

function ns.CreateItemsBook(journal,shell)
    local state={query="",selected=nil,filter={}}
    local c={journal=journal,state=state}
    local function listArgs()
        return {query=state.query,source=state.filter.source,quest=state.filter.quest,recipe=state.filter.recipe,relations=state.filter.relations,sort=state.filter.sort or "name"}
    end
    function c:Menu(button,build)
        if MenuUtil and type(MenuUtil.CreateContextMenu)=="function" then MenuUtil.CreateContextMenu(button,build) end
    end
    function c:ShowTooltip(owner,itemID)
        if not GameTooltip or not itemID then return end
        GameTooltip:SetOwner(owner,"ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:"..itemID)
        GameTooltip:Show()
    end
    -- Several journal changes arrive together (client name loads, relations, bag
    -- updates). They share one refresh instead of one each.
    function c:Queue()
        if self.queued or not self.main then return end
        self.queued=true
        C_Timer.After(0.2,function() self.queued=false;self:Refresh() end)
    end
    function c:Refresh()
        local m=self.main;if not m then return end
        local args=listArgs()
        local key=table.concat({journal.revision,args.query,tostring(args.source),tostring(args.quest),tostring(args.recipe),tostring(args.relations),args.sort},"\31")
        if state.rowsKey~=key then
            state.rows=journal:List(args);state.rowsKey=key
        end
        local rows=state.rows
        for i,row in ipairs(rows) do
            local b=m.rows[i]
            if not b then
                b=CreateFrame("Button",nil,m.listBody);b:SetSize(220,ROW_HEIGHT-4)
                b.icon=b:CreateTexture(nil,"ARTWORK");b.icon:SetSize(30,30);b.icon:SetPoint("LEFT",2,0)
                b.text=U.Label(b,"",38,0,178,"GameFontHighlightSmall");b.text:SetWordWrap(false)
                b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
                b:SetScript("OnClick",function(self) state.selected=self.itemID;c:Refresh() end)
                b:SetScript("OnEnter",function(self) c:ShowTooltip(self,self.itemID) end)
                b:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
                m.rows[i]=b
            end
            b.itemID=row.id;b.totals=row.totals
            b:ClearAllPoints();b:SetPoint("TOPLEFT",0,-(i-1)*ROW_HEIGHT);b:Show()
            b.icon:SetTexture(row.entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local t=row.totals
            b.text:SetText(row.title.."\n"..string.format(Tr("%d finds • %d items"),t.finds,t.quantity))
        end
        for i=#rows+1,#m.rows do m.rows[i]:Hide();m.rows[i].itemID=nil end
        m.listBody:SetHeight(math.max(m.listScroll:GetHeight(),#rows*ROW_HEIGHT))
        m.listScroll:UpdateScrollChildRect();m.listScroll:RefreshScrollBar()
        m.count:SetText(string.format(Tr("%d items shown"),#rows))
        local text=state.selected and journal.items[state.selected] and details(journal,state.selected)
            or Tr("Select an item. Entries appear once they have been found, looted, or offered by a merchant.")
        m.detailText:SetText(text)
        m.detailBody:SetHeight(math.max(m.details:GetHeight(),m.detailText:GetStringHeight()+16))
        m.details:UpdateScrollChildRect();m.details:RefreshScrollBar()
    end
    function c:ResetFilters()
        state.filter={};state.query="";self.main.search:SetText("");self:Refresh()
    end
    local function build(content)
        local m=CreateFrame("Frame",nil,content);m:SetAllPoints();c.main=m
        m.pageTitle=ns.FieldbookUI.SectionTitle(m,Tr("Item Compendium"))
        m.search=U.Search(m,70,-110,150,200)
        m.search:SetText(state.query)
        m.search:HookScript("OnTextChanged",function() state.query=m.search:GetText();c:Queue() end)
        m.filters=ns.FieldbookUI.FilterButton(m,226,-110,function(button)
            m.search:ClearFocus()
            c:Menu(button,function(_,root)
                local function check(parent,label,get,set)
                    local item=parent:CreateCheckbox(label,get,function() set();c:Refresh() end)
                    item:SetResponse(MenuResponse.Refresh)
                end
                local source=root:CreateButton(Tr("Source"))
                source:CreateRadio(Tr("All sources"),function() return state.filter.source==nil end,function() state.filter.source=nil;c:Refresh() end)
                for _,key in ipairs({"creature","pickpocket","container","quest","inventory","vendor"}) do
                    source:CreateRadio(sources[key],function() return state.filter.source==key end,function() state.filter.source=key;c:Refresh() end)
                end
                check(root,Tr("Quest items only"),function() return state.filter.quest==true end,function() state.filter.quest=not state.filter.quest or nil end)
                check(root,Tr("Recipes only"),function() return state.filter.recipe==true end,function() state.filter.recipe=not state.filter.recipe or nil end)
                check(root,Tr("Include recipe-only items"),function() return state.filter.relations==true end,function() state.filter.relations=not state.filter.relations or nil end)
                local sort=root:CreateButton(Tr("Sort"))
                for _,key in ipairs({"name","recent","finds","quantity"}) do
                    sort:CreateRadio(sorts[key],function() return (state.filter.sort or "name")==key end,function() state.filter.sort=key;c:Refresh() end)
                end
                root:CreateButton(Tr("Reset filters"),function() c:ResetFilters() end)
            end)
        end)
        m.count=U.Label(m,"",70,-678,240,"GameFontHighlightSmall")
        m.listScroll,m.listBody=U.Scroll(m,70,-150,236,520);m.rows={}
        m.details,m.detailBody=U.Scroll(m,366,-110,556,560)
        m.detailText=U.Label(m.detailBody,"",0,0,540,"GameFontHighlightSmall");m.detailText:SetWordWrap(true)
        c:Refresh()
    end
    shell:RegisterSection("items",{title=Tr("Item Compendium"),icon="Interface\\Icons\\INV_Misc_Bag_07",frameName="ForeverFieldbookItemsSection",build=build,
        help=Tr("|cffffd100Item Compendium|r\nEvery item you have found, looted or seen offered by a merchant. Each entry lists who or what provided it and how often, with separate counters for finds, quantities and pickpocket loot.\n\n")..
            Tr("|cffffd100Sources|r\nCreature drops and pickpocketing come from the Bestiary; containers from the Treasure Journal; merchant offers from the Merchant's Ledger. Merchant offers show where an item is sold but do not count as finds. Gatherer nodes and fishing are not included.\n\n")..
            Tr("|cffffd100Facts|r\nQuest item status and recipe information (profession, product, reagents) are read from the game when it provides them. Missing facts are shown as not observed; nothing is guessed from names.\n\n")..
            Tr("|cffffd100Filters|r\nThe filter button narrows the list by source, quest items or recipes, and sets the sort order. Hovering an item shows its total finds and category.\n\n")..
            Tr("|cffffd100Your journal|r\nThe compendium follows Account-wide tracking in Options. Bestiary resets do not affect it."),
        onOpen=function() if c.main then c:Refresh() end end})
    journal.onChange=function()
        if c.main and shell.active=="items" and shell:GetFrame():IsShown() then c:Queue() end
    end
    return c
end
