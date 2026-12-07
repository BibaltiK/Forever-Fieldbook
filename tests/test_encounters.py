"""Encounter fixtures model Blizzard's documented direction and field names."""
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / '.codex-test-deps'))
from lupa.lua51 import LuaRuntime

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns = {}
secret = {}
function issecretvalue(v) return rawequal(v, secret) end
combat = false
function InCombatLockdown() return combat end
function UnitAffectingCombat() return combat end
Enum = {
    DamageMeterType = {DamageDone=0, HealingDone=2, DamageTaken=7, EnemyDamageTaken=10},
    DamageMeterSourceDisplayType = {None=0, Ally=1, Enemy=2}
}
function npc(id, name)
    return {sourceCreatureID=id, name=name, classFilename='', isLocalPlayer=false,
        sourceDisplayType=0, sourceGUID='Creature-0-1-2-3-'..id..'-00001'}
end
function spell(id, name, mob, pet)
    return {spellID=id, creatureName='', combatSpellDetails={unitName=name,
        unitClassFilename=mob and '' or 'MAGE', isMob=mob, isPet=pet}}
end
calls = 0
sessionID = 1
roster = {npc(42, 'Test NPC')}
incoming = {spell(101, 'Test NPC', true, false), spell(901, 'Enemy Player', false, false),
    spell(902, 'Test NPC', true, true)}
outgoing = {spell(102, '', false, false)}
healing = {spell(103, '', false, false)}
petSpell = spell(903, '', false, false)
petSpell.creatureName = 'Pet contributor'
outgoing[#outgoing+1] = petSpell
party = {sourceGUID='Player-1-1', classFilename='MAGE', isLocalPlayer=false}
function summary(mode)
    if mode == 10 then return {combatSources=roster} end
    if mode == 7 then return {combatSources={party}} end
    return {combatSources={roster[1], party}}
end
function details(mode, guid, creatureID)
    if mode == 10 then error('EnemyDamageTaken must NEVER be imported') end
    if mode == 7 then return {combatSpells=incoming} end
    if creatureID == 42 then
        return {combatSpells=mode==2 and healing or outgoing}
    end
    return {combatSpells={spell(904, '', false, false)}}
end
C_DamageMeter = {
    IsDamageMeterAvailable = function() return true end,
    GetAvailableCombatSessions = function() calls=calls+1; return {{sessionID=sessionID}} end,
    GetCombatSessionFromID = function(_, mode) calls=calls+1; return summary(mode) end,
    GetCombatSessionSourceFromID = function(_, mode, guid, creatureID)
        calls=calls+1; return details(mode, guid, creatureID)
    end
}
saved, savedNames = {}, {}
function record(creatureID, spellID, creatureName)
    assert(type(creatureName)=='string' and creatureName~='', 'every import carries its roster identity')
    savedNames[creatureID] = creatureName
    saved[creatureID] = saved[creatureID] or {}
    if saved[creatureID][spellID] then return false end
    saved[creatureID][spellID] = true
    return true
end
function count()
    local n=0
    for _, spells in pairs(saved) do for _ in pairs(spells) do n=n+1 end end
    return n
end
function check(v, msg) assert(v, msg) end
''')
source = Path(__file__).resolve().parents[1].joinpath('BestiaryEncounterReader.lua').read_text()
lua.execute(source, 'AzerothFieldbook', lua.globals().ns)
lua.execute(r'''
reader = ns.CreateBestiaryEncounterReader(record)
combat = true
reader:Scan()
check(calls == 0 and count() == 0, 'no API queries during combat')
combat = secret
reader:Scan()
check(calls == 0, 'unreadable combat state fails closed')
combat = false
reader:Scan()
check(count() == 3, 'party incoming damage plus direct NPC damage/healing imported')
check(saved[42][101] and saved[42][102] and saved[42][103], 'correct spell-to-caster relationships')
check(savedNames[42]=='Test NPC', 'incoming, outgoing and healing proposals retain the creature name')
check(not saved[42][901] and not saved[42][902] and not saved[42][903] and not saved[42][904], 'players and pets excluded')
reader:Scan()
check(count() == 3 and reader.status:find('0 new',1,true), 'rescanning deduplicates')
incoming = {spell(104, 'Test NPC', true, false)}
roster[#roster+1] = npc(43, 'Test NPC')
reader:Scan()
check(count() == 3 and reader.stats.ambiguous == 1, 'same name/different ID rejected')
roster[2] = npc(42, 'Test NPC')
reader:Scan()
check(count() == 4 and saved[42][104], 'multiple instances of same NPC ID accepted')
roster[2] = nil
roster[2] = npc(42, 'Conflicting name')
outgoing[#outgoing+1] = spell(107, '', false, false)
reader:Scan()
check(count() == 4, 'conflicting names for one ID cannot create a named entry')
roster[2] = nil
outgoing[#outgoing] = nil
incoming = {spell(105, 'Unknown NPC', true, false)}
reader:Scan()
check(count() == 4, 'no cross-session/global name guessing')
incoming = {spell(105, 'Test NPC', true, false)}
roster[2] = secret
reader:Scan()
check(count() == 4, 'partially unreadable roster disables name matching')
roster[2] = nil
for i=2,251 do roster[i] = npc(42, 'Test NPC') end
reader:Scan()
check(count() == 4 and reader.stats.capped > 0, 'truncated roster disables name matching')
roster = {npc(42, 'Test NPC')}
incoming[1].spellID = secret
reader:Scan()
check(count() == 4, 'secret spell ID skipped')
incoming = {spell(106, 'Test NPC', true, false)}
incoming[1].combatSpellDetails.unitName = secret
reader:Scan()
check(count() == 4, 'secret attacker name skipped')
incoming[1].combatSpellDetails.unitName = 'Test NPC'
roster[1].sourceGUID = 'Pet-0-1-2-3-42-00001'
reader:Scan()
check(count() == 4, 'pet GUID excluded even with creature ID')
roster[1] = npc(42, 'Test NPC')
roster[1].sourceGUID = 'Player-1-42'
reader:Scan()
check(count() == 4, 'player GUID excluded even with creature ID')
roster[1] = npc(42, 'Test NPC')
roster[1].classFilename = 'MAGE'
reader:Scan()
check(count() == 4, 'player-like creature excluded')
roster[1] = npc(42, 'Test NPC')
roster[1].sourceDisplayType = 1
reader:Scan()
check(count() == 4, 'friendly creature excluded')
roster[1] = npc(42, 'Test NPC')
local oldSessions = C_DamageMeter.GetAvailableCombatSessions
C_DamageMeter.GetAvailableCombatSessions = function() error('Never print this payload') end
reader:Scan()
check(count() == 4 and reader.stats.errors == 1, 'API failure diagnosed safely')
C_DamageMeter.GetAvailableCombatSessions = function() return secret end
reader:Scan()
check(count() == 4 and reader.stats.unreadable == 1, 'secret session list skipped')
C_DamageMeter.GetAvailableCombatSessions = oldSessions
local oldName = roster[1].name
roster[1].name = nil
setmetatable(roster[1], {__index=function() error('restricted table access') end})
reader:Scan()
check(count() == 4 and reader.status:find('discarded',1,true), 'unexpected table error discards scan')
setmetatable(roster[1], nil)
roster[1].name = oldName
-- Two sessions with same name: matching must stay within each session.
C_DamageMeter.GetAvailableCombatSessions = function() return {{sessionID=1},{sessionID=2}} end
C_DamageMeter.GetCombatSessionFromID = function(sid, mode)
    if mode==10 then return {combatSources={npc(sid==1 and 42 or 99,'Test NPC')}} end
    if mode==7 then return {combatSources={party}} end
    return {combatSources={}}
end
C_DamageMeter.GetCombatSessionSourceFromID = function(sid)
    return {combatSpells={spell(200+sid,'Test NPC',true,false)}}
end
reader:Scan()
check(saved[42][201] and saved[99][202] and not saved[42][202] and not saved[99][201], 'session isolation')
local isolatedSummary, isolatedDetails = C_DamageMeter.GetCombatSessionFromID, C_DamageMeter.GetCombatSessionSourceFromID
C_DamageMeter.GetCombatSessionFromID = function(sid, mode)
    if mode==10 then return {combatSources={npc(777,sid==1 and 'First name' or 'Second name')}} end
    if mode==7 then return {combatSources={party}} end
    return {combatSources={}}
end
C_DamageMeter.GetCombatSessionSourceFromID = function(sid)
    return {combatSpells={spell(300+sid,sid==1 and 'First name' or 'Second name',true,false)}}
end
reader:Scan()
check(not saved[777] and reader.stats.ambiguous>0, 'conflicting identity across sessions discards every proposal for that ID')
C_DamageMeter.GetCombatSessionFromID, C_DamageMeter.GetCombatSessionSourceFromID = isolatedSummary, isolatedDetails
-- Clearing the bestiary must not immediately reimport retained old encounters.
reader:ForgetHistory()
saved = {}
reader:Scan()
check(count() == 0, 'reset excludes existing history')
C_DamageMeter.GetAvailableCombatSessions = function() return {{sessionID=3}} end
reader:Event('PLAYER_REGEN_ENABLED')
reader:Update(0.5)
check(count() == 0, 'post-combat delay')
reader:Update(0.6)
check(saved[99][203], 'new encounter after reset learned automatically')
reader:Event('DAMAGE_METER_RESET')
check(saved[99][203], 'meter reset preserves bestiary')
local lines = {}
reader:Report(function(s) lines[#lines+1]=s end)
check(#lines >= 5, 'encounter diagnostic report')
''')
print('PASS: encounter direction, party damage, NPC healing, exclusions, ambiguity, secrets, retries and reset')

lua.execute(r'''
local m=Enum.DamageMeterType
m.Absorbs,m.AvoidableDamageTaken,m.Dispels,m.Interrupts=4,8,6,5
local mage=npc(5239,'Gordunni Mage-Lord')
C_DamageMeter.GetAvailableCombatSessions=function() return {{sessionID=9}} end
local queried={}
C_DamageMeter.GetCombatSessionFromID=function(session,mode)
    assert(session==9)
    queried[mode]=true
    if mode==m.EnemyDamageTaken then return {combatSources={mage}} end
    if mode==m.DamageTaken or mode==m.AvoidableDamageTaken then return {combatSources={party}} end
    if mode==m.Absorbs then return {combatSources={mage,party}} end
    return {combatSources={}}
end
C_DamageMeter.GetCombatSessionSourceFromID=function(_,mode,guid,creatureID)
    if mode==m.DamageTaken then return {combatSpells={spell(123,mage.name,true,false)}} end
    if mode==m.AvoidableDamageTaken then
        return {combatSpells={spell(123,mage.name,true,false),spell(456,mage.name,true,false),spell(777,'Unidentified',true,false)}}
    end
    assert(mode==m.Absorbs and creatureID==5239 and guid==mage.sourceGUID)
    return {combatSpells={spell(789,'',false,false)}}
end
local recorded={}
local capture=ns.CreateBestiaryEncounterReader(function(npcID,spellID,name,session)
    assert(npcID==5239 and name==mage.name and session==9 and not recorded[spellID])
    recorded[spellID]=true
    return true
end)
capture:Scan()
assert(recorded[123] and recorded[456] and recorded[789] and not recorded[777] and not recorded[6742])
assert(capture.stats.candidates==3 and capture.stats.ambiguous==1)
assert(not queried[m.Dispels] and not queried[m.Interrupts])
C_DamageMeter.GetCombatSessionSourceFromID=nil
local identified
local rosterOnly=ns.CreateBestiaryEncounterReader(function() error('no spell details') end,
    function(id,name) identified=name;assert(id==5239);return true end)
rosterOnly:Scan()
assert(identified==mage.name and rosterOnly.stats.candidates==0)
''')
print('PASS: avoidable-damage attribution, enemy absorbs, cross-category deduplication and roster-only clients')
