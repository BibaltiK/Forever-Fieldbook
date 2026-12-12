local _, ns = ...
local Tr=ns.Tr
local I={SCHEMA=1,MAX_ITEMS=5000,MAX_SOURCES=64}
ns.Items=I
for _,key in ipairs({"Read","Text","Integer","Number","Count","Copy","Now","Public"}) do I[key]=ns.Atlas[key] end
I.kinds={creature=Tr("Creature drop"),pickpocket=Tr("Pickpocket"),container=Tr("Container / find"),quest=Tr("Quest reward"),inventory=Tr("Bags and bank"),vendor=Tr("Sold by")}
I.QUEST_CLASS=(Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
I.RECIPE_CLASS=(Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9

function I.Zone()
    local location=ns.Atlas.CurrentLocation and ns.Atlas.CurrentLocation()
    local zone=type(location)=="table" and location.zone
    return I.Text(zone,160,true) and zone or ""
end

-- Recipes are keyed by item when the recipe item was seen, otherwise by spell.
function I.RecipeLabel(journal,key)
    if type(key)=="number" then return journal:ItemName(key) end
    local spellID=tonumber(tostring(key):match("^spell:(%d+)$"))
    local name=spellID and I.Read(C_Spell and C_Spell.GetSpellName,spellID)
    return (I.Text(name,160,true) and name~="" and name) or (Tr("Recipe #")..tostring(spellID or key))
end

function I.SupportsStore(saved)
    if type(saved)~="table" or getmetatable(saved) or (saved.schema~=nil and not I.Integer(saved.schema,0,I.SCHEMA)) then return false end
    if saved.items~=nil and type(saved.items)~="table" then return false end
    return true
end

-- Facts come from non-localised item class IDs and the client's recipe data.
-- Missing data stays "unobserved"; nothing is guessed from names.
function I.Values(fn,...)
    if type(fn)~="function" then return end
    local ok,a,b,c,d,e,f,g=pcall(fn,...)
    if ok and not (issecretvalue and (issecretvalue(a) or issecretvalue(b))) then return a,b,c,d,e,f,g end
end

function I.Classify(e)
    local _,_,_,_,icon,classID,subclassID=I.Values(C_Item and C_Item.GetItemInfoInstant,e.id)
    if I.Integer(icon,1,2147483647) then e.icon=icon end
    if I.Integer(classID,0,100) then
        e.classID=classID;e.subclassID=I.Integer(subclassID,0,1000) and subclassID or nil
        if classID==I.QUEST_CLASS then e.quest={value=true,source="item class",at=I.Now()} end
        if classID==I.RECIPE_CLASS then
            local profession=I.Read(C_Item and C_Item.GetItemSubClassInfo,classID,subclassID)
            e.recipe=e.recipe or {profession=I.Text(profession,64,true) and profession or "",state="unobserved"}
        end
    end
end

-- The product and reagents come from the recipe schematic when the client exposes it.
local function observeSchematic(e,now)
    if not e.recipe or e.recipe.state=="observed" or not C_TradeSkillUI then return end
    local _,spellID=I.Values(C_Item and C_Item.GetItemSpell,e.id)
    if not I.Integer(spellID,1,2147483647) then return end
    local schematic=I.Read(C_TradeSkillUI.GetRecipeSchematic,spellID,false)
    if type(schematic)~="table" then return end
    local product=I.Integer(schematic.outputItemID,1,2147483647) and schematic.outputItemID or nil
    local reagents={}
    for _,slot in ipairs(type(schematic.reagentSlotSchematics)=="table" and schematic.reagentSlotSchematics or {}) do
        local first=type(slot.reagents)=="table" and slot.reagents[1]
        if first and I.Integer(first.itemID,1,2147483647) and I.Integer(slot.quantityRequired,1,1000000) then
            reagents[#reagents+1]={itemID=first.itemID,quantity=slot.quantityRequired}
        end
    end
    if product and #reagents>0 then
        e.recipe.product=product;e.recipe.reagents=reagents;e.recipe.spellID=spellID
        e.recipe.state="observed";e.recipe.at=now
    end
end

-- Recipe tooltips name the product and reagents as item links. Learned or not,
-- the tooltip is readable; /fieldbook items recipe <itemID> prints its lines.
function I.TooltipLines(itemID)
    local data=I.Read(C_TooltipInfo and C_TooltipInfo.GetItemByID,itemID)
    local out={}
    if type(data)~="table" or type(data.lines)~="table" then return out end
    for _,line in ipairs(data.lines) do
        if type(line)=="table" then
            local text=I.Public(line.leftText) and line.leftText or ""
            out[#out+1]={type=I.Public(line.type) and line.type or nil,text=type(text)=="string" and text or ""}
        end
    end
    return out
end

local function plainText(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|H.-|h(.-)|h","%1"))
end

function I.ParseRecipe(recipeID)
    local types=Enum and Enum.TooltipDataLineType or {}
    local product,reagents,seen=nil,{},{}
    for _,line in ipairs(I.TooltipLines(recipeID)) do
        local plain=plainText(line.text)
        local quantity=tonumber(plain:match("x(%d+)") or plain:match("×(%d+)") or plain:match("%((%d+)%)") or "1") or 1
        for id in line.text:gmatch("|Hitem:(%d+)") do
            id=tonumber(id)
            if id and id~=recipeID then
                if not product and (line.type==types.LearnableSpell or line.type==types.ItemSpellTriggerLearn) then product=id
                elseif not seen[id] then seen[id]=true;reagents[#reagents+1]={itemID=id,quantity=quantity} end
            end
        end
    end
    return product,reagents
end

function I.ObserveRecipe(journal,e,now)
    if not e.recipe then return end
    if e.recipe.state~="observed" then observeSchematic(e,now) end
    if e.recipe.state~="observed" then
        local product,reagents=I.ParseRecipe(e.id)
        if product then
            e.recipe.product=product;e.recipe.reagents=reagents;e.recipe.state="observed";e.recipe.at=now
        end
    end
    if e.recipe.state=="observed" then
        local _,spellID=I.Values(C_Item and C_Item.GetItemSpell,e.id)
        if I.Integer(spellID,1,2147483647) then journal:Adopt(spellID,e.id) end
        if e.recipe.product then journal:Relate(e.recipe.product,e.id,nil,true) end
        for _,r in ipairs(e.recipe.reagents or {}) do journal:Relate(r.itemID,e.id,r.quantity,false) end
    end
end

function ns.CreateItemsJournal(saved)
    local readOnly=ns.InitializationBlocked or not I.SupportsStore(saved)
    local db=readOnly and {} or saved
    db.items=db.items or {};db.schema=I.SCHEMA
    local j={db=db,items={},cache={},metadata={},requested={},readOnly=readOnly,revision=0,invalid=0}
    for id,e in pairs(db.items) do
        if I.Integer(id,1,2147483647) and type(e)=="table" and e.id==id and type(e.sources)=="table" then
            j.items[id]=e
        else j.invalid=j.invalid+1 end
    end
    function j:Changed(id)
        self.revision=self.revision+1
        if id then self.cache[id]=nil else self.cache={} end
        if self.onChange then self.onChange(id) end
    end
    function j:Entry(itemID)
        local e=self.items[itemID]
        if e then return e end
        if I.Count(self.items)>=I.MAX_ITEMS then return nil,Tr("5,000-item limit reached; existing entries are preserved.") end
        e={id=itemID,sources={},firstSeen=I.Now()}
        self.items[itemID]=e;db.items[itemID]=e
        I.Classify(e);I.ObserveRecipe(self,e,I.Now())
        return e
    end
    -- countsAsFind is true once per corpse/container/recorded encounter, so
    -- repeated autoloot snapshots of the same source do not inflate the counter.
    function j:Observe(itemID,src,quantity,countsAsFind)
        if self.readOnly or not I.Integer(itemID,1,2147483647) then return end
        local e,err=self:Entry(itemID);if not e then return nil,err end
        local s=e.sources[src.key]
        if not s then
            if I.Count(e.sources)>=I.MAX_SOURCES then return nil,Tr("Source limit reached for this item.") end
            s={key=src.key,kind=src.kind,name=src.name or "",zone=src.zone or "",creatureID=src.creatureID,count=0,quantity=0,first=I.Now(),last=I.Now()}
            e.sources[src.key]=s
        end
        if countsAsFind then s.count=s.count+1 end
        if quantity and quantity>0 then s.quantity=s.quantity+quantity end
        s.last=I.Now()
        if e.recipe and e.recipe.state~="observed" then I.ObserveRecipe(self,e,I.Now()) end
        self:Changed(itemID);return e
    end
    -- A sale offer is a sighting of availability, not a find, so it adds no count.
    function j:Offer(itemID,src)
        if self.readOnly or not I.Integer(itemID,1,2147483647) then return end
        local e,err=self:Entry(itemID);if not e then return nil,err end
        local s=e.sources[src.key]
        if not s then
            if I.Count(e.sources)>=I.MAX_SOURCES then return nil,Tr("Source limit reached for this item.") end
            s={key=src.key,kind=src.kind,name=src.name or "",zone=src.zone or "",count=0,quantity=0,first=I.Now(),last=I.Now()}
            e.sources[src.key]=s
        end
        s.last=I.Now();self:Changed(itemID);return e
    end
    function j:Totals(e)
        local t={finds=0,quantity=0,pickpocket=0,sold=false}
        for _,s in pairs(e.sources) do
            if s.kind=="vendor" then t.sold=true
            else
                t.finds=t.finds+s.count;t.quantity=t.quantity+s.quantity
                if s.kind=="pickpocket" then t.pickpocket=t.pickpocket+s.count end
            end
        end
        return t
    end
    function j:ItemName(itemID)
        local cached=self.metadata[itemID]
        if not cached then
            local name=I.Read(C_Item and C_Item.GetItemNameByID,itemID) or I.Read(C_Item and C_Item.GetItemInfo,itemID)
            if I.Text(name,160,true) and name~="" then
                self.metadata[itemID]=name;cached=name
            end
        end
        if not cached and not self.requested[itemID] then
            self.requested[itemID]=true;self.pendingNames=true;I.Read(C_Item and C_Item.RequestLoadItemDataByID,itemID)
        end
        return cached or Tr("Item #")..itemID..Tr(" (details pending)")
    end
    function j:Quality(itemID)
        local q=I.Read(C_Item and C_Item.GetItemQualityByID,itemID)
        return I.Integer(q,0,8) and q or 1
    end
    function j:Sorted(e)
        local rows={}
        for _,s in pairs(e.sources) do rows[#rows+1]=s end
        table.sort(rows,function(a,b)
            if a.count~=b.count then return a.count>b.count end
            return a.key<b.key
        end)
        return rows
    end
    -- A recipe relation makes its product and reagents entries even before they
    -- are found, so the compendium shows what each item is used for.
    function j:Relate(itemID,recipeID,quantity,isProduct)
        if self.readOnly or not I.Integer(itemID,1,2147483647) then return end
        local e=self.items[itemID]
        if not e then
            if I.Count(self.items)>=I.MAX_ITEMS then return end
            e={id=itemID,sources={},firstSeen=I.Now()}
            self.items[itemID]=e;self.db.items[itemID]=e
            I.Classify(e)
        end
        if isProduct then
            e.madeBy=e.madeBy or {};e.madeBy[recipeID]=true
        else
            e.neededFor=e.neededFor or {};e.neededFor[recipeID]=quantity or 1
        end
        self:Changed(itemID)
    end
    function j:MadeBy(itemID)
        local e=self.items[itemID];local rows={}
        for id in pairs(e and e.madeBy or {}) do rows[#rows+1]=id end
        table.sort(rows);return rows
    end
    function j:NeededFor(itemID)
        local e=self.items[itemID];local rows={}
        for id,quantity in pairs(e and e.neededFor or {}) do rows[#rows+1]={recipe=id,quantity=quantity} end
        table.sort(rows,function(a,b) return tostring(a.recipe)<tostring(b.recipe) end);return rows
    end
    -- Recipes read from a profession window are keyed by spell until their recipe
    -- item is observed; the relations then move to that item.
    function j:Adopt(spellID,itemID)
        if self.readOnly then return end
        local key="spell:"..spellID
        for _,e in pairs(self.items) do
            if e.madeBy and e.madeBy[key] then e.madeBy[key]=nil;e.madeBy[itemID]=true end
            if e.neededFor and e.neededFor[key]~=nil then e.neededFor[itemID]=e.neededFor[key];e.neededFor[key]=nil end
        end
        self:Changed()
    end
    function j:LastSeen(e)
        local last=0
        for _,s in pairs(e.sources) do if (s.last or 0)>last then last=s.last end end
        return last
    end
    -- f: query, source (a source kind), quest, recipe, sort ("name", "finds", "quantity", "recent").
    function j:List(f)
        f=f or {};local rows={}
        local query=I.Text(f.query,200,true) and f.query:lower() or ""
        for id,e in pairs(self.items) do
            local totals=self:Totals(e)
            local sourceMatch=not f.source
            if f.source then for _,s in pairs(e.sources) do if s.kind==f.source then sourceMatch=true end end end
            local questMatch=not f.quest or (e.quest and e.quest.value==true)
            local recipeMatch=not f.recipe or e.recipe~=nil
            local related=f.relations==true and (e.madeBy~=nil or e.neededFor~=nil)
            if (totals.finds>0 or totals.sold or related) and sourceMatch and questMatch and recipeMatch then
                local title=self:ItemName(id)
                if title:lower():find(query,1,true) then
                    rows[#rows+1]={id=id,entry=e,totals=totals,title=title}
                end
            end
        end
        local sort=f.sort
        table.sort(rows,function(a,b)
            if sort=="finds" and a.totals.finds~=b.totals.finds then return a.totals.finds>b.totals.finds end
            if sort=="quantity" and a.totals.quantity~=b.totals.quantity then return a.totals.quantity>b.totals.quantity end
            if sort=="recent" then
                local la,lb=j:LastSeen(a.entry),j:LastSeen(b.entry)
                if la~=lb then return la>lb end
            end
            if a.title:lower()~=b.title:lower() then return a.title:lower()<b.title:lower() end
            return a.id<b.id
        end)
        return rows
    end
    -- Localised class name from the client, or a plain fallback.
    function j:CategoryLines(e)
        local lines={}
        if e.quest and e.quest.value then lines[#lines+1]=Tr("Quest item") end
        if e.recipe then
            local profession=e.recipe.profession~="" and e.recipe.profession or Tr("unknown profession")
            lines[#lines+1]=Tr("Recipe: ")..profession
        end
        if e.classID then
            local className=I.Read(GetItemClassInfo,e.classID)
            if I.Text(className,64,true) and className~="" then lines[#lines+1]=Tr("Category: ")..className end
        end
        return lines
    end
    return j
end

-- One-time import of the character's existing Bestiary loot into this store.
function I.ImportBestiary(journal,mainDB)
    if journal.db.bestiaryImported or type(mainDB)~="table" or type(mainDB.bestiary)~="table" then return end
    local function import(entries,field,pocket)
        for id,e in pairs(entries or {}) do
            local loot=type(e)=="table" and e[field]
            if type(loot)=="table" and type(loot.items)=="table" and I.Integer(id,1,2147483647) then
                for itemID,item in pairs(loot.items) do
                    if I.Integer(itemID,1,2147483647) and type(item)=="table" and I.Integer(item.quantity,0,1000000000) then
                        local key=(pocket and "pickpocket:" or "creature:")..id
                        local src={key=key,kind=pocket and "pickpocket" or "creature",name=I.Text(e.name,160,true) and e.name or "",creatureID=id,zone=""}
                        local ok=journal:Observe(itemID,src,0,false)
                        if ok then
                            local s=ok.sources[key]
                            s.count=s.count+(I.Integer(item.drops,0,1000000000) and item.drops or 0)
                            s.quantity=s.quantity+item.quantity;s.imported=true
                        end
                    end
                end
            end
        end
    end
    import(mainDB.bestiary.entries,"loot",false)
    import(mainDB.bestiary.entries,"pickpocketLoot",true)
    journal.db.bestiaryImported=true;journal:Changed()
end

-- Accepted characters merge additively; item identities are global.
function I.Merge(target,source)
    target.items=target.items or {}
    for id,e in pairs(source.items or {}) do
        local prior=target.items[id]
        if not prior then target.items[id]=I.Copy(e)
        else
            prior.sources=prior.sources or {}
            for key,s in pairs(e.sources or {}) do
                local ps=prior.sources[key]
                if not ps then prior.sources[key]=I.Copy(s)
                else
                    ps.count=ps.count+s.count;ps.quantity=ps.quantity+s.quantity
                    ps.first=math.min(ps.first or s.first or 0,s.first or 0);ps.last=math.max(ps.last or 0,s.last or 0)
                end
            end
            prior.recipe=prior.recipe or e.recipe;prior.quest=prior.quest or e.quest
            prior.icon=prior.icon or e.icon;prior.classID=prior.classID or e.classID;prior.subclassID=prior.subclassID or e.subclassID
        end
    end
    for field,value in pairs(source) do if target[field]==nil then target[field]=I.Copy(value) end end
end
