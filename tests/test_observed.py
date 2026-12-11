"""Run with Python + lupa (Lua 5.1). No game or live SavedVariables required."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / '.codex-test-deps'))
from lua_files import lua_path
from lupa.lua51 import LuaRuntime

source = lua_path('AzerothFieldbook.lua').read_text()
lua = LuaRuntime(unpack_returned_tuples=True)
validation = lua.table()
lua.execute(lua_path('Locale.lua').read_text(encoding='utf-8'),'ForeverFieldbook',validation)
lua.execute(lua_path('BestiaryJournal.lua').read_text(), 'ForeverFieldbook', validation)
def execute_source(namespace=None):
    if namespace is None:
        namespace = lua.table()
    namespace.ValidTrackingSections = validation.ValidTrackingSections
    lua.execute(lua_path('Locale.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(lua_path('Modules.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(lua_path('Secrets.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(lua_path('BestiaryTargets.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(lua_path('BestiaryObserver.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(lua_path('BestiaryTooltips.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(lua_path('BestiaryJournalSetup.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(lua_path('BestiaryEvents.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(lua_path('BestiaryStartup.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', namespace)
    lua.execute(source, 'ForeverFieldbook', namespace)

lua.execute(r'''
clock = 0
tooltipIDs=false;tooltipWrites=0
function GetCVarBool(key) assert(key=='tooltipShowAuraSpellIDs');return tooltipIDs end
function SetCVar(key,value)
    assert(key=='tooltipShowAuraSpellIDs');tooltipIDs=value=='1';tooltipWrites=tooltipWrites+1
end
function GetTime() return clock end
secret = {}
function issecretvalue(v) return rawequal(v, secret) end
SlashCmdList = {}
messages = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) messages[#messages+1] = m end }
frames = {}
function CreateFrame()
    local f = { events = {} }
    function f:RegisterEvent(e) self.events[e] = true end
    function f:SetScript(script, fn)
        if script == 'OnEvent' then self.handler = fn else self[script] = fn end
    end
    frames[#frames+1] = f
    return f
end
function fire(e, ...) frames[1].handler(frames[1], e, ...) end
guid = 'Creature-0-1-2-3-42-000001'
playerGUID = 'Player-0-1-2-3-999-000001'
visible, exists, hostile, controlled = true, true, true, false
dead = false
function UnitGUID(unit) return unit == 'player' and playerGUID or guid end
function UnitExists() return exists end
function UnitIsVisible() return visible end
function UnitCanAttack() return hostile end
function UnitPlayerControlled() return controlled end
function UnitIsDead() return dead end
function UnitIsUnit(a, b) return a == alias and b == 'target' end
function UnitCastingInfo() return castName, nil, nil, nil, nil, nil, nil, nil, castID end
function UnitChannelInfo() return channelName, nil, nil, nil, nil, nil, nil, channelID end
lookups = {}
C_Spell = {GetSpellName = function(id)
    lookups[#lookups+1] = id
    return 'Test ability '..id
end}
GameTooltip = { lines = {} }
function GameTooltip:GetUnit() return 'Test creature', 'mouseover' end
function GameTooltip:AddLine(s) self.lines[#self.lines+1] = s end
TooltipDataProcessor = {AddTooltipPostCall = function(_, fn) tooltipHook = fn end}
Enum = {TooltipDataType = {Unit = 1}}
function count()
    local n = 0
    for _, c in pairs(ForeverFieldbookDB.bestiary.creatures) do
        for _ in pairs(c.spells) do n=n+1 end
        for _ in pairs(c.names or {}) do n=n+1 end
    end
    return n
end
function cast(unit, id, event) fire(event or 'UNIT_SPELLCAST_START', unit, 'cast', id) end
function check(value, message) assert(value, message) end
''')
execute_source()
lua.execute(r'''
-- Preloaded original data must never affect the new database.
ClassicBestiary = {map = {[42] = {999}}, tip = {}, st = {}}
fire('ADDON_LOADED', 'OtherAddon')
check(ForeverFieldbookDB == nil, 'unrelated load')
fire('ADDON_LOADED', 'ForeverFieldbook')
check(count() == 0, 'empty start')
check(tooltipIDs and tooltipWrites==1, 'standalone observer enables tooltip IDs by default')
tooltipHook(GameTooltip)
check(#GameTooltip.lines == 0 and #lookups == 0, 'unknown hover leaks nothing')
cast('target', 101)
check(count() == 1, 'learn cast start')
cast('target', 101)
cast('mouseover', 101)
check(count() == 1, 'deduplicate unit aliases and repeat casts')
cast('target', 102, 'UNIT_SPELLCAST_SUCCEEDED')
cast('mouseover', 103, 'UNIT_SPELLCAST_CHANNEL_START')
cast('target', 104, 'UNIT_SPELLCAST_EMPOWER_START')
check(count() == 4, 'instant, channel and empower')
for _, unit in ipairs({'focus','boss1','nameplate1','party1target','player','pet'}) do
    cast(unit, 999)
end
check(count() == 4, 'ignore background and player units')
visible = false; cast('target', 999); visible = true
exists = false; cast('target', 999); exists = true
hostile = false; cast('target', 999); hostile = true
controlled = true; cast('target', 999); controlled = false
check(count() == 4, 'visibility and hostility gates')
for _, bad in ipairs({secret, 0, -1, 1.5, '999', math.huge}) do cast('target', bad) end
cast(secret, 999)
visible = secret; cast('target', 999); visible = true
hostile = secret; cast('target', 999); hostile = true
controlled = secret; cast('target', 999); controlled = false
guid = secret; cast('target', 999)
guid = 'Player-1-42'; cast('target', 999)
guid = 'Pet-0-1-2-3-42-000001'; cast('target', 999)
guid = 'Creature-0-1-2-3-42-000001'
check(count() == 4, 'fail closed on all restricted/invalid inputs')
local oldGUID = UnitGUID
UnitGUID = function() error('restricted') end
cast('target', 999)
UnitGUID = oldGUID
check(count() == 4, 'API failure')
castName, castID = 'Active cast', 105
fire('PLAYER_TARGET_CHANGED')
castName, castID = nil, nil
channelName, channelID = 'Active channel', 106
fire('UPDATE_MOUSEOVER_UNIT')
channelName, channelID = nil, nil
check(count() == 6, 'active cast and channel return positions')
castName, castID = secret, secret
fire('PLAYER_TARGET_CHANGED')
castName, castID = nil, nil
check(count() == 6, 'secret active cast')
tooltipHook(GameTooltip)
check(#GameTooltip.lines == 7, 'header plus only six observed names')
for _, name in ipairs(GameTooltip.lines) do check(not name:find('999'), 'no unseen name') end
for _, id in ipairs(lookups) do check(id ~= 999, 'never query an unseen spell') end
-- Even a matching numeric ID must not show creature discoveries on other types.
local lookupCount = #lookups
for _, otherGUID in ipairs({'Player-1-42', 'Pet-0-1-2-3-42-000001',
    'Vehicle-0-1-2-3-42-000001'}) do
    guid = otherGUID
    GameTooltip.lines = {}
    tooltipHook(GameTooltip)
    cast('target', 999)
    cast('mouseover', 999, 'UNIT_SPELLCAST_SUCCEEDED')
    castName, castID = 'Not an NPC cast', 999
    fire('PLAYER_TARGET_CHANGED')
    fire('UPDATE_MOUSEOVER_UNIT')
    castName, castID = nil, nil
    check(#GameTooltip.lines == 0 and count() == 6, 'NPC-only learning and tooltip')
end
guid = 'Creature-0-1-2-3-42-000001'
for _, ownership in ipairs({true, secret}) do
    controlled = ownership
    GameTooltip.lines = {}
    tooltipHook(GameTooltip)
    cast('target', 999)
    check(#GameTooltip.lines == 0 and count() == 6, 'controlled creature excluded')
end
controlled = false
check(#lookups == lookupCount, 'excluded units never query spell names')
GameTooltip.lines = {}
tooltipHook(GameTooltip)
check(#GameTooltip.lines == 7, 'ordinary NPC tooltip still works')
guid = 'Creature-0-1-2-3-43-000001'
GameTooltip.lines = {}
tooltipHook(GameTooltip)
check(#GameTooltip.lines == 0, 'no cross-creature leak')
cast('target', 101)
check(count() == 7, 'same spell needs independent creature evidence')
check(#messages == 0, 'alerts default off')
SlashCmdList.AZEROTHFIELDBOOK('alerts')
ForeverFieldbookDB.spellFeedback=true
cast('target', 107)
check(messages[#messages]:find('107'), 'optional spell feedback')
saved = ForeverFieldbookDB
saved.showSpellIDs=false;saved.spellIDTooltipInitialized=false
''')
# Reload through the current SavedVariables database.
execute_source()
lua.execute(r'''
frames[2].handler(frames[2], 'ADDON_LOADED', 'ForeverFieldbook')
check(ForeverFieldbookDB == saved and count() == 8, 'current database reloads without data loss')
check(not tooltipIDs and tooltipWrites==2 and saved.showSpellIDs==false, 'standalone reload respects explicit opt-out despite stale marker')
SlashCmdList.AZEROTHFIELDBOOK('reset')
check(count() == 8, 'reset requires explicit command')
SlashCmdList.AZEROTHFIELDBOOK('wipe confirm all')
check(count() == 8, 'cannot skip confirmation one')
SlashCmdList.AZEROTHFIELDBOOK('wipe')
SlashCmdList.AZEROTHFIELDBOOK('wipe cancel')
SlashCmdList.AZEROTHFIELDBOOK('wipe confirm')
check(count() == 8, 'cancel disarms confirmation')
SlashCmdList.AZEROTHFIELDBOOK('wipe')
clock = 61
SlashCmdList.AZEROTHFIELDBOOK('wipe confirm')
check(count() == 8, 'confirmation expires')
SlashCmdList.AZEROTHFIELDBOOK('wipe')
SlashCmdList.AZEROTHFIELDBOOK('  WIPE   CONFIRM  ')
check(messages[#messages]:find('has been wiped', 1, true), 'second command completes wipe with extra spaces')
check(count() == 0, 'reset clears')
check(tooltipIDs and tooltipWrites==3, 'standalone settings wipe restores tooltip default')
ForeverFieldbookDB = nil
''')
execute_source()
lua.execute("frames[3].handler(frames[3], 'ADDON_LOADED', 'ForeverFieldbook'); check(count() == 0, 'new character empty')")
lua.execute(r'''
alias = 'nameplate7'
frames[3].handler(frames[3], 'UNIT_SPELLCAST_SUCCEEDED', alias, 'cast', 201)
check(count() == 1, 'event alias matching current target is accepted')
frames[3].handler(frames[3], 'UNIT_SPELLCAST_SUCCEEDED', 'nameplate8', 'cast', 202)
check(count() == 1, 'unrelated nameplate still excluded')
castName, castID = 'Observed ongoing cast', 203
frames[3].OnUpdate(frames[3], 0.1)
check(count() == 1, 'poll throttled')
frames[3].OnUpdate(frames[3], 0.1)
check(count() == 2, 'ongoing cast detected without start event')
castName, castID = secret, secret
frames[3].OnUpdate(frames[3], 0.2)
check(count() == 2, 'poll cannot learn restricted cast')
SlashCmdList.AZEROTHFIELDBOOK('debug')
local found = false
for _, m in ipairs(messages) do if m:find('name SECRET; ID SECRET', 1, true) then found = true end end
check(found, 'restricted cast diagnostic')
castName, castID = 'Player cast', 204
guid = 'Player-1-42'
frames[3].OnUpdate(frames[3], 0.2)
check(count() == 2, 'poll excludes players')
guid = 'Creature-0-1-2-3-43-000001'
local oldName = C_Spell.GetSpellName
C_Spell.GetSpellName = function() return nil end
castName, castID = 'Actually observed name', 205
frames[3].handler(frames[3], 'UNIT_SPELLCAST_START', 'target', 'cast', 205)
check(count() == 3, 'active cast name works with uncached spell')
C_Spell.GetSpellName = oldName
castName, castID = nil, nil
local beforeLookups = #lookups
castName, castID = 'Publicly observed potion', secret
frames[3].handler(frames[3], 'UNIT_SPELLCAST_START', 'target', secret, secret)
check(count() == 4, 'readable cast name does not require readable ID')
check(#lookups == beforeLookups, 'hidden ID never sent to spell API')
frames[3].OnUpdate(frames[3], 0.2)
check(count() == 4, 'name-only observations deduplicate')
GameTooltip.lines = {}
tooltipHook(GameTooltip)
local displayed = false
for _, line in ipairs(GameTooltip.lines) do
    if line == 'Publicly observed potion' then displayed = true end
end
check(displayed, 'name-only observation displayed')
castID = 206
frames[3].OnUpdate(frames[3], 0.2)
check(count() == 4, 'readable ID upgrades name record without duplicate')
castName, castID = secret, secret
frames[3].OnUpdate(frames[3], 0.2)
check(count() == 4, 'both hidden still skipped')
castName, castID = 'Unseen player ability', secret
guid = 'Player-1-42'
frames[3].OnUpdate(frames[3], 0.2)
check(count() == 4, 'name-only path remains NPC-only')
''')
lua.execute(r'''
guid = 'Creature-0-1-2-3-43-000001'
castName, castID = nil, nil
channelName, channelID = nil, nil
local oldCasting = UnitCastingInfo
local function debugOutput()
    messages = {}
    SlashCmdList.AZEROTHFIELDBOOK('debug')
    return table.concat(messages, '\n')
end
UnitCastingInfo = function() error('DO_NOT_PRINT_UNSEEN_SPELL') end
frames[3].OnUpdate(frames[3], 0.2)
local output = debugOutput()
check(output:find('target UnitCastingInfo: API ERROR (pcall failed)', 1, true), 'API exception classified')
check(not output:find('DO_NOT_PRINT_UNSEEN_SPELL', 1, true), 'error payload never printed')
UnitCastingInfo = oldCasting
frames[3].OnUpdate(frames[3], 0.2)
output = debugOutput()
check(output:find('target UnitCastingInfo: IDLE', 1, true), 'nil cast is idle not restricted')
check(output:find('Earlier non-readable result: API ERROR', 1, true), 'error evidence retained after idle')
UnitCastingInfo = nil
frames[3].OnUpdate(frames[3], 0.2)
check(debugOutput():find('target UnitCastingInfo: API MISSING', 1, true), 'missing API distinguished')
UnitCastingInfo = oldCasting
castName, castID = secret, nil
frames[3].OnUpdate(frames[3], 0.2)
check(debugOutput():find('name SECRET; ID MISSING', 1, true), 'fields classified independently')
castName, castID = '', -1
frames[3].OnUpdate(frames[3], 0.2)
check(debugOutput():find('name INVALID; ID INVALID', 1, true), 'invalid public data distinguished')
castName, castID = secret, secret
frames[3].OnUpdate(frames[3], 0.2)
castName, castID = nil, nil
frames[3].OnUpdate(frames[3], 0.2)
check(debugOutput():find('Earlier non-readable result: name SECRET; ID SECRET', 1, true), 'secret evidence retained after idle')
controlled = secret
check(debugOutput():find('target: UnitPlayerControlled: SECRET', 1, true), 'ownership secret diagnosed')
controlled = false
local oldGUID = UnitGUID
UnitGUID = function() error('DO_NOT_PRINT_GUID_ERROR') end
check(debugOutput():find('target: UnitGUID: API ERROR', 1, true), 'identity error diagnosed')
UnitGUID = oldGUID
guid = 'Creature-0-1-2-3-9999-000001'
GameTooltip.lines = {}
tooltipHook(GameTooltip)
output = debugOutput()
check(output:find('Last tooltip: Eligible NPC, but no saved observations', 1, true), 'empty database distinguished from display error')
check(count() == 4, 'diagnostic failures cannot add abilities')
''')
# Exercise real TOC order and encounter -> SavedVariables -> tooltip integration.
namespace = lua.table()
lua.execute(lua_path('BestiaryEncounterReader.lua').read_text(), 'ForeverFieldbook', namespace)
execute_source(namespace)
lua.execute(r'''
ForeverFieldbookDB = nil
frames[4].handler(frames[4], 'ADDON_LOADED', 'ForeverFieldbook')
function InCombatLockdown() return false end
function UnitAffectingCombat() return false end
Enum.DamageMeterType = {DamageDone=0, HealingDone=2, DamageTaken=7, EnemyDamageTaken=10}
Enum.DamageMeterSourceDisplayType = {Ally=1, Enemy=2}
C_DamageMeter = {
    IsDamageMeterAvailable = function() return true end,
    GetAvailableCombatSessions = function() return {{sessionID=1}} end,
    GetCombatSessionFromID = function(_, mode)
        if mode == 10 then return {combatSources={{sourceCreatureID=42, name='Test NPC', classFilename='', isLocalPlayer=false}}} end
        if mode == 7 then return {combatSources={{sourceGUID='Player-1-1'}}} end
        return {combatSources={}}
    end,
    GetCombatSessionSourceFromID = function()
        return {combatSpells={{spellID=601, creatureName='', combatSpellDetails={unitName='Test NPC', unitClassFilename='', isMob=true, isPet=false}}}}
    end
}
castName, castID = nil, nil
frames[4].handler(frames[4], 'PLAYER_REGEN_ENABLED')
frames[4].OnUpdate(frames[4], 1.1)
check(not ForeverFieldbookDB.bestiary.creatures[42], 'historical encounter results cannot create Bestiary entries')
guid = 'Creature-0-1-2-3-42-000001'
GameTooltip.lines = {}
tooltipHook(GameTooltip)
check(#GameTooltip.lines == 0, 'unattached historical spell data is not rendered')
SlashCmdList.AZEROTHFIELDBOOK('wipe')
SlashCmdList.AZEROTHFIELDBOOK('wipe confirm')
frames[4].OnUpdate(frames[4], 4)
check(count() == 0, 'main reset stops queued reimport')
''')
toc = Path(__file__).resolve().parents[1].joinpath('Forever-Fieldbook.toc').read_text()
assert 'db.lua' not in toc
assert '## Title: Forever Fieldbook' in toc
assert '## SavedVariablesPerCharacter: ForeverFieldbookDB' in toc
assert 'ClassicBestiaryObservedDB' not in toc
assert 'COMBAT_LOG_EVENT_UNFILTERED' not in source
assert 'Disabled: Forever marks combat aura payloads as secret' in source
book_namespace = lua.table()
lua.execute(lua_path('BestiaryJournal.lua').read_text(), 'ForeverFieldbook', book_namespace)
execute_source(book_namespace)
lua.execute(r'''
ForeverFieldbookDB = nil
function UnitName() return 'Test humanoid' end
function UnitCreatureType() return 'Humanoid' end
function UnitLevel() return 9 end
function UnitIsTapDenied() return false end
frames[5].handler(frames[5], 'ADDON_LOADED', 'ForeverFieldbook')
castName, castID = 'Observed trap', nil
frames[5].handler(frames[5], 'PLAYER_TARGET_CHANGED')
local entry=ForeverFieldbookDB.bestiary.entries[42]
check(entry.category=='Humanoid' and entry.levelMin==9,'main records creature metadata')
frames[5].handler(frames[5], 'PARTY_KILL', playerGUID, guid)
dead=true; frames[5].handler(frames[5], 'UNIT_HEALTH', 'target'); frames[5].handler(frames[5], 'UNIT_HEALTH', 'target')
check(entry.kills==1,'observed creature death increments kill counter once per GUID')
entry.kills=0
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==0,'zero kills and unconfirmed abilities add no tooltip lines')
entry.kills=1
dead=false
GameTooltip.lines={}; tooltipHook(GameTooltip)
check(#GameTooltip.lines==1 and GameTooltip.lines[1]=='Kills: 1','kill count is shown by default without exposing unconfirmed abilities')
ForeverFieldbookDB.showKillCountTooltips=false
GameTooltip.lines={}; tooltipHook(GameTooltip)
check(#GameTooltip.lines==0,'disabling kill counts restores the ability-only tooltip')
ForeverFieldbookDB.showKillCountTooltips=true
entry.confirmed=true; entry.abilities['Observed trap'].state='confirmed'
ForeverFieldbookDB.bestiary.creatures={}
GameTooltip.lines={}; tooltipHook(GameTooltip)
check(GameTooltip.lines[1]=='Observed trap','manual journal abilities work without automatic DB')
check(GameTooltip.lines[2]=='Kills: 1','locked entries include the same kill count')
ForeverFieldbookDB.showKillCountTooltips=false
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==1 and GameTooltip.lines[1]=='Observed trap','kill toggle leaves confirmed abilities visible')
ForeverFieldbookDB.showKillCountTooltips=true

-- Behaviour tooltip opt-in is independent of abilities, kills and disposition.
entry.behaviours={Melee=true,Patrols=true,['Flees at low health']=true,Heals=false,
    Hostile=true,Neutral=true,Tameable=true,Unknown=true}
entry.disposition='Hostile'
entry.rumours={{kind='behaviour',value='Summons'}}
ForeverFieldbookDB.showKillCountTooltips=false
entry.abilities['Observed trap'].showInTooltip=false
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==1 and GameTooltip.lines[1]=='Flees at low health, Melee, Patrols','behaviour tooltip option defaults on')
ForeverFieldbookDB.showBehaviourTooltips=true
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==1 and GameTooltip.lines[1]=='Flees at low health, Melee, Patrols',
    'checked traits display alone on locked entries; dispositions, unchecked marks and rumours stay excluded')
entry.behaviours.Melee=false;entry.disposition='Neutral'
GameTooltip.lines={};tooltipHook(GameTooltip)
check(GameTooltip.lines[1]=='Flees at low health, Patrols','unchecked traits disappear without exposing disposition')
entry.abilities['Observed trap'].showInTooltip=true
ForeverFieldbookDB.showKillCountTooltips=true
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==3 and GameTooltip.lines[1]=='Observed trap'
    and GameTooltip.lines[2]=='Flees at low health, Patrols' and GameTooltip.lines[3]=='Kills: 1',
    'behaviour traits coexist with selected abilities and kill count')
ForeverFieldbookDB.showBehaviourTooltips=false
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==2 and entry.behaviours.Patrols,'turning off display preserves knowledge and other tooltip facts')
entry.behaviours={};entry.rumours={};entry.disposition=nil
ForeverFieldbookDB.showBehaviourTooltips=true
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==2,'no empty behaviour line')
ForeverFieldbookDB.showBehaviourTooltips=false

-- Known defenses stay compact and visible without abilities or kill counts.
ForeverFieldbookDB.showKillCountTooltips=false
entry.abilities['Observed trap'].showInTooltip=false
entry.category='Mechanical';ForeverFieldbookDB.showExpectedImmunities=true
entry.rumours={{kind='resistance',value='Nature'},{kind='immunity',value='Polymorph'}}
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==0,'expected type immunities and unverified defense rumours add no lines')
entry.resistances={Frost=true,Fire=true,Holy=false,Fear=true,Unknown=true,Arcane='true'}
entry.immunities={Stun=true,Shadow=true,Fear=true,Polymorph=false,Unknown=true,Bleed='true'}
for _,locked in ipairs({false,true}) do
    entry.confirmed=locked;GameTooltip.lines={};tooltipHook(GameTooltip)
    check(#GameTooltip.lines==2 and GameTooltip.lines[1]=='Resists: Fire, Frost'
        and GameTooltip.lines[2]=='Immune: Fear, Shadow, Stun',
        'locked and unlocked entries show only checked, recognised defenses in sorted compact lists')
end
ForeverFieldbookDB.showTooltips=false
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==0 and entry.resistances.Fire and entry.immunities.Fear,'master toggle hides defenses without changing knowledge')
ForeverFieldbookDB.showTooltips=true
entry.resistances=nil;GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==1 and GameTooltip.lines[1]=='Immune: Fear, Shadow, Stun','immunities alone need no resistance heading')
entry.resistances={Frost=true};entry.immunities=nil
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==1 and GameTooltip.lines[1]=='Resists: Frost','resistances alone need no immunity heading')
entry.immunities={Fear=true};entry.behaviours={Patrols=true}
ForeverFieldbookDB.showBehaviourTooltips=true;ForeverFieldbookDB.showKillCountTooltips=true
entry.abilities['Observed trap'].showInTooltip=true
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==5 and GameTooltip.lines[1]=='Observed trap'
    and GameTooltip.lines[2]=='Resists: Frost' and GameTooltip.lines[3]=='Immune: Fear'
    and GameTooltip.lines[4]=='Patrols' and GameTooltip.lines[5]=='Kills: 1',
    'defenses coexist with abilities, behaviours and kill counts without spacer or header clutter')
entry.resistances={};entry.immunities={};entry.behaviours={};entry.rumours={};entry.category='Humanoid'
ForeverFieldbookDB.showExpectedImmunities=false;ForeverFieldbookDB.showBehaviourTooltips=false
GameTooltip.lines={};tooltipHook(GameTooltip)
check(#GameTooltip.lines==2,'empty defenses leave the existing tooltip unchanged')

-- Resolved abilities render icons and optional public spell descriptions.
entry.confirmed=false
local ability=entry.abilities['Observed trap']
ability.spellID=601
local ctrl, shown=false,true
local iconValue, descriptionValue=12345,'Slows movement by 50% for 6 seconds.'
local metadataCalls=0
C_Spell.GetSpellTexture=function(id) check(id==601,'only saved spell ID queried');metadataCalls=metadataCalls+1;return iconValue end
C_Spell.GetSpellDescription=function(id) check(id==601,'only saved spell ID described');return descriptionValue end
function IsControlKeyDown() return ctrl end
function GameTooltip:IsShown() return shown end
function GameTooltip:SetUnit(unit)
    check(unit=='mouseover','refresh retains hovered unit')
    self.lines={};self.colours={};tooltipHook(self)
end
function GameTooltip:AddLine(text,r,g,b,wrap)
    self.lines[#self.lines+1]=text
    self.colours=self.colours or {};self.colours[#self.lines]={r,g,b,wrap}
end
GameTooltip:SetUnit('mouseover')
check(GameTooltip.lines[1]=='|T12345:16:16:0:0|t Observed trap','icon precedes resolved name')
check(GameTooltip.lines[2]=='(Ctrl for details)' and GameTooltip.colours[2][1]==0.6,'available details have grey hint')
ctrl=true;frames[5].handler(frames[5],'MODIFIER_STATE_CHANGED','LCTRL',1)
check(GameTooltip.lines[2]==descriptionValue and #GameTooltip.lines==3,'Ctrl expands in place without duplicate lines')
ctrl=false;frames[5].handler(frames[5],'MODIFIER_STATE_CHANGED','LCTRL',0)
check(GameTooltip.lines[2]=='(Ctrl for details)' and #GameTooltip.lines==3,'Ctrl release collapses in place')
shown=false;ctrl=true;frames[5].handler(frames[5],'MODIFIER_STATE_CHANGED','LCTRL',1)
check(GameTooltip.lines[2]=='(Ctrl for details)','hidden tooltip is not rebuilt')
shown=true;ctrl=false
entry.resistances={Fire=true};entry.immunities={Stun=true}
GameTooltip:SetUnit('mouseover')
for _,expanded in ipairs({true,false}) do
    ctrl=expanded;frames[5].handler(frames[5],'MODIFIER_STATE_CHANGED','LCTRL',expanded and 1 or 0)
    check(#GameTooltip.lines==5 and GameTooltip.lines[3]=='Resists: Fire' and GameTooltip.lines[4]=='Immune: Stun',
        'Ctrl rebuilds preserve compact defenses without duplicating lines')
    check(GameTooltip.colours[3][4] and GameTooltip.colours[4][4],'defense lists wrap within the tooltip')
end
entry.resistances={};entry.immunities={}
for _,value in ipairs({secret,''}) do
    descriptionValue=value;GameTooltip:SetUnit('mouseover')
    check(#GameTooltip.lines==2,'secret or empty description has no hint')
end
iconValue=secret;descriptionValue=secret;GameTooltip:SetUnit('mouseover')
check(GameTooltip.lines[1]=='Observed trap','secret metadata falls back to saved name')
C_Spell.GetSpellDescription=function() error('unavailable') end
GameTooltip:SetUnit('mouseover');check(#GameTooltip.lines==2,'description API errors are safe')
local callsBefore=metadataCalls
ability.showInTooltip=false;GameTooltip:SetUnit('mouseover')
check(#GameTooltip.lines==1 and metadataCalls==callsBefore,'unchecked ability has no metadata lookup or hint')
ability.showInTooltip=true;ability.state='pending';GameTooltip:SetUnit('mouseover')
check(#GameTooltip.lines==1 and metadataCalls==callsBefore,'pending ability has no metadata lookup')
ability.state='confirmed';ability.spellID=nil;GameTooltip:SetUnit('mouseover')
check(GameTooltip.lines[1]=='Observed trap' and #GameTooltip.lines==2 and metadataCalls==callsBefore,'unresolved ability remains name only')
ability.showInTooltip=nil;C_Spell.GetSpellTexture=nil;C_Spell.GetSpellDescription=nil
ctrl=false;entry.confirmed=true

guid='Creature-0-1-2-3-42-locked'
castName,castID='Locked new ability',888
frames[5].handler(frames[5], 'UNIT_SPELLCAST_SUCCEEDED', 'target', nil, 888)
check(not entry.abilities['Locked new ability'] and next(ForeverFieldbookDB.bestiary.creatures)==nil,'locked casts cannot alter either saved knowledge store')
frames[5].handler(frames[5], 'PARTY_KILL', playerGUID, guid)
dead=true; frames[5].handler(frames[5], 'UNIT_HEALTH', 'target')
check(entry.kills==2,'locked creature kill progress continues')
-- Grey/low-level kills need neither an XP event nor a health event.
dead=false; hostile=true; guid='Creature-0-1-2-3-42-grey'
local oldLevel=UnitLevel
function UnitLevel() return 1 end
function UnitXP() error('kill tracking must not query XP') end
frames[5].handler(frames[5], 'PLAYER_TARGET_CHANGED')
frames[5].handler(frames[5], 'PARTY_KILL', playerGUID, guid)
dead=true; hostile=false
frames[5].OnUpdate(frames[5],0.2)
check(entry.kills==3,'polling counts known corpse without XP or continued attackability')
frames[5].OnUpdate(frames[5],0.2)
check(entry.kills==3,'polling and aliases do not double-count corpse')
guid='Creature-0-1-2-3-42-unseen'
frames[5].OnUpdate(frames[5],0.2)
check(entry.kills==3,'corpse fallback rejects an unobserved GUID')
dead=false; hostile=true; guid='Creature-0-1-2-3-42-controlled'
frames[5].handler(frames[5], 'PLAYER_TARGET_CHANGED')
frames[5].handler(frames[5], 'PARTY_KILL', playerGUID, guid)
dead=true; hostile=false; controlled=true
frames[5].OnUpdate(frames[5],0.2)
check(entry.kills==3,'corpse fallback rejects player-controlled units')
controlled=false; hostile=true; UnitLevel=oldLevel

dead=false
guid='Player-1-42'; GameTooltip.lines={}; tooltipHook(GameTooltip)
check(#GameTooltip.lines==0,'journal still excludes players')

controlled = true
local petName, playerClass, ownPet = 'Buck', 'HUNTER', true
local familyID = 5
function UnitCreatureFamily(unit) assert(unit == 'pet'); return 'Localized family', familyID end
function GameTooltip:GetUnit() return petName, 'mouseover' end
function UnitClass(unit) assert(unit == 'player'); return 'Localized class', playerClass end
function UnitIsUnit(unit, other) return ownPet and unit == 'mouseover' and other == 'pet' end
GameTooltip:SetUnit('mouseover')
local colour = GameTooltip.colours[1]
check(#GameTooltip.lines == 1 and GameTooltip.lines[1] == 'Diet: Books', 'Buck gets his diet line')
check(colour[1] == 128/255 and colour[2] == 208/255 and colour[3] == 1, 'diet uses Fieldbook cyan')
familyID = 1
GameTooltip:SetUnit('mouseover')
check(#GameTooltip.lines == 0, 'a wolf named Buck gets no diet line')
familyID = nil
GameTooltip:SetUnit('mouseover')
check(#GameTooltip.lines == 0, 'the family must be known')
familyID = 5
ownPet = false
GameTooltip:SetUnit('mouseover')
check(#GameTooltip.lines == 0, 'another pet named Buck gets no diet line')
ownPet, playerClass = true, 'WARLOCK'
GameTooltip:SetUnit('mouseover')
check(#GameTooltip.lines == 0, 'the owner must be a hunter')
playerClass, petName = 'HUNTER', 'buck'
GameTooltip:SetUnit('mouseover')
check(#GameTooltip.lines == 0, 'the pet name must match exactly')
petName, ForeverFieldbookDB.showTooltips = 'Buck', false
GameTooltip:SetUnit('mouseover')
check(#GameTooltip.lines == 0, 'the diet respects the master tooltip setting')
''')
book_namespace.ShowDebugReport = lua.eval('function(text) copiedDebugReport=text end')
lua.execute(r'''messages={}
SlashCmdList.AZEROTHFIELDBOOK('debug')
check(#messages==0,'copyable report does not flood chat')
check(copiedDebugReport:find('Last cast check:',1,true),'copy window receives the cast diagnostics')
check(copiedDebugReport:find('Equal-hit automation',1,true),'final diagnostic line included')
''')
print('PASS: Lua 5.1 observation, spoiler boundaries, restricted input, tooltip, journal integration, reload and reset tests')
