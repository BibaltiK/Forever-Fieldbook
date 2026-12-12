local _, ns = ...
local Tr=ns.Tr
local I=ns.Items

local function paused()
    return ns.InitializationBlocked or I.active==nil or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("items")
end

-- Bestiary loot: called once per corpse and item; `first` marks the item's
-- first appearance in that corpse, which is the only counted find.
function ns.ItemsRecordDrop(creatureID,name,itemID,quantity,pocket,first)
    if paused() then return end
    local key=(pocket and "pickpocket:" or "creature:")..creatureID
    I.active:Observe(itemID,{key=key,kind=pocket and "pickpocket" or "creature",name=name,zone=I.Zone(),creatureID=creatureID},quantity,first==true)
end

-- Treasure: contents of one recorded encounter.
function ns.ItemsRecordContents(kind,encounter)
    if paused() or type(encounter.items)~="table" then return end
    local zone=encounter.location and encounter.location.zone or ""
    for _,item in ipairs(encounter.items) do
        if item.itemID then
            I.active:Observe(item.itemID,{key="container:"..kind.id,kind="container",name=kind.name,zone=zone},item.quantity,true)
        end
    end
end

-- Quest turn-in: guaranteed rewards always; the chosen reward only when the
-- reward request was observed (Annals supplies `chosen` or `single`).
-- Reward items reach the bags after the turn-in; the bag check must not count
-- them again. Expectations expire quickly so a later real receipt still counts.
local rewardExpected={}
local rewardExpectedAt=0
function ns.ItemsRecordQuestReward(questID,title,reward,zoneName)
    if paused() or type(reward)~="table" or not I.Integer(questID,1,2147483647) then return end
    local key="quest:"..questID
    local zone=I.Text(zoneName,160,true) and zoneName or I.Zone()
    local function record(v)
        if type(v)=="table" and v.itemID then
            local quantity=v.quantity or 1
            I.active:Observe(v.itemID,{key=key,kind="quest",name=I.Text(title,160,true) and title or "",zone=zone},quantity,true)
            if rewardExpectedAt==0 or (GetTime and GetTime()-rewardExpectedAt>30) then rewardExpected={} end
            rewardExpected[v.itemID]=(rewardExpected[v.itemID] or 0)+quantity
            rewardExpectedAt=GetTime and GetTime() or 0
        end
    end
    for _,v in ipairs(reward.automatic or {}) do record(v) end
    record(reward.chosen or reward.single)
end

-- Merchant Ledger: offers from a completed or partial merchant scan.
function ns.ItemsRecordVendor(vendorName,rows)
    if paused() or not I.Text(vendorName,160,true) then return end
    local zone=I.Zone()
    for _,row in ipairs(rows) do
        if row.itemID then I.active:Offer(row.itemID,{key="vendor:"..vendorName,kind="vendor",name=vendorName,zone=zone}) end
    end
end

-- Every item tooltip in the client (bags, chat, Bestiary, Treasure, Ledger) gets
-- the compendium lines once the item is in the journal.
local tooltipHooked=false
local function addTooltipLines(tooltip,data)
    local journal=I.active
    if not journal or ns.InitializationBlocked or (ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("items")) then return end
    local itemID=type(data)=="table" and I.Integer(data.id,1,2147483647) and data.id or nil
    if not itemID then
        local ok,_,link=pcall(tooltip.GetItem,tooltip)
        itemID=ok and type(link)=="string" and tonumber(link:match("item:(%d+)")) or nil
    end
    local e=itemID and journal.items[itemID]
    if not e then return end
    local totals=journal:Totals(e)
    tooltip:AddLine(" ")
    tooltip:AddDoubleLine(Tr("Total finds"),tostring(totals.finds),0.7,0.7,0.7,1,1,1)
    tooltip:AddDoubleLine(Tr("Items observed"),tostring(totals.quantity),0.7,0.7,0.7,1,1,1)
    if totals.pickpocket>0 then tooltip:AddDoubleLine(Tr("Pickpocket finds"),tostring(totals.pickpocket),0.7,0.7,0.7,1,1,1) end
    for _,line in ipairs(journal:CategoryLines(e)) do tooltip:AddLine(line,0.45,0.85,1) end
    for _,recipeKey in ipairs(journal:MadeBy(itemID)) do
        tooltip:AddLine(Tr("Made by recipe: ")..I.RecipeLabel(journal,recipeKey),0.45,0.85,1)
    end
    for _,need in ipairs(journal:NeededFor(itemID)) do
        tooltip:AddLine(Tr("Needed for recipe: ")..I.RecipeLabel(journal,need.recipe).." × "..need.quantity,0.45,0.85,1)
    end
    if e.recipe and e.recipe.state~="observed" then tooltip:AddLine(Tr("Creates / reagents: not observed on this client yet"),0.6,0.6,0.6) end
end

-- One-time imports for existing characters. Markers live in this character's
-- store, so each character imports its own data once into the store in use.
local function bagList(bank)
    local E=Enum and Enum.BagIndex
    local list={}
    if bank then
        list[1]=E and E.Bank or -1
        for i=1,7 do list[#list+1]=(E and E["BankBag_"..i]) or (5+i) end
    else
        list[1]=E and E.Backpack or 0
        for i=1,4 do list[#list+1]=(E and E["Bag_"..i]) or i end
    end
    return list
end

local function importInventory(journal,bank)
    local zone,count=I.Zone(),0
    local name=bank and Tr("Bank") or Tr("Bags")
    local key=bank and "inventory:bank" or "inventory:bags"
    for _,bag in ipairs(bagList(bank)) do
        local slots=I.Read(C_Container and C_Container.GetContainerNumSlots,bag)
        if I.Integer(slots,0,200) then
            for slot=1,slots do
                local info=I.Read(C_Container and C_Container.GetContainerItemInfo,bag,slot)
                local itemID=type(info)=="table" and I.Integer(info.itemID,1,2147483647) and info.itemID
                local stack=type(info)=="table" and I.Integer(info.stackCount,1,1000000) and info.stackCount or 1
                if itemID and journal:Observe(itemID,{key=key,kind="inventory",name=name,zone=zone},stack,true) then count=count+1 end
            end
        end
    end
    return count
end

-- Quest-class items in the bags, by item ID. Compared between bag updates to
-- catch items a quest giver hands over, which no quest reward records.
local questCounts
local function questBagTotals()
    local totals={}
    for _,bag in ipairs(bagList(false)) do
        local slots=I.Read(C_Container and C_Container.GetContainerNumSlots,bag)
        if I.Integer(slots,0,200) then
            for slot=1,slots do
                local info=I.Read(C_Container and C_Container.GetContainerItemInfo,bag,slot)
                local itemID=type(info)=="table" and I.Integer(info.itemID,1,2147483647) and info.itemID
                if itemID then
                    local _,_,_,_,_,classID=I.Values(C_Item and C_Item.GetItemInfoInstant,itemID)
                    if classID==I.QUEST_CLASS then
                        totals[itemID]=(totals[itemID] or 0)+(I.Integer(info.stackCount,1,1000000) and info.stackCount or 1)
                    end
                end
            end
        end
    end
    return totals
end

local function scanQuestBags(record)
    local now=questBagTotals()
    if questCounts and record and I.active then
        for itemID,count in pairs(now) do
            local gained=count-(questCounts[itemID] or 0)
            if rewardExpectedAt~=0 and GetTime and GetTime()-rewardExpectedAt<=30 then gained=gained-(rewardExpected[itemID] or 0) end
            if gained>0 then
                I.active:Observe(itemID,{key="quest:received",kind="quest",name=Tr("Received from a quest"),zone=I.Zone()},gained,true)
            end
        end
    end
    questCounts=now
end

local function importQuests(journal,annals)
    local done=0
    for _,e in ipairs(type(annals)=="table" and type(annals.events)=="table" and annals.events or {}) do
        if type(e)=="table" and e.kind=="completed" and type(e.reward)=="table" then
            ns.ItemsRecordQuestReward(e.reward.questID,e.title,e.reward,type(e.location)=="table" and e.location.zone or nil)
            done=done+1
        end
    end
    return done
end

-- Known recipes of the profession window that is open. Each spell is read once.
-- Returns the number of new recipes and the number of recipes listed.
local function scanKnownRecipes(journal,personal)
    if not C_TradeSkillUI or type(C_TradeSkillUI.GetAllRecipeIDs)~="function" then return 0,0 end
    local ids=I.Read(C_TradeSkillUI.GetAllRecipeIDs)
    if type(ids)~="table" then return 0,0 end
    personal.recipeSeen=personal.recipeSeen or {}
    local added=0
    for _,spellID in ipairs(ids) do
        if I.Integer(spellID,1,2147483647) and not personal.recipeSeen[spellID] then
            local schematic=I.Read(C_TradeSkillUI.GetRecipeSchematic,spellID,false)
            if type(schematic)=="table" then
                personal.recipeSeen[spellID]=true
                local product=I.Integer(schematic.outputItemID,1,2147483647) and schematic.outputItemID or nil
                if product then
                    local key="spell:"..spellID
                    journal:Relate(product,key,nil,true)
                    for _,slot in ipairs(type(schematic.reagentSlotSchematics)=="table" and schematic.reagentSlotSchematics or {}) do
                        local first=type(slot.reagents)=="table" and slot.reagents[1]
                        if first and I.Integer(first.itemID,1,2147483647) and I.Integer(slot.quantityRequired,1,1000000) then
                            journal:Relate(first.itemID,key,slot.quantityRequired,false)
                        end
                    end
                    added=added+1
                end
            end
        end
    end
    return added,#ids
end

local frame
-- Runs every pending import. Returns the completed-import lines and an optional
-- hint. Bank contents are only readable after the bank was shown.
function ns.ItemsRunImports()
    local lines={}
    if ns.InitializationBlocked or not I.active then return {Tr("Item Compendium is not available right now.")} end
    local personal=ForeverFieldbookItemsDB or {}
    personal.imports=personal.imports or {}
    local journal=I.active
    if journal.readOnly then return {Tr("Saved item data is read-only; no import was run.")} end
    local hint,worked
    if not personal.imports.quests and ForeverFieldbookAnnalsDB then
        worked=true
        local n=importQuests(journal,ForeverFieldbookAnnalsDB)
        personal.imports.quests=true
        lines[#lines+1]=string.format(Tr("Quest rewards imported from the Adventurer's Annals: %d completions."),n)
    end
    if not personal.imports.bags then
        worked=true
        local n=importInventory(journal,false)
        personal.imports.bags=true
        lines[#lines+1]=string.format(Tr("Bag contents imported: %d stacks."),n)
    end
    if not personal.imports.bank then
        if I.bankOpened then
            worked=true
            local n=importInventory(journal,true)
            personal.imports.bank=true
            lines[#lines+1]=string.format(Tr("Bank contents imported: %d stacks."),n)
        else
            hint=Tr("Bank contents: open your bank once; the import runs then, or use /fieldbook items again.")
        end
    end
    local added,listed=scanKnownRecipes(journal,personal)
    if added>0 then
        worked=true
        lines[#lines+1]=string.format(Tr("Known recipes imported: %d."),added)
    end
    if listed==0 and not hint then
        hint=Tr("Known recipes: open each profession window once; /fieldbook items then reads them.")
    end
    if worked then lines[#lines+1]=Tr("This import runs only once per character and will not repeat.") end
    if #lines==0 and not hint then lines[#lines+1]=Tr("Item Compendium imports are already complete for this character; they will not run again.") end
    return lines,hint,worked==true
end

local function announce(lines)
    if not DEFAULT_CHAT_FRAME then return end
    for _,line in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage("|cff80d0ffFFB:|r "..line) end
end

local function startFrame()
    if frame then return end
    frame=CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:RegisterEvent("BANKFRAME_OPENED")
    frame:RegisterEvent("BAG_UPDATE_DELAYED")
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    frame:RegisterEvent("TRADE_SKILL_SHOW")
    frame:SetScript("OnEvent",function(_,event,...)
        if event=="BANKFRAME_OPENED" then I.bankOpened=true end
        if ns.InitializationBlocked or not I.active then return end
        if event=="TRADE_SKILL_SHOW" then
            -- The recipe list fills in after the window opens.
            C_Timer.After(1,function()
                if ns.InitializationBlocked or not I.active or not ForeverFieldbookItemsDB then return end
                local added=scanKnownRecipes(I.active,ForeverFieldbookItemsDB)
                if added>0 then announce({string.format(Tr("Known recipes imported: %d."),added)}) end
            end)
            return
        end
        if event=="BAG_UPDATE_DELAYED" then
            if questCounts then scanQuestBags(true) else scanQuestBags(false) end
            return
        elseif event=="GET_ITEM_INFO_RECEIVED" then
            local journal=I.active
            if journal.pendingNames then
                local still=false
                for id in pairs(journal.requested) do if not journal.metadata[id] then still=true end end
                journal.pendingNames=still
                journal:Changed()
            end
            return
        end
        if event=="PLAYER_LOGIN" then
            -- Container contents may not be readable on the login frame itself.
            C_Timer.After(3,function()
                if ns.InitializationBlocked or not I.active then return end
                local lines,hint=ns.ItemsRunImports()
                if #lines>0 then announce(lines) end
                if hint then announce({hint}) end
                scanQuestBags(false)
            end)
        else
            local lines,_,worked=ns.ItemsRunImports()
            if worked then announce(lines) end
        end
    end)
end

-- /fieldbook items recipe <itemID>: prints the recipe tooltip as the parser reads it.
function ns.ItemsRecipeDebug(itemID)
    if not I.Integer(itemID,1,2147483647) then return {Tr("Usage: /fieldbook items recipe <itemID>")} end
    local lines={}
    local rows=I.TooltipLines(itemID)
    lines[#lines+1]=string.format(Tr("Recipe %d: %d tooltip lines"),itemID,#rows)
    for i,row in ipairs(rows) do
        lines[#lines+1]=string.format("%d [%s] %s",i,tostring(row.type),(row.text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("|H.-|h(.-)|h","%1")))
    end
    local product,reagents=I.ParseRecipe(itemID)
    lines[#lines+1]=Tr("Parsed product: ")..(product and tostring(product) or Tr("not found"))
    local ids={}
    for _,r in ipairs(reagents) do ids[#ids+1]=r.itemID.." × "..r.quantity end
    lines[#lines+1]=Tr("Parsed reagents: ")..(#ids>0 and table.concat(ids,", ") or Tr("none"))
    return lines
end

function ns.InitializeItems(shell)
    if ns.InitializationBlocked then return end
    if not tooltipHooked and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        tooltipHooked=true
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,addTooltipLines)
    end
    if ForeverFieldbookItemsDB==nil then ForeverFieldbookItemsDB={} end
    local personal=ForeverFieldbookItemsDB
    if I.SupportsStore(personal) then I.ImportBestiary(ns.CreateItemsJournal(personal),ForeverFieldbookDB) end
    local store=personal
    if ns.SelectSectionStorage then store=ns.SelectSectionStorage("items",personal) end
    local journal=ns.CreateItemsJournal(store)
    I.active=journal
    startFrame()
    return ns.CreateItemsBook(journal,shell)
end
