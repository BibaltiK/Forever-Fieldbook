from ui_test_harness import new_ui_client
lua=new_ui_client(['BestiaryLoot.lua'])
lua.execute(r"""
j={entries={[42]={personalEncountered=true}},revision=0,Touch=function(self) self.revision=self.revision+1 end}
UnitGUID=nil -- Existing corpse fixtures have no live unit token.
local a='Creature-0-1-2-3-42-1'
local b='Creature-0-1-2-3-42-2'
slots={{link='item:100',sources={a,3,b,2}},{sources={a,0,b,0}}}
function GetNumLootItems() return #slots end
function GetLootSourceInfo(i) return unpack(slots[i].sources) end
function GetLootSlotLink(i) return slots[i].link end
local f=ns.StartBestiaryLoot(j)
local allocated=#objects
for i=1,100 do assert(ns.StartBestiaryLoot(j)==f) end
eq(#objects,allocated,'Repeated startup must reuse one event listener')
local function fire() f.scripts.OnEvent(f,'LOOT_READY') end
fire();fire()
local loot=j.entries[42].loot
eq(loot.samples,2);eq(loot.items[100].quantity,5);eq(loot.items[100].drops,2)
f=ns.StartBestiaryLoot(j);fire()
eq(loot.samples,2);eq(loot.items[100].quantity,5)
slots={{sources={'Creature-0-1-2-3-42-3',0}}};fire()
eq(loot.samples,3);eq(loot.items[100].drops,2)
slots={{link='item:100',sources={a,1}}};fire();eq(loot.items[100].quantity,5)
slots={{link='item:100',sources={'GameObject-0-1-2-3-42-9',4}}};fire();eq(loot.samples,3)
slots={{link='item:100',sources={secret,4}}};fire();eq(loot.samples,3)
slots={{link='item:100',sources={'Creature-0-1-2-3-42-4',2}}}
function IsFishingLoot() return true end
fire();eq(loot.samples,3)
IsFishingLoot=nil
j.entries[42]={personalEncountered=true};fire();eq(j.entries[42].loot.samples,1)
for i=5,200 do slots[1].sources={'Creature-0-1-2-3-42-'..i,1};fire() end
eq(#j.entries[42].loot.recent,128)
""")
print('PASS: loot quantities, per-corpse samples, duplicate events/reloads, partial loot, source exclusions, reset and bounded history')

lua.execute(r"""
local guid='Creature-0-1-2-3-42-900'
local dead=false
function UnitGUID(unit) if unit=='target' then return guid end end
function UnitName(unit) if unit=='target' then return 'Bandit' end end
function UnitIsDead() return dead end
function GetTime() return now end
j.entries[42]={personalEncountered=true}
local f=j.lootObserver
local function event(name,...) f.scripts.OnEvent(f,name,...) end
local function sent(cast) event('UNIT_SPELLCAST_SENT','player','Bandit',cast,921) end
local function success(cast) event('UNIT_SPELLCAST_SUCCEEDED','player',cast,921) end
slots={{link='item:200',sources={guid,2}}}
event('LOOT_READY');assert(not j.entries[42].loot,'unclassified living source excluded')
sent('Cast-1');event('LOOT_READY');assert(not j.entries[42].pickpocketLoot)
slots={};success('Cast-1') -- READY before success survives autoloot clearing slots.
local pocket=j.entries[42].pickpocketLoot
eq(pocket.samples,1);eq(pocket.items[200].quantity,2);assert(not j.entries[42].loot)
slots={{link='item:200',sources={guid,2}}};event('LOOT_OPENED');eq(pocket.samples,1)
event('LOOT_CLOSED');dead=true;event('LOOT_READY')
eq(j.entries[42].loot.samples,1);eq(j.entries[42].loot.items[200].quantity,2)
event('LOOT_CLOSED');dead=false
sent('Cast-2');event('UNIT_SPELLCAST_FAILED','player','Cast-2',921);event('LOOT_READY');eq(pocket.samples,1)
event('LOOT_CLOSED');sent('Cast-3');success('Cast-3');event('LOOT_READY');eq(pocket.samples,2)
event('LOOT_CLOSED');sent('Cast-4');now=now+4;success('Cast-4');event('LOOT_READY');eq(pocket.samples,2)
-- Two matching names with different GUIDs cannot identify a cast target.
event('LOOT_CLOSED')
function UnitGUID(unit) return unit=='target' and guid or 'Creature-0-1-2-3-42-901' end
function UnitName() return 'Bandit' end
sent('Cast-5');success('Cast-5');event('LOOT_READY');eq(pocket.samples,2)
event('LOOT_CLOSED');event('UNIT_SPELLCAST_SENT','player',secret,secret,secret)
assert(not j.entries[42].loot.items[999])
""")
print('PASS: pickpocket source isolation, event ordering, autoloot, duplicate events, corpse after pick, failures, expiry and ambiguous targets')

lua.execute(r"""
local guid='Creature-0-1-2-3-42-950'
function UnitGUID(unit) if unit=='target' then return guid end end
function UnitName() return 'Bandit' end
function UnitIsDead() return false end
local f=j.lootObserver
local function event(name,...) f.scripts.OnEvent(f,name,...) end
event('PLAYER_ENTERING_WORLD');j.entries[42]={personalEncountered=true};slots={}
event('UNIT_SPELLCAST_SENT','player','Bandit','Cast-empty',921)
event('UNIT_SPELLCAST_SUCCEEDED','player','Cast-empty',921)
local loot=j.entries[42].pickpocketLoot
eq(loot.samples,1);assert(next(loot.items)==nil)
local context=ns.TakePickpocketMoneyContext()
assert(context and context.confirmed,'Successful empty pick supplies bounded cash context')
local savedGUID,reads=UnitGUID,0
function UnitGUID(unit) reads=reads+1;return savedGUID(unit) end
assert(not ns.TakePickpocketMoneyContext());eq(reads,0,'consumed cash evidence skips further unit reads')
event('UNIT_SPELLCAST_SUCCEEDED','player','Cast-empty',921);event('LOOT_READY');event('LOOT_OPENED')
eq(loot.samples,1)
event('LOOT_CLOSED')
event('UNIT_SPELLCAST_SENT','player','Bandit','Cast-fail',921)
event('UNIT_SPELLCAST_FAILED','player','Cast-fail',921);eq(loot.samples,1)
""")
print('PASS: successful empty picks counted once, failed picks excluded and successful empty picks supply cash context')

lua.execute(r"""
local d=ns.PickpocketDiagnostics
d:Log('disabled');eq(#d.rows,0)
d.enabled=true
d:Log('guard',secret,nil,'a|b')
assert(d:Report():find('<restricted>',1,true))
assert(d:Report():find('<nil>',1,true))
for i=1,250 do d:Log('bounded',i) end
eq(#d.rows,200)
d.enabled=false;d:Log('disabled again');eq(#d.rows,200)
""")
print('PASS: opt-in cash diagnostics are bounded and redact restricted values')

lua=new_ui_client(['BestiaryLoot.lua'])
lua.execute(r"""
local sources, guids = {}, {}
for i=1,10 do
    guids[i]='Creature-0-1-2-3-42-'..i
    sources[#sources+1]=guids[i];sources[#sources+1]=1
end
local guidReads, deadReads, typeReads, linkReads = 0, 0, 0, 0
local target=guids[1]
function UnitGUID(unit) guidReads=guidReads+1;if unit=='target' then return target end end
function UnitIsDead() deadReads=deadReads+1;return true end
function GetNumLootItems() return 20 end
function GetLootSourceInfo() return unpack(sources) end
function GetLootSlotType() typeReads=typeReads+1;return 1 end
function GetLootSlotLink(slot) linkReads=linkReads+1;return 'item:'..slot end
local j={entries={[42]={personalEncountered=true}},Touch=function() end}
local f=ns.StartBestiaryLoot(j)
local function event(name) f.scripts.OnEvent(f,name) end
event('LOOT_READY');event('LOOT_OPENED')
print(('20 slots x 10 corpses, READY + OPENED: %d unit GUID reads, %d death checks, %d slot type reads, %d links'):format(guidReads,deadReads,typeReads,linkReads))
eq(j.entries[42].loot.samples,10)
for i=1,20 do eq(j.entries[42].loot.items[i].quantity,10);eq(j.entries[42].loot.items[i].drops,10) end
assert(guidReads<=6 and deadReads<=2,'unit checks must be bounded per snapshot')
eq(typeReads,0,'ordinary corpse windows need no pickpocket money checks')
eq(linkReads,40,'both snapshots must see every eligible item')

sources={'GameObject-0-1-2-3-42-1',1,'Creature-0-1-2-3-999-1',1}
guidReads,deadReads,linkReads=0,0,0;event('LOOT_READY')
eq(guidReads,0);eq(deadReads,0);eq(linkReads,0,'ineligible sources need no unit or link reads')
sources={guids[1],1,guids[2],secret};event('LOOT_READY')
eq(linkReads,0,'a restricted quantity invalidates the entire slot')

local link,amount=nil,3
function GetNumLootItems() return 1 end
function GetLootSourceInfo() return guids[1],amount end
function GetLootSlotLink() return link end
event('LOOT_READY')
link='item:200';event('LOOT_OPENED')
eq(j.entries[42].loot.samples,10);eq(j.entries[42].loot.items[200].quantity,3)
amount=5;event('LOOT_OPENED');amount=1;event('LOOT_OPENED')
eq(j.entries[42].loot.items[200].quantity,5);eq(j.entries[42].loot.items[200].drops,1)
""")
