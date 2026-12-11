"""Lifecycle tests; mocks do not emulate WoW's secret-value/rendering engine."""
from pathlib import Path
from lua_files import lua_path
import sys
import xml.etree.ElementTree as ET
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / '.codex-test-deps'))
from lupa.lua51 import LuaRuntime

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns, frames, UIParent = {}, {}, {}
secret = setmetatable({}, {__tostring=function() error('secret stringify') end,
    __concat=function() error('secret concat') end})
function issecretvalue(v) return rawequal(v,secret) end
secretTables, forbiddenTables = {}, {}
function issecrettable(v) return secretTables[v] == true or rawequal(v,secret) end
function canaccesstable(v) return not forbiddenTables[v] end
local methods = {}
function methods:SetScript(k,f) self.scripts[k]=f end
function methods:GetScript(k) return self.scripts[k] end
function methods:SetShown(v) self.shown=v end
function methods:SetSize(w,h) self.width=w;self.height=h end
function methods:SetFrameStrata() end
function methods:SetClampedToScreen() end
function methods:SetMovable(v) self.movable=v end
function methods:EnableMouse(value) self.mouseEnabled=value end
function methods:SetAlpha(value) self.alpha=value end
function methods:RegisterForDrag() end
function methods:RegisterForClicks(...) self.clicks={...} end
function methods:StartMoving() self.moving=true end
function methods:StopMovingOrSizing() self.moving=false end
function methods:SetAllPoints() end
function methods:SetColorTexture(r,g,b,a) self.alpha=a end
function methods:SetTexture(value) self.image=value end
function methods:GetTexture() return self.image end
function methods:AddMaskTexture(value) self.mask=value end
function methods:SetJustifyH() end
function methods:SetPoint(...) self.point={...} end
function methods:GetPoint() return unpack(self.point) end
function methods:ClearAllPoints() self.point=nil end
function methods:SetTextColor(...) self.color={...} end
function IsShiftKeyDown() return shiftDown == true end
function methods:SetText(v) self.text=v end
function methods:GetText() error('text readback') end
function methods:Hide() self.shown=false end
function methods:Show() self.shown=true end
function methods:RegisterEvent(event) self.events[event]=true end
function methods:RegisterUnitEvent(event,...) self.events[event]={...} end
function methods:UnregisterAllEvents() self.events={} end
local function object() return setmetatable({scripts={},events={},strings={}}, {__index=methods}) end
function methods:CreateFontString()
    local f=object(); table.insert(self.strings,f); return f
end
function methods:CreateTexture() self.texture=object(); return self.texture end
function methods:CreateMaskTexture() return object() end
function CreateFrame(_,name,parent)
    local f=object(); f.parent=parent; frames[#frames+1]=f
    if name then _G[name]=f end
    return f
end
now=0
function GetTime() return now end
exists,enemy,controlled,targetPlayer=true,true,false,false
function UnitGUID() return "Creature-0-1-2-3-42-1" end
function UnitExists() return exists end
function UnitIsPlayer() return targetPlayer end
function UnitIsEnemy() return enemy end
function UnitPlayerControlled() return controlled end
function UnitIsUnit(u) return u=='alias' end
function UnitCastingInfo()
    if casting then return secret,nil,nil,nil,nil,nil,nil,secret,castID,71 end
end
function UnitChannelInfo()
    if channel then return secret,nil,nil,nil,nil,nil,nil,castID,nil,nil,72 end
end
auras={player={},target={}}
C_UnitAuras={GetAuraDataByIndex=function(unit,index,filter)
    assert(filter==(unit=='player' and 'HARMFUL' or 'HELPFUL'))
    return auras[unit][index]
end}
C_Spell={GetSpellInfo=function(id)
    if issecretvalue(id) then return {castTime=secret} end
    return {castTime=id==99 and 0 or 1500}
end,GetSpellName=function(id) return issecretvalue(id) and secret or 'Spell name' end}
function fire(event,...) frames[1].scripts.OnEvent(frames[1],event,...) end
function advance(seconds)
    now=now+seconds
    local panel=ForeverFieldbookSpellIDWindow
    if panel.shown then panel.scripts.OnUpdate(panel,seconds) end
end
''')
lua.execute(lua_path('Locale.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', lua.globals().ns)
lua.execute(lua_path('SpellIDWindow.lua').read_text(), 'ForeverFieldbook', lua.globals().ns)
bindings = {node.attrib['name']: node for node in ET.parse(Path(__file__).resolve().parents[1] / 'Bindings.xml').getroot()}
for action in ('AZEROTHFIELDBOOK_PIN_CAST', 'AZEROTHFIELDBOOK_UNPIN_CAST'):
    assert bindings[action].attrib['category'] == 'BINDING_HEADER_AZEROTHFIELDBOOK'
    lua.execute(bindings[action].text)  # Safe before initialization.
lua.execute('function pinBinding() ' + bindings['AZEROTHFIELDBOOK_PIN_CAST'].text + ' end')
lua.execute('function unpinBinding() ' + bindings['AZEROTHFIELDBOOK_UNPIN_CAST'].text + ' end')
lua.execute(r'''
db={}
ns.SpellIDWindow:Initialize(db)
local panel=ForeverFieldbookSpellIDWindow
local cast,instant,debuff,buff=frames[3],frames[4],frames[7],frames[8]
local function id(row) return row.strings[2].text end
assert(panel.shown and panel.movable and panel.texture.alpha==0.35)
assert(db.displaySpellIDWindow and not db.spellIDWindowLocked and not db.spellIDWindowIndefinite)
assert(not cast.shown and not buff.shown)
panel.scripts.OnDragStart(panel); assert(panel.moving)
panel:SetPoint('CENTER',UIParent,'CENTER',12,34)
panel.scripts.OnDragStop(panel)
assert(db.spellIDWindowPosition.point=='BOTTOM' and db.spellIDWindowPosition.x==12 and db.spellIDWindowPosition.y==12)
db.spellIDWindowLocked=true; db.spellIDWindowAlpha=0.6
ns.SpellIDWindow:ApplySettings()
panel.scripts.OnDragStart(panel)
assert(not panel.moving and not panel.movable and panel.texture.alpha==0.6)
auras.target={{sourceUnit='target',auraInstanceID=1,spellId=123,name='Rushing Charge',dispelName='Magic'}}
fire('UNIT_AURA','target',{})
assert(buff.shown and id(buff)==123 and buff.strings[3].text=='Magic')
assert(buff.strings[4].text=='Rushing Charge')
advance(60)
auras.player={{sourceUnit='target',auraInstanceID=2,spellId=secret,name=secret,dispelName=secret}}
fire('UNIT_AURA','player',{})
assert(debuff.shown and rawequal(id(debuff),secret))
fire('UNIT_AURA','target',{}) -- Same instance must not extend its expiry.
advance(60)
assert(not buff.shown and debuff.shown)
fire('UNIT_AURA','target',{updatedAuraInstanceIDs={1}})
assert(buff.shown)
advance(60)
assert(not debuff.shown and buff.shown)
auras.target={}; fire('PLAYER_TARGET_CHANGED')
assert(buff.shown) -- Historical observations survive target changes/removal.
advance(60); assert(not buff.shown)
casting,castID=true,456
fire('UNIT_SPELLCAST_START','target')
assert(cast.shown and id(cast)==456)
casting=false
fire('UNIT_SPELLCAST_SUCCEEDED','target',secret,456,71)
assert(not instant.shown)
channel,castID=true,secret
fire('UNIT_SPELLCAST_CHANNEL_START','target')
assert(rawequal(id(cast),secret))
fire('UNIT_SPELLCAST_SUCCEEDED','target',secret,secret,72)
assert(not instant.shown)
channel=false
fire('UNIT_SPELLCAST_SUCCEEDED','focus',secret,99,80)
assert(not instant.shown)
fire('UNIT_SPELLCAST_SUCCEEDED','alias',secret,99,80)
instant=cast
assert(instant.shown and id(instant)==99)
fire('UNIT_SPELLCAST_SUCCEEDED','target',secret,secret,81)
assert(rawequal(id(cast),secret) and not frames[4].shown, 'all unpinned casts share one live slot')
-- Secret cast time never becomes a comparison or a claim of a confirmed instant.
db.spellIDWindowIndefinite=true; ns.SpellIDWindow:ApplySettings()
advance(121); assert(cast.shown and instant.shown)
db.spellIDWindowIndefinite=false; ns.SpellIDWindow:ApplySettings()
advance(1); assert(not cast.shown and not instant.shown)
db.displaySpellIDWindow=false; ns.SpellIDWindow:ApplySettings()
assert(not panel.shown and next(frames[1].events)==nil)
fire('UNIT_SPELLCAST_SUCCEEDED','target',secret,99,82)
assert(not instant.shown)
db.displaySpellIDWindow=true; ns.SpellIDWindow:ApplySettings()
controlled=true
fire('UNIT_SPELLCAST_SUCCEEDED','target',secret,99,82)
assert(not instant.shown)
controlled=false; enemy=false
fire('UNIT_SPELLCAST_START','target')
assert(not cast.shown)
-- Slot API returns a nil continuation before its slot values on the final page.
-- Exercise pagination as well as accessible tables whose contents are secret.
local slotAuras = {}
local slotCalls = 0
C_UnitAuras.GetAuraSlots=function(unit,filter,maxSlots,token)
    assert(filter==(unit=='player' and 'HARMFUL' or 'HELPFUL'))
    if unit=='player' then return nil end
    slotCalls=slotCalls+1
    if not next(slotAuras) then return nil end
    if token==nil then return 12, 7 end
    assert(token==12)
    return nil, 8
end
C_UnitAuras.GetAuraDataBySlot=function(unit,slot) return slotAuras[slot] end
local combatAura={sourceUnit='target',auraInstanceID=secret,spellId=secret,name=secret,dispelName=secret}
secretTables[combatAura]=true
slotAuras[7]=combatAura
slotAuras[8]={sourceUnit='target',auraInstanceID=88,spellId=6288,name='Another buff'}
enemy=true; targetPlayer=false
fire('PLAYER_TARGET_CHANGED')
assert(slotCalls==2 and id(buff)==6288) -- Final page was not lost after nil token.
slotAuras[8]=combatAura
fire('UNIT_AURA','target',{})
assert(buff.shown and rawequal(id(buff),secret))
advance(60)
fire('UNIT_AURA','target',{})
advance(60)
assert(not buff.shown) -- Secret identity must not reset expiry on unchanged scans.
slotAuras={}; fire('UNIT_AURA','target',{})
slotAuras[7]=combatAura; slotAuras[8]=combatAura
fire('UNIT_AURA','target',{})
assert(buff.shown and rawequal(id(buff),secret))
-- No reads from friendly/hostile players, even if PlayerControlled disagrees.
local before=slotCalls
targetPlayer=true; controlled=false
for _, hostile in ipairs({false,true}) do
    enemy=hostile
    fire('PLAYER_TARGET_CHANGED'); fire('UNIT_AURA','target',{})
    ns.SpellIDWindow:ApplySettings()
end
assert(slotCalls==before)
-- Historical NPC row remains, but player buffs cannot replace it.
assert(rawequal(id(buff),secret))
targetPlayer=false; controlled=true
fire('PLAYER_TARGET_CHANGED'); assert(slotCalls==before)
-- Friendly NPCs remain eligible; inaccessible aura tables are never indexed.
controlled=false; enemy=false
local forbidden=setmetatable({}, {__index=function() error('forbidden read') end})
forbiddenTables[forbidden]=true
slotAuras[7]=forbidden; slotAuras[8]=forbidden
fire('PLAYER_TARGET_CHANGED')
local messages={}
ns.SpellIDWindow:Report(function(message) messages[#messages+1]=message end)
assert(table.concat(messages,' '):find('aura table access denied',1,true))
slotAuras[7]={sourceUnit='target',auraInstanceID=secret,spellId=134,name='Fire Shield',dispelName='Magic'}
slotAuras[8]=slotAuras[7]
fire('UNIT_AURA','target',{})
assert(id(buff)==134 and buff.strings[3].text=='Magic')
-- Public instance replacement in an occupied slot is a new observation.
slotAuras[7]={sourceUnit='target',auraInstanceID=99,spellId=6288,name='Rushing Charge'}
slotAuras[8]=slotAuras[7]
fire('UNIT_AURA','target',{})
assert(id(buff)==6288)
advance(119)
fire('UNIT_AURA','target',{updatedAuraInstanceIDs={99}})
advance(2); assert(buff.shown)
advance(118); assert(not buff.shown)
-- A slot query that throws must try indexed access, not look like an empty scan.
local workingSlots=C_UnitAuras.GetAuraSlots
C_UnitAuras.GetAuraSlots=function() error('slot access denied') end
auras.target={{sourceUnit='target',auraInstanceID=1234,spellId=6268,name='Rushing Charge'}}
fire('PLAYER_TARGET_CHANGED')
assert(buff.shown and id(buff)==6268)
messages={}
ns.SpellIDWindow:Report(function(message) messages[#messages+1]=message end)
local report=table.concat(messages,' ')
assert(report:find('path=index fallback',1,true) and report:find('slot access denied',1,true))
advance(60)
fire('UNIT_AURA','target',{})
advance(60); assert(not buff.shown)
-- Public instances keep their identity if enumeration later switches back to slots.
C_UnitAuras.GetAuraSlots=workingSlots
slotAuras[7]=auras.target[1]; slotAuras[8]=auras.target[1]
fire('UNIT_AURA','target',{})
assert(not buff.shown)
-- Both APIs may be denied. Report both errors, preserve history and never leak secret errors.
C_UnitAuras.GetAuraSlots=function() error('slot access denied') end
local workingIndex=C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex=function() error('index access denied') end
fire('UNIT_AURA','target',{})
messages={}
ns.SpellIDWindow:Report(function(message) messages[#messages+1]=message end)
report=table.concat(messages,' ')
assert(report:find('slot access denied',1,true) and report:find('index access denied',1,true))
C_UnitAuras.GetAuraSlots=function() error(secret) end
C_UnitAuras.GetAuraDataByIndex=function() error(secret) end
fire('UNIT_AURA','target',{})
messages={}
ns.SpellIDWindow:Report(function(message) messages[#messages+1]=message end)
assert(table.concat(messages,' '):find('error text unavailable',1,true))
C_UnitAuras.GetAuraDataByIndex=workingIndex
fire('UNIT_AURA','target',{})
assert(not buff.shown) -- Failed queries did not erase deduplication state.
C_UnitAuras.GetAuraSlots=workingSlots
-- Combat ending discovers still-active buffs without a target change.
slotAuras[7]={sourceUnit='target',auraInstanceID=900,spellId=134,name='Fire Shield'}
slotAuras[8]=slotAuras[7]
fire('PLAYER_REGEN_ENABLED')
assert(buff.shown and id(buff)==134)
assert(frames[1].events.PLAYER_REGEN_ENABLED)
-- Fade depends on observation state, never secret text contents.
db.spellIDWindowAutoFade=true; db.spellIDWindowIndefinite=false
ns.SpellIDWindow:ApplySettings()
now=now+121; panel.scripts.OnUpdate(panel,0.3)
assert(panel.alpha==0 and not panel.mouseEnabled and panel.shown)
enemy=true
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,134)
assert(panel.alpha==1) -- New data restores immediately.
now=now+121; panel.scripts.OnUpdate(panel,0.3)
assert(panel.alpha==0)
db.spellIDWindowAutoFade=false; ns.SpellIDWindow:ApplySettings()
assert(panel.alpha==1)
-- Only settings, never observed IDs/names, go into the saved database.
assert(db.spellId==nil and db.observed==nil)
ns.SpellIDWindow:Initialize(db)
assert(panel.point[1]=='BOTTOM' and panel.point[4]==12 and panel.point[5]==12)
ForeverFieldbookBestiary={}
ns.SpellIDWindow:AnchorToBook(ForeverFieldbookBestiary)
assert(panel.point[1]=='BOTTOM','saved spell-window positions stay independent')
db.spellIDWindowPosition=nil
ns.SpellIDWindow:Initialize(db)
assert(panel.point[1]=='BOTTOMRIGHT' and panel.point[2]==ForeverFieldbookBestiary and panel.point[3]=='BOTTOMLEFT',
    'untouched spell window defaults beside the main book once it exists')
''')
lua.execute(r'''
local panel=ForeverFieldbookSpellIDWindow
db.spellIDWindowLocked=false; ns.SpellIDWindow:ApplySettings()
assert(panel.hint.text=='Cast: click to pin / Right-click: remove')
assert(panel.hint.color[1]==0.6)
shiftDown=false; panel.scripts.OnMouseUp(panel,'LeftButton'); assert(panel.shown)
shiftDown=true; panel.scripts.OnMouseUp(panel,'RightButton'); assert(panel.shown)
panel.scripts.OnMouseUp(panel,'LeftButton'); assert(not panel.shown)
ns.SpellIDWindow:ApplySettings(); assert(not panel.shown,'hide persists through settings refresh')
''')
print('Spell ID window lifecycle checks passed (live rendering still requires WoW).')

lua.execute(r'''
local window=ns.SpellIDWindow
local panel=ForeverFieldbookSpellIDWindow
local cast,instant,debuff,buff=frames[3],frames[4],frames[7],frames[8]
local function id(row) return row.strings[2].text end
function IsControlKeyDown() return ctrlDown==true end
function UnitName(unit)
    if unit=='target' then return casterName end
    if unit=='friend' then return 'Helpful friend' end
    if unit=='hidden' then return secret end
end
C_UnitAuras.GetAuraSlots=nil
auras={player={},target={}};casting=false;channel=false;enemy=true;controlled=false;exists=true
shiftDown=false;ctrlDown=false;casterName='Kobold Geomancer'
db={displaySpellIDWindow=true}
window:Initialize(db)
assert(panel.height==44 and not cast.shown and not instant.shown and not debuff.shown and not buff.shown)
local anchor=panel.point
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,20793,101)
assert(cast.shown and panel.height==122 and cast.strings[7].text=='Kobold Geomancer')
assert(panel.point==anchor,'height changes retain the bottom anchor')
assert(cast.point[5]==-48)
auras.player={{auraInstanceID=901,spellId=888,name='Curse',sourceUnit='target'}}
fire('UNIT_AURA','player',{})
assert(debuff.shown and panel.height==194 and debuff.point[5]==-120)
cast.scripts.OnMouseUp(cast,'RightButton')
assert(not cast.shown and debuff.shown and panel.height==122 and debuff.point[5]==-48)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,20793,101)
assert(not cast.shown,'dismissed cast token stays hidden')
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,20793,102)
assert(cast.shown,'new cast can display again')
ctrlDown=true;cast.scripts.OnMouseUp(cast,'RightButton');ctrlDown=false
assert(not cast.shown)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,20793,103);assert(cast.shown,'Ctrl-right-click only dismisses the current observation')
db.spellIDWindowBlacklist={[20793]=true}
window:Initialize(db);assert(db.spellIDWindowBlacklist==nil)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,20793,104);assert(cast.shown,'retired saved blacklist cannot filter observations')
auras.target={{auraInstanceID=902,spellId=12544,name='Frost Armor',sourceUnit='friend'}}
fire('UNIT_AURA','target',{});assert(buff.shown)
auras.target={{auraInstanceID=903,spellId=900,name='Unknown caster buff'}}
fire('UNIT_AURA','target',{})
assert(not buff.strings[6].shown and not buff.strings[7].shown and buff.height==52)
auras.target={{auraInstanceID=904,spellId=901,name='Hidden caster buff',sourceUnit='hidden'}}
fire('UNIT_AURA','target',{})
assert(buff.strings[6].shown and rawequal(buff.strings[7].text,secret) and buff.height==68)
auras.target={{auraInstanceID=905,spellId=secret,name=secret,sourceUnit='target'}}
db.highlightRestrictedData=true
fire('UNIT_AURA','target',{})
assert(buff.strings[2].color[2]==0.4 and buff.strings[4].color[3]==0.7,'restricted ID and name are pink')
assert(buff.strings[7].color[2]==0.7,'public creature name keeps its colour')
db.highlightRestrictedData=false;window:ApplySettings()
assert(buff.strings[2].color[2]==1 and buff.strings[4].color[2]==1,'disabling restores normal colours')
ctrlDown=true;buff.scripts.OnMouseUp(buff,'RightButton');ctrlDown=false
assert(not buff.shown)
assert(window.AddBlacklist==nil and window.OpenBlacklist==nil)
-- Legacy anchors migrate to a bottom point, preserving the former bottom edge.
db.spellIDWindowPosition={point='TOPLEFT',relativePoint='TOPLEFT',x=50,y=-40}
window:Initialize(db)
assert(panel.point[1]=='BOTTOMLEFT' and panel.point[5]==-326)
''')
print('PASS: collapsing rows, caster attribution, dismissal, retired blacklist and anchor migration')

# A short-lived disarm can arrive in UNIT_AURA without a cast or readable scan.
lua.execute(r'''
ns.SpellIDWindow:Initialize({})
auras.player={};C_UnitAuras.GetAuraSlots=nil
C_UnitAuras.GetAuraDataByIndex=function() error('scan unavailable') end
local debuff=frames[7]
local disarm={sourceUnit='target',auraInstanceID=67130,spellId=6713,name='Disarm',isHarmful=true}
fire('UNIT_AURA','player',{addedAuras={disarm}})
assert(debuff.shown and debuff.strings[2].text==6713)
fire('UNIT_AURA','player',{addedAuras={{spellId=123,isHelpful=true,isHarmful=false}}})
assert(debuff.strings[2].text==6713,'helpful aura must not overwrite disarm')
fire('UNIT_AURA','player',{addedAuras={{spellId=123,isHarmful=secret}}})
assert(debuff.strings[2].text==6713,'restricted polarity is not classified')
C_UnitAuras.GetAuraDataByIndex=function(unit,index) return auras[unit][index] end
auras.player={disarm}
fire('UNIT_AURA','player',{addedAuras={disarm}})
local panel=ForeverFieldbookSpellIDWindow
advance(100);fire('UNIT_AURA','player',{});advance(21)
assert(not debuff.shown,'later scan must not extend the addition lifetime')
''')

lua.execute(r'''
-- Accessible event containers may contain restricted fields. issecrettable
-- describes their contents, not whether the whole container can be read.
ns.SpellIDWindow:Initialize({})
local debuff=frames[7]
C_UnitAuras.GetAuraSlots=function() error('slot query blocked') end
C_UnitAuras.GetAuraDataByIndex=function() error('indexed query blocked') end
local aura={sourceUnit='target',auraInstanceID=secret,spellId=secret,name=secret,isHarmful=true}
local added={aura};local update={addedAuras=added}
secretTables[aura]=true;secretTables[added]=true;secretTables[update]=true
fire('UNIT_AURA','player',update)
assert(debuff.shown and rawequal(debuff.strings[2].text,secret))
-- Slot enumeration succeeds but its data fetch returns nil: still try index.
C_UnitAuras.GetAuraSlots=function() return nil,7 end
C_UnitAuras.GetAuraDataBySlot=function() return nil end
C_UnitAuras.GetAuraDataByIndex=function(unit,index)
    if unit=='player' and index==1 then
        return {sourceUnit='target',auraInstanceID=67139,spellId=6713,name='Disarm'}
    end
end
fire('UNIT_AURA','player',{})
assert(debuff.strings[2].text==6713)
local lines={};ns.SpellIDWindow:Report(function(line) lines[#lines+1]=line end)
assert(table.concat(lines,'\n'):find('path=index fallback',1,true))
-- A later empty scan does not erase evidence of the last actual aura event.
C_UnitAuras.GetAuraSlots=function() return nil end
fire('PLAYER_REGEN_ENABLED')
lines={};ns.SpellIDWindow:Report(function(line) lines[#lines+1]=line end)
assert(table.concat(lines,'\n'):find('last event: path=index fallback',1,true))
assert(not table.concat(lines,'\n'):find('blacklisted',1,true))
-- Entirely restricted updates and denied containers must fail safely.
fire('UNIT_AURA','player',secret)
forbiddenTables[update]=true
fire('UNIT_AURA','player',update)
''')

lua.execute(r'''
-- LOC has its own row, without a redundant [A]. Ordinary debuffs cannot erase it.
local settings={};ns.SpellIDWindow:Initialize(settings)
local loc=frames[9]
assert(ns.SpellIDWindow:ObserveLossOfControl(12345,'Disarming Smash','Disarm','Creature A','loc:1'))
assert(loc.shown and loc.strings[2].text==12345 and loc.strings[3].text=='Disarm')
assert(loc.strings[4].text=='Disarming Smash' and loc.strings[5].text=='Loss of Control on you')
assert(loc.strings[7].text=='Creature A')
fire('UNIT_AURA','player',{addedAuras={{sourceUnit='target',auraInstanceID=22,spellId=999,name='Other debuff',isHarmful=true}}})
assert(loc.shown and loc.strings[2].text==12345)
loc.scripts.OnMouseUp(loc,'RightButton');assert(not loc.shown)
assert(ns.SpellIDWindow:ObserveLossOfControl(12345,'Disarming Smash','Disarm',nil,'loc:1'))
assert(not loc.shown,'same application remains dismissed')
assert(ns.SpellIDWindow:ObserveLossOfControl(12345,nil,'DISARM',nil,'loc:2'))
assert(loc.shown and loc.strings[4].text=='Name unavailable' and not loc.strings[7].shown)
advance(121);assert(not loc.shown)
assert(ns.SpellIDWindow:ObserveLossOfControl(12345,nil,'Disarm',nil,'loc:3') and loc.shown)
settings.displaySpellIDWindow=false;ns.SpellIDWindow:ApplySettings()
assert(not ns.SpellIDWindow:ObserveLossOfControl(54321,nil,'SCHOOL_INTERRUPT',nil,'loc:4'))
assert(not ns.SpellIDWindow:ObserveLossOfControl(secret,nil,nil,nil,'loc:5'))
''')

lua.execute(r'''
-- The portrait is a frozen rendering of the captured target, with a deliberate
-- assignment callback. It remains usable when dragging the window is locked.
local settings={spellIDWindowLocked=true};ns.SpellIDWindow:Initialize(settings)
local loc,portrait=frames[9],frames[16]
targetGUID='Creature-0-1-2-3-43-target'
function UnitGUID() return targetGUID end
local renders,assignments=0,0
function SetPortraitTexture(texture,unit)
    assert(unit=='target');renders=renders+1;texture.image=targetGUID
end
GameTooltip={lines={},SetOwner=function(self,owner) self.owner=owner end,
    SetText=function(self,value) self.lines={value} end,
    AddLine=function(self,value) self.lines[#self.lines+1]=value end,
    Show=function(self) self.shown=true end,Hide=function(self) self.shown=false end}
local candidate={id=43,guid=targetGUID,name='Creature B',level=14,assign=function()
    assignments=assignments+1;return true
end}
assert(ns.SpellIDWindow:ObserveLossOfControl(6713,'Disarm','DISARM',nil,'portrait:1',candidate))
assert(portrait.shown and renders==1 and loc.strings[6].text=='Target:' and loc.strings[7].text=='Creature B')
assert(loc.strings[4].width==260 and loc.strings[3].width==106)
local frozen=portrait.texture.image
targetGUID='Creature-0-1-2-3-42-other';fire('PLAYER_TARGET_CHANGED')
assert(portrait.texture.image==frozen and renders==1)
portrait.scripts.OnEnter(portrait)
assert(GameTooltip.lines[1]=='Creature B' and GameTooltip.lines[2]:find('unverified',1,true))
portrait.scripts.OnClick(portrait,'LeftButton')
assert(assignments==1 and loc.strings[6].text=='Saved:' and GameTooltip.lines[2]:find('Assigned',1,true))
portrait.scripts.OnClick(portrait,'LeftButton');assert(assignments==1)
local opened
ns.SpellIDWindow:SetCreatureOpener(function(candidate) opened=candidate.id end)
ctrlDown=true;portrait.scripts.OnClick(portrait,'LeftButton');ctrlDown=false
assert(opened==43 and assignments==1,'Ctrl+Click also opens saved LOC rows')
-- An authoritative source later removes the target action and restores width.
ns.SpellIDWindow:ObserveLossOfControl(6713,'Disarm','DISARM','Creature A','portrait:1')
assert(not portrait.shown and loc.strings[6].text=='Cast by:' and loc.strings[4].width==310)
portrait.scripts.OnClick(portrait,'LeftButton');assert(assignments==1)
-- A stale token cannot render the newly selected creature as the old target.
ns.SpellIDWindow:ObserveLossOfControl(6713,'Disarm','DISARM',nil,'portrait:2',candidate)
assert(portrait.shown and portrait.texture.image==nil and renders==1)
assert(portrait.strings[1].shown,'unavailable portraits use the question-mark fallback')
portrait.scripts.OnEnter(portrait);assert(GameTooltip.lines[1]=='Creature B')
ns.InitializationBlocked=true
portrait.scripts.OnClick(portrait,'LeftButton');assert(assignments==1)
ns.InitializationBlocked=nil
portrait.scripts.OnClick(portrait,'RightButton')
assert(not portrait.shown and not loc.shown and not GameTooltip.shown)
portrait.scripts.OnClick(portrait,'LeftButton');assert(assignments==1)
ns.SpellIDWindow:ObserveLossOfControl(6713,'Disarm','DISARM',nil,'portrait:3',candidate)
advance(121);assert(not portrait.shown and not loc.shown)
ns.SpellIDWindow:ObserveLossOfControl(6713,'Disarm','DISARM',nil,'portrait:4',candidate)
portrait.scripts.OnClick(portrait,'RightButton');assert(not portrait.shown)
-- Rejected assignments stay available for retry after unlocking the entry.
candidate.assign=function() return false end
ns.SpellIDWindow:ObserveLossOfControl(6713,'Disarm','DISARM',nil,'portrait:5',candidate)
portrait.scripts.OnClick(portrait,'LeftButton');assert(loc.strings[6].text=='Target:')
candidate.assign=function() assignments=assignments+1;return true end
portrait.scripts.OnClick(portrait,'LeftButton');assert(assignments==2 and loc.strings[6].text=='Saved:')
-- Automatically recorded LOC keeps its verified source portrait and opens the
-- source's Bestiary page instead of assigning an already recorded spell again.
local savedCandidate={id=43,guid=targetGUID,unit='target',name='Mosshide Trapper',level=23,
    label='Cast by:',suppressionVerified=true,recorded=true,
    assign=function() error('recorded LOC must navigate, never reassign') end}
local sourceLocked=false
ns.SpellIDWindow:SetCreatureLockedCheck(function(value) return sourceLocked and value.id==43 end)
ns.SpellIDWindow:SetRecordedAbilityCheck(function() return true end)
ns.SpellIDWindow:ObserveLossOfControl(6533,'Net','Rooted','Mosshide Trapper','portrait:saved',savedCandidate)
assert(loc.shown and portrait.shown and loc.strings[6].text=='Cast by:')
assert(loc.strings[7].text=='Mosshide Trapper')
local sourcePortrait=portrait.texture.image
targetGUID='Creature-0-1-2-3-99-other';fire('PLAYER_TARGET_CHANGED');advance(1)
assert(loc.shown and portrait.shown and portrait.texture.image==sourcePortrait,'recorded row survives polling and retargeting')
opened=nil;portrait.scripts.OnClick(portrait,'LeftButton');assert(opened==43)
opened=nil;loc.scripts.OnMouseUp(loc,'LeftButton');assert(opened==43)
sourceLocked=true;advance(1);assert(not loc.shown and not portrait.shown,'creature lock still suppresses LOC')
sourceLocked=false
ns.SpellIDWindow:ObserveLossOfControl(6533,'Net','Rooted','Mosshide Trapper','portrait:new',savedCandidate)
assert(portrait.shown)
portrait.scripts.OnClick(portrait,'RightButton');assert(not loc.shown and not portrait.shown)
ns.SpellIDWindow:SetCreatureLockedCheck(nil);ns.SpellIDWindow:SetRecordedAbilityCheck(nil)
''')
print('PASS: frozen target portraits, explicit assignment, lifecycle and layout')

lua.execute(r'''
-- Every observation route uses its own captured creature, including a buff
-- recipient that differs from its caster and a debuff source off target.
local settings={spellIDWindowIndefinite=true};ns.SpellIDWindow:Initialize(settings)
casting,channel=false,false;auras={player={},target={}}
C_UnitAuras={GetAuraDataByIndex=function(unit,index) return auras[unit][index] end}
local targets={target={id=43,name='Creature B',guid='Creature-0-1-2-3-43-B'},
    nameplate1={id=42,name='Creature A',guid='Creature-0-1-2-3-42-A'}}
function UnitGUID(unit) return targets[unit] and targets[unit].guid end
function UnitName(unit) return targets[unit] and targets[unit].name end
function SetPortraitTexture(texture,unit) texture.image=UnitGUID(unit) end
local assignments={}
local opened={}
ns.SpellIDWindow:SetCreatureOpener(function(candidate) opened[#opened+1]=candidate.id end)
ns.SpellIDWindow:SetAssignmentCapture(function(unit,spellID,kind)
    local target=targets[unit];if not target then return end
    local capturedID=target.id
    return {id=target.id,name=target.name,guid=target.guid,unit=unit,level=14,assign=function()
        if issecretvalue(spellID) then return false end
        assignments[#assignments+1]={id=capturedID,spellID=spellID,kind=kind};return true
    end}
end)
local cast,instant,debuff,buff=frames[3],frames[4],frames[7],frames[8]
local castPortrait,instantPortrait,debuffPortrait,buffPortrait=frames[10],frames[11],frames[14],frames[15]
casting,castID=true,456
fire('UNIT_SPELLCAST_START','target')
assert(castPortrait.shown and cast.strings[6].text=='Cast by:' and cast.strings[7].text=='Creature B')
casting=false
auras.target={{auraInstanceID=71,spellId=12544,name='Frost Armor',sourceUnit='nameplate1'}}
fire('UNIT_AURA','target',{})
assert(buffPortrait.shown and buff.strings[6].text=='Target:' and buff.strings[7].text=='Creature B')
buffPortrait.scripts.OnEnter(buffPortrait)
assert(GameTooltip.lines[1]=='Creature B' and GameTooltip.lines[2]:find('Another unit',1,true))
assert(GameTooltip.lines[3]=='Cast by: Creature A')
auras.player={{auraInstanceID=72,spellId=6713,name='Disarm',sourceUnit='nameplate1'}}
fire('UNIT_AURA','player',{})
assert(debuffPortrait.shown and debuff.strings[7].text=='Creature A')
assert(debuffPortrait.texture.image==targets.nameplate1.guid)
targets.target=targets.nameplate1;auras.target={};fire('PLAYER_TARGET_CHANGED')
assert(castPortrait.texture.image:find('43-B',1,true) and buffPortrait.texture.image:find('43-B',1,true))
ctrlDown=true
for _,portrait in ipairs({castPortrait,buffPortrait,debuffPortrait}) do portrait.scripts.OnClick(portrait,'LeftButton') end
ctrlDown=false
assert(opened[1]==43 and opened[2]==43 and opened[3]==42 and #assignments==0)
castPortrait.scripts.OnClick(castPortrait,'LeftButton')
buffPortrait.scripts.OnClick(buffPortrait,'LeftButton')
debuffPortrait.scripts.OnClick(debuffPortrait,'LeftButton')
assert(assignments[1].id==43 and assignments[1].spellID==12544 and assignments[1].kind=='buff')
assert(assignments[2].id==42 and assignments[2].spellID==6713 and assignments[2].kind=='debuff')
assert(cast.strings[5].text:find('[Pinned]',1,true) and #assignments==2)
castPortrait.scripts.OnClick(castPortrait,'LeftButton');assert(#assignments==2)
fire('UNIT_SPELLCAST_SUCCEEDED','target',secret,99,81)
assert(instantPortrait.shown and instant.strings[7].text=='Creature A')
instantPortrait.scripts.OnClick(instantPortrait,'LeftButton')
assert(#assignments==2 and instant.strings[5].text:find('[Pinned]',1,true))
ctrlDown=true;instantPortrait.scripts.OnClick(instantPortrait,'LeftButton');ctrlDown=false
assert(opened[#opened]==42 and #assignments==2)
channel,castID=true,567;fire('UNIT_SPELLCAST_CHANNEL_START','target');channel=false
cast,castPortrait=frames[5],frames[12]
castPortrait.scripts.OnEnter(castPortrait);assert(GameTooltip.lines[2]:find('channeling',1,true))
castPortrait.scripts.OnClick(castPortrait,'LeftButton');assert(#assignments==2 and cast.strings[5].text:find('[Pinned]',1,true))
auras.player={{auraInstanceID=73,spellId=777,name='Unattributed'}}
fire('UNIT_AURA','player',{})
debuffPortrait.scripts.OnEnter(debuffPortrait)
assert(debuff.strings[2].text~=777,'unattributed player effects are ignored')
-- Secret IDs render but never enter a tooltip concatenation or assignment.
casting,castID=true,secret;fire('UNIT_SPELLCAST_START','target');casting=false
cast,castPortrait=frames[6],frames[13]
assert(castPortrait.shown and rawequal(cast.strings[2].text,secret))
castPortrait.scripts.OnEnter(castPortrait)
assert(table.concat(GameTooltip.lines,' '):find('restricted',1,true))
assert(table.concat(GameTooltip.lines,' '):find('Ctrl+Click',1,true))
ctrlDown=true;castPortrait.scripts.OnClick(castPortrait,'LeftButton');ctrlDown=false
assert(opened[#opened]==42 and #assignments==2,'restricted IDs still allow navigation')
ctrlDown=true;cast.scripts.OnMouseUp(cast,'LeftButton');ctrlDown=false
assert(opened[#opened]==42 and not cast.strings[5].text:find('[Pinned]',1,true), 'Ctrl+Click on the row also opens its captured creature')
castPortrait.scripts.OnClick(castPortrait,'LeftButton');assert(#assignments==2 and cast.strings[6].text=='Cast by:')
local beforeOpen=#opened
targets.target={id=44,name='Different target',guid='Creature-0-1-2-3-44-C'}
cast.scripts.OnMouseUp(cast,'LeftButton')
assert(opened[beforeOpen+1]==42 and cast.strings[5].text:find('[Pinned]',1,true),'pinned click opens captured creature after retargeting')
castPortrait.scripts.OnClick(castPortrait,'LeftButton')
assert(opened[beforeOpen+2]==42,'pinned portrait uses the same navigation')
targets.target=targets.nameplate1
-- Retargeting during aura/cast reads cannot associate the old spell with a new NPC.
local normalCast=UnitCastingInfo
frames[3].scripts.OnMouseUp(frames[3],'RightButton')
UnitCastingInfo=function() targets.target={id=44,name='Creature C',guid='Creature-0-1-2-3-44-C'};return 'Cast',nil,nil,nil,nil,nil,nil,nil,456,82 end
fire('UNIT_SPELLCAST_START','target');assert(not frames[10].shown)
UnitCastingInfo=normalCast
local normalAura=C_UnitAuras.GetAuraDataByIndex
C_UnitAuras.GetAuraDataByIndex=function(unit,index)
    if unit=='target' and index==1 then targets.target=targets.nameplate1;return {spellId=888,auraInstanceID=74,name='Buff'} end
end
fire('UNIT_AURA','target',{});assert(not buffPortrait.shown)
C_UnitAuras.GetAuraDataByIndex=normalAura
-- All row portraits follow expiry, dismissal, hiding settings.
instantPortrait.scripts.OnClick(instantPortrait,'RightButton');assert(instantPortrait.shown)
instantPortrait.scripts.OnClick(instantPortrait,'RightButton');assert(not instantPortrait.shown)
debuffPortrait.scripts.OnClick(debuffPortrait,'RightButton');assert(not debuffPortrait.shown)
settings.displaySpellIDWindow=false;ns.SpellIDWindow:ApplySettings()
for i=10,16 do assert(not frames[i].shown) end
''')
print('PASS: cast/channel/instant/buff/debuff portraits, secret IDs and capture races')

lua.execute(r'''
local window=ns.SpellIDWindow
local normalGUID=UnitGUID
for _,guid in ipairs({'Player-1-2','Pet-0-1-2-3-42-1','Vehicle-0-1-2-3-42-1',secret}) do
    window:Initialize({displaySpellIDWindow=true})
    controlled=false;exists=true;enemy=true
    UnitGUID=function() return guid end
    auras.player={{auraInstanceID=991,spellId=991,name='Excluded',sourceUnit='target'}}
    fire('UNIT_AURA','player',{})
    fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,991,991)
    assert(not frames[3].shown and not frames[7].shown,'non-creature sources excluded')
end
UnitGUID=normalGUID
controlled=secret
UnitPlayerControlled=function() return secret end
window:Initialize({displaySpellIDWindow=true})
fire('UNIT_AURA','player',{})
assert(not frames[7].shown,'unknown ownership excluded')
''')
print('PASS: player, pet, vehicle, secret identity and unknown ownership exclusions')

lua.execute(r'''
-- Only pinning advances capture; repeated secret spells stay in one live row.
local window=ns.SpellIDWindow
casting,channel=false,false;auras={player={},target={}}
exists,enemy,controlled,targetPlayer=true,true,false,false
function UnitPlayerControlled() return false end
function UnitGUID() return 'Creature-0-1-2-3-42-history' end
function UnitName() return 'History caster' end
C_UnitAuras={GetAuraDataByIndex=function() end}
window:SetAssignmentCapture(nil)
local function id(row) return row.strings[2].text end
local function count()
    local n=0;for i=3,6 do if frames[i].shown then n=n+1 end end;return n
end
now=0
local settings={spellIDWindowLocked=true}
window:Initialize(settings)
assert(not ForeverFieldbookPinLatestCast() and not ForeverFieldbookUnpinLastCast())
assert(BINDING_NAME_AZEROTHFIELDBOOK_PIN_CAST=='Pin latest enemy cast')
assert(BINDING_NAME_AZEROTHFIELDBOOK_UNPIN_CAST=='Unpin last pinned enemy cast')
local bar=100
function UnitCastingInfo()
    if casting then return secret,nil,nil,nil,nil,nil,nil,nil,castID,bar end
end
casting,castID=true,secret
fire('UNIT_SPELLCAST_START','target')
advance(20);fire('PLAYER_TARGET_CHANGED');fire('UNIT_SPELLCAST_START','target')
casting=false;fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,100)
assert(count()==1 and rawequal(id(frames[3]),secret), 'same cast consumes only one slot')
for token=101,110 do fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,token) end
assert(count()==1 and rawequal(id(frames[3]),secret))
frames[3].scripts.OnEnter()
assert(not table.concat(GameTooltip.lines,' '):find('Live slot',1,true))
assert(not table.concat(GameTooltip.lines,' '):find('Pin/unpin keybinds',1,true))
assert(table.concat(GameTooltip.lines,' '):find('Left-click: pin',1,true))
ns.InitializationBlocked=true
frames[3].scripts.OnMouseUp(frames[3],'LeftButton');pinBinding()
assert(not frames[3].strings[5].text:find('[Pinned]',1,true))
ns.InitializationBlocked=nil
frames[3].scripts.OnMouseUp(frames[3],'LeftButton')
assert(count()==1 and not frames[4].shown and frames[3].strings[5].text:find('[Pinned]',1,true))
assert(table.concat(GameTooltip.lines,' '):find('Right-click: unpin and restart',1,true))
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,110)
assert(count()==1, 'pinning cannot capture the same cast twice')
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,99,111)
assert(count()==2 and id(frames[4])==99)
frames[11].scripts.OnClick(frames[11],'LeftButton') -- Portrait uses the same pin action.
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,112)
assert(count()==3 and rawequal(id(frames[5]),secret))
ctrlDown=true;frames[5].scripts.OnMouseUp(frames[5],'LeftButton');ctrlDown=false
assert(not frames[5].strings[5].text:find('[Pinned]',1,true), 'Ctrl+Click never pins, even without a creature')
pinBinding()
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,123,113)
pinBinding();assert(count()==4 and not ForeverFieldbookPinLatestCast())
frames[6].scripts.OnEnter()
assert(table.concat(GameTooltip.lines,' '):find('All four slots are pinned',1,true))
assert(not table.concat(GameTooltip.lines,' '):find('Key Bindings > Forever Fieldbook',1,true))
for token=114,160 do fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,456,token) end
assert(count()==4 and id(frames[4])==99 and id(frames[6])==123, 'full pinned history cannot be replaced')
advance(500);assert(count()==4, 'pins survive the normal timeout')
ns.InitializationBlocked=true;unpinBinding();assert(count()==4);ns.InitializationBlocked=nil
unpinBinding();assert(count()==3 and not frames[6].shown)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,123,113)
assert(count()==3, 'keybind removal keeps the same cast dismissed')
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,456,161)
unpinBinding()
assert(count()==3 and not frames[5].shown and id(frames[6])==456, 'unpin removes last pinned, not the live row')
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,789,162)
assert(count()==3 and not frames[5].shown and id(frames[6])==789, 'cleared holes do not create another live slot')
pinBinding();fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,900,163)
assert(count()==4 and id(frames[5])==900 and frames[5].strings[5].text=='4. Enemy cast')
pinBinding();unpinBinding();assert(not frames[5].shown, 'last pinned follows capture order after slot reuse')
frames[4].scripts.OnMouseUp(frames[4],'RightButton')
assert(count()==3 and frames[4].shown and not frames[4].strings[5].text:find('[Pinned]',1,true),'first click unpins')
advance(119);assert(frames[4].shown,'unpin restarts the timer')
frames[4].scripts.OnMouseUp(frames[4],'RightButton')
assert(count()==2 and not frames[4].shown, 'dismissal can clear a pin')
settings.displaySpellIDWindow=false;window:ApplySettings()
pinBinding();unpinBinding();assert(count()==0)

-- The live slot still expires from detection, including after public upgrades.
now=0;settings={};window:Initialize(settings)
casting,castID,bar=true,secret,200
fire('UNIT_SPELLCAST_START','target')
advance(60);castID=123
fire('UNIT_SPELLCAST_START','target')
assert(count()==1 and id(frames[3])==123)
casting=false;advance(60);assert(count()==0)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,201)
settings.spellIDWindowIndefinite=true;window:ApplySettings();advance(500)
assert(count()==1)
settings.spellIDWindowIndefinite=false;window:ApplySettings();advance(1)
assert(count()==0)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,456,202)
frames[3].scripts.OnMouseDown();frames[3].scripts.OnDragStart();frames[3].scripts.OnDragStop()
frames[3].scripts.OnMouseUp(frames[3],'LeftButton')
assert(not frames[3].strings[5].text:find('[Pinned]',1,true), 'dragging does not pin')
frames[3].scripts.OnMouseDown();frames[3].scripts.OnMouseUp(frames[3],'LeftButton')
assert(frames[3].strings[5].text:find('[Pinned]',1,true))
frames[3].scripts.OnMouseUp(frames[3],'RightButton');assert(count()==1)
frames[3].scripts.OnMouseUp(frames[3],'RightButton');assert(count()==0)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,456,202);assert(count()==0)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,456,203);assert(count()==1)
window:SetAssignmentCapture(function()
    return {id=42,guid=UnitGUID('target'),name='History caster',assign=function() error('pinning cannot assign spells') end}
end)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,999,204)
pinBinding()
window:SetRecordedAbilityCheck(function() return true end)
advance(121);assert(count()==1, 'recording an ability cannot silently remove a pinned cast')
window:SetRecordedAbilityCheck(nil);window:SetAssignmentCapture(nil)
window:Initialize(settings);assert(count()==0, 'initialization clears session-only pins')
for key in pairs(settings) do
    assert(not key:find('cast',1,true) and not key:find('observed',1,true), 'observations remain session-only')
end
''')
print('PASS: one live cast, four pins, mouse/keybind controls, capacity, dismissal, timeout and reset')

lua.execute(r'''
local window=ns.SpellIDWindow
casting,channel=false,false;auras={player={},target={}}
window:Initialize({spellIDWindowIndefinite=true})
local creatureID=42
local locked={}
function UnitGUID() return 'Creature-0-1-2-3-'..creatureID..'-locks' end
window:SetAssignmentCapture(function()
    return {id=creatureID,guid=UnitGUID('target'),name='Lock test'}
end)
window:SetCreatureLockedCheck(function(candidate) return locked[candidate.id]==true end)
local function count()
    local n=0;for i=3,6 do if frames[i].shown then n=n+1 end end;return n
end
locked[42]=true
casting,castID=true,secret
fire('UNIT_SPELLCAST_START','target');assert(count()==0)
casting=false;channel=true
fire('UNIT_SPELLCAST_CHANNEL_START','target');assert(count()==0)
channel=false
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,301);assert(count()==0)
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,456,302);assert(count()==0)
locked[42]=nil
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,303);assert(count()==1)
locked[42]=true;advance(1);assert(count()==0,'locking clears an existing secret live cast')
locked[42]=nil
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,304);pinBinding()
locked[42]=true;advance(1);assert(count()==1,'explicit pins survive locking')
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,305);assert(count()==1)
creatureID=43
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,secret,306);assert(count()==2,'another creature remains visible')
locked[42]=nil;advance(1);assert(count()==2)
locked[43]=true;advance(1);assert(count()==1,'cleanup uses captured identity')
assert(window:ObserveLossOfControl(6713,'Disarm','DISARM',nil,'lock-effect',{id=43}), 'effects are not gated by a cast lock')
assert(frames[9].shown)
window:SetCreatureLockedCheck(nil);window:SetAssignmentCapture(nil)
window:Initialize({})
''')
print('PASS: locked creatures suppress public/secret casts and channels, unlock resumes, pins and effects survive')

lua.execute(r'''
local window=ns.SpellIDWindow
casting,channel=false,false;auras={player={},target={}}
local identities={target=42,nameplate1=43}
local locks={[42]=true}
local unavailable={}
function UnitGUID(unit)
    local id=identities[unit]
    if id==secret then return secret end
    return id and 'Creature-0-1-2-3-'..id..'-effects'
end
window:SetAssignmentCapture(function(unit)
    if unavailable[unit] then return end
    return {id=identities[unit],guid=UnitGUID(unit),name='Effect creature',unit=unit}
end)
window:SetCreatureLockedCheck(function(candidate) return locks[candidate.id]==true end)
C_UnitAuras={GetAuraDataByIndex=function(unit,index) return auras[unit][index] end}
window:Initialize({spellIDWindowAutoFade=true})
local panel=ForeverFieldbookSpellIDWindow
assert(panel.hint.text=='Suppressed target' and panel.hint.color[1]==1 and panel.hint.color[2]==0.15)
advance(1);assert(panel.alpha==0,'suppression status cannot reveal an empty auto-faded window')
auras.target={{auraInstanceID=801,spellId=secret,name=secret,sourceUnit='nameplate1'}}
fire('UNIT_AURA','target',{})
assert(not frames[8].shown,'locked buff recipient suppresses a buff from an unlocked caster')
auras.player={{auraInstanceID=802,spellId=secret,name=secret,sourceUnit='nameplate1'}}
fire('UNIT_AURA','player',{})
assert(frames[7].shown,'unlocked debuff source is not suppressed by a locked target')
locks[43]=true;advance(1)
assert(not frames[7].shown,'locking verified source clears its existing debuff row')
fire('UNIT_AURA','player',{});assert(not frames[7].shown)
locks[42]=nil;fire('UNIT_AURA','target',{})
assert(frames[8].shown,'unchanged buff can appear after recipient unlocks')
advance(1);assert(panel.hint.text~='Suppressed target' and panel.hint.color[1]==0.6)
fire('UNIT_AURA','player',{});assert(not frames[7].shown,'off-target locked caster stays suppressed')
locks[43]=nil;fire('UNIT_AURA','player',{})
assert(frames[7].shown,'unchanged debuff can appear after source unlocks')
-- A readable source token alone is insufficient if creature capture fails.
locks[42]=true;unavailable.nameplate1=true
auras.player={{auraInstanceID=803,spellId=secret,name=secret,sourceUnit='nameplate1'}}
fire('UNIT_AURA','player',{});advance(1)
assert(frames[7].shown,'fallback target cannot suppress an unverified debuff')
assert(panel.hint.text=='Suppressed target')
identities.target=44;fire('PLAYER_TARGET_CHANGED')
assert(panel.hint.text~='Suppressed target','target change clears status immediately')
identities.target=42;fire('PLAYER_TARGET_CHANGED')
assert(panel.hint.text=='Suppressed target')
identities.target=secret;fire('PLAYER_TARGET_CHANGED')
assert(panel.hint.text~='Suppressed target','secret identity cannot show suppression status')
identities.target=nil;fire('PLAYER_TARGET_CHANGED')
assert(panel.hint.text~='Suppressed target','clearing target clears status')
window:SetAssignmentCapture(nil);window:SetCreatureLockedCheck(nil)
auras={player={},target={}};window:Initialize({})
''')
print('PASS: verified buff/debuff lock suppression, fallback isolation, aura retries and temporary target status')

lua.execute(r'''
-- Native setters can succeed before supplying any portrait texture. Loading
-- must retain the fallback and retry without borrowing a different creature.
ns.SpellIDWindow:SetAssignmentCapture(nil)
ns.SpellIDWindow:SetCreatureLockedCheck(nil)
ns.SpellIDWindow:SetRecordedAbilityCheck(nil)
auras={player={},target={}};casting,channel=false,false
controlled,enemy,exists,targetPlayer=false,true,true,false
local settings={spellIDWindowIndefinite=true}
ns.SpellIDWindow:Initialize(settings)
local guid='Creature-0-1-2-3-26-spirit'
local current=guid
function UnitGUID() return current end
local loc,portrait=frames[9],frames[16]
local candidate={id=26,guid=guid,unit='target',name='Forlorn Spirit',level=26}
local calls,mode=0,'empty'
function SetPortraitTexture(texture)
    calls=calls+1
    if mode=='error' then error('not loaded') end
    if mode=='secret' then texture.image=secret
    elseif mode=='loaded' then texture.image=guid
    elseif mode=='race' then texture.image='wrong creature';current='Creature-0-1-2-3-99-other' end
end
local function observe(token)
    assert(ns.SpellIDWindow:ObserveLossOfControl(3105,'Curse of Stalvan',nil,nil,token,candidate))
end
observe('load:empty')
assert(calls==1 and portrait.strings[1].shown and not portrait.texture.shown,
    'successful empty setter must leave a visible question mark')
mode='loaded';advance(0.25)
assert(calls==2 and portrait.texture.image==guid and portrait.texture.shown and not portrait.strings[1].shown)
current='Creature-0-1-2-3-99-other';advance(1);fire('UNIT_PORTRAIT_UPDATE','target')
assert(calls==2 and portrait.texture.image==guid,'completed portraits stay frozen')

current=guid;mode='empty';observe('load:late')
advance(6);local exhausted=calls;advance(1)
assert(calls==exhausted,'loading polls stop after a bounded interval')
assert(portrait.strings[1].shown)
mode='loaded';fire('UNIT_PORTRAIT_UPDATE',secret)
assert(calls==exhausted,'restricted event units are ignored')
fire('UNIT_PORTRAIT_UPDATE','target')
assert(calls==exhausted+1 and portrait.texture.image==guid and not portrait.strings[1].shown,
    'portrait-ready event recovers loads after polling has stopped')

for _,failure in ipairs({'empty','error','secret'}) do
    mode=failure;observe('load:'..failure..':retry')
    assert(portrait.strings[1].shown and not portrait.texture.shown and portrait.texture.image==nil)
    local before=calls;current='Creature-0-1-2-3-99-other';mode='loaded'
    advance(0.25);fire('UNIT_PORTRAIT_UPDATE','target')
    assert(calls==before and portrait.strings[1].shown,'retargeting cannot supply another portrait')
    current=guid;advance(0.25)
    assert(calls==before+1 and not portrait.strings[1].shown)
end

local ready=false
function IsUnitModelReadyForUI() return ready end
observe('load:readiness');local before=calls
assert(portrait.strings[1].shown and not portrait.texture.shown)
advance(0.25);ready=secret;advance(0.25)
assert(calls==before,'false and restricted model readiness never reveal a blank render')
ready=true;advance(0.25)
assert(calls==before+1 and not portrait.strings[1].shown)
IsUnitModelReadyForUI=nil
mode='race';observe('load:race')
assert(portrait.strings[1].shown and portrait.texture.image==nil and not portrait.texture.shown)

-- Pending retries belong to a row's current observation and include pins.
current=guid;mode='empty'
ns.SpellIDWindow:SetAssignmentCapture(function() return candidate end)
casting,castID=true,3105;fire('UNIT_SPELLCAST_START','target');casting=false
local cast,castPortrait=frames[3],frames[10]
cast.scripts.OnMouseUp(cast,'LeftButton');mode='loaded';advance(0.25)
assert(cast.strings[5].text:find('[Pinned]',1,true) and not castPortrait.strings[1].shown)
mode='empty';observe('load:dismiss');portrait.scripts.OnClick(portrait,'RightButton')
local before=calls;mode='loaded';advance(1);fire('UNIT_PORTRAIT_UPDATE','target')
assert(calls==before and not portrait.shown,'dismissed rows cannot retry')
mode='empty';observe('load:hide');settings.displaySpellIDWindow=false;ns.SpellIDWindow:ApplySettings()
local before=calls;mode='loaded';advance(1);fire('UNIT_PORTRAIT_UPDATE','target')
assert(calls==before and not portrait.shown and not castPortrait.shown)
''')
print('PASS: empty/failed/restricted portraits, delayed loading, frozen pins, identity races and retry cleanup')

lua.execute(lua_path('BestiaryCombatLog.lua').read_text(encoding='utf-8'),
            'ForeverFieldbook', lua.globals().ns)
lua.execute(r'''
function date() return '12:34:56' end
local log, window = ns.BestiaryCombatLog, ns.SpellIDWindow
window:SetAssignmentCapture(nil);window:SetCreatureLockedCheck(nil);window:SetRecordedAbilityCheck(nil)
function UnitGUID(unit) return 'Creature-0-1-2-3-' .. (unit=='target' and 42 or 43) .. '-' .. unit end
function UnitName(unit) return unit=='target' and 'Buff recipient' or 'Debuff source' end
casting,channel=false,false
auras={player={},target={}}
C_UnitAuras={GetAuraDataByIndex=function(unit,i) return auras[unit][i] end}
local settings={displaySpellIDWindow=false}
log:Initialize(settings)
local entries=settings.combatLog
window:Initialize(settings)
auras.player[1]={sourceUnit='nameplate1',auraInstanceID=10,spellId=101,name='Net',isHarmful=true}
auras.target[1]={sourceUnit='nameplate1',auraInstanceID=11,spellId=secret,name=secret}
fire('UNIT_AURA','player',{addedAuras=auras.player})
fire('UNIT_AURA','target',{})
assert(#entries==2 and entries[1].creature=='Debuff source' and entries[2].creature=='Buff recipient')
assert(entries[1].creatureID==43 and entries[2].creatureID==42)
assert(entries[2].spellIDRestricted and entries[2].spellNameRestricted and not entries[2].spellID and not entries[2].spellName)
fire('UNIT_AURA','player',{updatedAuraInstanceIDs={10}})
assert(#entries==2 and not ForeverFieldbookSpellIDWindow.shown)
settings.displaySpellIDWindow=true;window:ApplySettings()
assert(frames[7].shown and frames[8].shown and #entries==2)
for bar=101,105 do
    fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,99,bar)
    if bar<105 then assert(window:PinLatestCast()) end
end
assert(#entries==7 and entries[7].spellID==99 and not window:PinLatestCast())
fire('UNIT_SPELLCAST_SUCCEEDED','target',nil,99,105);assert(#entries==7)
''')
print('PASS: session log retains hidden effects and casts beyond the four pinned slots')

lua.execute(r'''
-- A short-lived buff can be exposed only in the event, with its caster hidden.
C_UnitAuras.GetAuraDataByIndex = function() error('restricted aura scan') end
local settings = {}
ns.BestiaryCombatLog:Initialize(settings)
ns.SpellIDWindow:Initialize(settings)
local entries = settings.combatLog
local added = {sourceUnit=secret, auraInstanceID=12, spellId=6742, name='Bloodlust', isHelpful=true}
fire('UNIT_AURA','target',{addedAuras={added}})
fire('UNIT_AURA','target',{addedAuras={added}})
assert(#entries==1 and entries[1].kind=='buff' and entries[1].creature==UnitName('target') and entries[1].spellID==6742)
assert(not frames[8].strings[6].shown, 'an unknown caster has no Cast by line')
added.auraInstanceID, added.isHelpful, added.isHarmful = 13, false, true
fire('UNIT_AURA','target',{addedAuras={added}})
fire('UNIT_AURA','player',{addedAuras={added}})
assert(#entries==2 and entries[2].kind=='debuff' and entries[2].spellID==6742
    and not entries[2].creatureID and not entries[2].creature and entries[2].targetID==42,
    'the player debuff retains its ID and selected target even with a hidden caster')
added.isHelpful, added.isHarmful, added.spellId = true, false, secret
fire('UNIT_AURA','target',{addedAuras={added}})
assert(#entries==3 and entries[3].kind=='buff' and entries[3].spellIDRestricted and not entries[3].spellID
    and entries[3].spellName=='Bloodlust', 'a known recipient keeps the restricted observation without guessing an ID')
-- The same active buff can reveal its ID after the log saved a restricted observation.
C_UnitAuras.GetAuraDataByIndex = function(unit, index)
    if unit=='target' and index==1 then return added end
end
added.sourceUnit = 'target'
fire('UNIT_AURA','target',{})
assert(#entries==3 and entries[3].spellIDRestricted)
added.sourceUnit, added.spellId = secret, 6742
fire('UNIT_AURA','target',{updatedAuraInstanceIDs={13}})
assert(#entries==3 and entries[3].spellID==6742 and not entries[3].spellIDRestricted)
''')
print('PASS: hidden-caster buff events, recipient evidence and later readable IDs')

lua.execute(r'''
local log, window = ns.BestiaryCombatLog, ns.SpellIDWindow
local settings = {displaySpellIDWindow=false}
local harmful = {}
C_UnitAuras = {GetAuraDataByIndex=function(unit, i, filter)
    if unit=='player' and filter=='HARMFUL' then return harmful[i] end
end}
log:Initialize(settings);window:Initialize(settings)
local rows = settings.combatLog
local poison = {auraInstanceID=secret, spellId=744, name='Poison', isHarmful=true}
harmful[1] = poison
fire('UNIT_AURA','player',{addedAuras={poison}})
fire('UNIT_AURA','player',{})
assert(#rows==1 and rows[1].spellID==744 and not rows[1].creatureID)
harmful[1] = nil
fire('UNIT_AURA','player',{})
fire('UNIT_AURA','player',{addedAuras={poison}})
assert(#rows==2 and rows[2].spellID==744,'a new event-only application survives')
local named = setmetatable({name='Curse', isHarmful=true, auraInstanceID=91}, {
    __index=function(_,key) if key=='spellId' then error('inaccessible') end end})
fire('UNIT_AURA','player',{addedAuras={named}})
assert(#rows==3 and rows[3].spellName=='Curse' and not rows[3].spellID)
local readable = {spellId=222, isHarmful=true, auraInstanceID=91, sourceUnit='nameplate1'}
C_UnitAuras.GetAuraDataByAuraInstanceID=function(_,id) if id==91 then return readable end end
fire('UNIT_AURA','player',{updatedAuraInstanceIDs={91}})
assert(#rows==3 and rows[3].spellID==222 and rows[3].creatureID==43)
fire('UNIT_AURA','player',{addedAuras={{spellId=900,isHarmful=secret},{spellId=901,isHelpful=true}}})
assert(#rows==3,'only harmful additions qualify')
''')
print('PASS: player debuffs with hidden instance, caster or spell ID, including short-lived additions')

lua.execute(r'''
local log,window=ns.BestiaryCombatLog,ns.SpellIDWindow
local guid='Creature-0-1-2-3-5239-ogre'
function UnitGUID(unit) if unit=='target' then return guid end end
function UnitName(unit) if unit=='target' then return 'Gordunni Mage-Lord' end end
function UnitExists(unit) return unit=='target' or unit=='player' end
function UnitIsPlayer(unit) return unit=='player' end
function UnitPlayerControlled(unit) return unit=='player' end
local calls,lines=0,{}
local combatLines={}
COMBATLOG={AddMessage=function(_,line) combatLines[#combatLines+1]=line end}
local function say(line) lines[#lines+1]=line end
local function tick(seconds) frames[1].scripts.OnUpdate(frames[1],seconds) end
local response,changed
C_UnitAuras={
    GetAuraDataByIndex=function() error('enumeration restricted') end,
    GetAuraDataBySpellName=function(unit,name,filter)
        assert(unit=='target' and name=='Bloodlust' and filter=='HELPFUL')
        calls=calls+1
        if response=='error' then error('named lookup restricted') end
        return response
    end,
    GetAuraDataByAuraInstanceID=function(unit,id)
        assert(unit=='target' and id==84)
        return changed
    end,
}
local settings={displaySpellIDWindow=false}
log:Initialize(settings);window:Initialize(settings)
window:WatchBuff('Bloodlust',say)
assert(calls==1 and #settings.combatLog==0 and frames[1].scripts.OnUpdate)
tick(.4);assert(calls==1)
response='error';tick(.6);assert(calls==2)
response={};forbiddenTables[response]=true;tick(1)
response={auraInstanceID=83,spellId=secret,name=secret,sourceUnit=secret};tick(1)
assert(#settings.combatLog==0 and frames[1].scripts.OnUpdate,'watch never guesses a hidden ID')
response.sourceUnit='player';response.spellId=70042;tick(1)
assert(#settings.combatLog==0,'known player sources remain excluded')
response.sourceUnit='vanished'
setmetatable(response,{__index=function(_,k) if k=='dispelName' then error('field restricted') end end})
tick(1)
local buff=settings.combatLog[1]
assert(#settings.combatLog==1 and buff.kind=='buff' and buff.creatureID==5239 and buff.spellID==70042)
assert(not buff.caster and not frames[1].scripts.OnUpdate and lines[#lines]:find('70042',1,true))
assert(#combatLines==1 and combatLines[1]:find('Buff on Gordunni Mage-Lord — Bloodlust (spell ID 70042)',1,true))
window:WatchBuff('Bloodlust',say)
assert(#settings.combatLog==1 and not frames[1].scripts.OnUpdate,'same public instance saved only once')
response=nil;window:WatchBuff('Bloodlust',say);window:WatchBuff('off',say)
assert(not frames[1].scripts.OnUpdate)
changed={isHelpful=secret,sourceUnit=secret,auraInstanceID=84,spellId=12544,name='Frost Armor'}
fire('UNIT_AURA','target',{updatedAuraInstanceIDs={84,secret}})
assert(#settings.combatLog==1,'restricted polarity cannot identify a target buff')
changed.isHelpful=true;changed.auraInstanceID=85
fire('UNIT_AURA','target',{updatedAuraInstanceIDs={84}})
assert(#settings.combatLog==1,'a different instance cannot satisfy the update')
changed.auraInstanceID=84
fire('UNIT_AURA','target',{updatedAuraInstanceIDs={84}})
fire('UNIT_AURA','target',{updatedAuraInstanceIDs={84}})
assert(#settings.combatLog==2 and settings.combatLog[2].spellID==12544 and settings.combatLog[2].creatureID==5239)
window:WatchBuff('Bloodlust',say)
response={sourceUnit=secret,auraInstanceID=85,spellId=6742,name='Bloodlust'}
fire('UNIT_AURA','target',{})
assert(#settings.combatLog==3 and settings.combatLog[3].spellID==6742 and not frames[1].scripts.OnUpdate)
response=nil;window:WatchBuff('Bloodlust',say)
ns.IsFieldbookSectionEnabled=function() return false end
window:ApplySettings();assert(not frames[1].scripts.OnUpdate)
ns.IsFieldbookSectionEnabled=nil
''')
print('PASS: named aura watch, unavailable fields, repeat sightings, changed instances and cancellation')

lua.execute(r'''
local target={}
C_UnitAuras={
    GetAuraSlots=function(unit) if unit=='target' and target[1] then return nil,11,12 end end,
    GetAuraDataBySlot=function(_,slot) if slot==11 then return target[1] end end,
    GetAuraDataByIndex=function(unit,i) if unit=='target' then return target[i] end end,
}
local settings={displaySpellIDWindow=true}
ns.BestiaryCombatLog:Initialize(settings);ns.SpellIDWindow:Initialize(settings)
target[1]={sourceUnit=secret,spellId=12544,name='Frost Armor',auraInstanceID=secret}
target[2]={sourceUnit=secret,spellId=6742,name='Bloodlust',auraInstanceID=90}
fire('UNIT_AURA','target',{})
assert(#settings.combatLog==2 and settings.combatLog[1].spellID==12544 and settings.combatLog[2].spellID==6742)
fire('UNIT_AURA','target',{})
assert(#settings.combatLog==2,'a visible slot and overlapping indexed result must not duplicate the buff')
local reply
ns.SpellIDWindow:WatchBuff('Bloodlust',function(line) reply=line end)
assert(reply:find('spell ID 6742',1,true) and not frames[1].scripts.OnUpdate and #settings.combatLog==2,
    'normal aura evidence also confirms the watch when the named API is unavailable')
''')
print('PASS: partial slot enumeration retains both buffs with a visible Spell ID window')
