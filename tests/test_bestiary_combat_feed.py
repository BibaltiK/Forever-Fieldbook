"""Forever's filtered feed and spell evidence through the real event and drawer paths."""
import unittest
from lua_files import lua_path

from kill_test_harness import ROOT
from test_auto_casts import cast_client
from test_bestiary_combat_log import load_log
from test_creature_identity import client as encounter_client
from test_fieldbook_backups import client as backup_client, reload_client
from test_loss_of_control import client as loc_client
from ui_test_harness import new_ui_client


def load_feed(lua):
    load_log(lua)
    lua.execute(lua_path('BestiaryCombatFeed.lua').read_text(encoding='utf-8'),
                'ForeverFieldbook', lua.globals().ns)
    lua.execute('''
        feed=ns.BestiaryCombatFeed
        Enum=Enum or {};Enum.CombatLogMessageOrder={Newest=5,Oldest=6}
        diskCalls=0
        function LoggingCombat() diskCalls=diskCalls+1 end
        function SetCVar(key) assert(key~='advancedCombatLogging') end
        C_CombatLog={AreFilteredEventsEnabled=function() return filtered end,
            SetFilteredEventsEnabled=function(v) filtered=v end,
            ApplyFilterSettings=function() error('the player owns the filter') end}
        filtered=false
        COMBATLOG={HookScript=function(_,event,fn)
            assert(event=='OnHide' and not onChatHide);onChatHide=fn
        end}
    ''')


class CombatFeedTests(unittest.TestCase):
    def test_broad_profile_is_explicit_and_keeps_existing_blizzard_filters(self):
        lua = cast_client()
        load_feed(lua)
        lua.execute('''
            function CopyTable(t)
                local copy={}
                for k,v in pairs(t) do copy[k]=type(v)=='table' and CopyTable(v) or v end
                return copy
            end
            local msbt={name='MSBT combat',settings={hideBuffs=true},filters={{eventList={SPELL_DAMAGE=true},sourceFlags={[1]=true}}}}
            Blizzard_CombatLog_Filter_Defaults={currentFilter=1,filters={msbt}}
            Blizzard_CombatLog_Filters=Blizzard_CombatLog_Filter_Defaults
            DEFAULT_COMBATLOG_FILTER_TEMPLATE={settings={hideBuffs=true,hideDebuffs=true},hasQuickButton=true,filters={}}
            function Blizzard_CombatLog_GenerateFullEventList()
                return {SPELL_DAMAGE=true,SPELL_CAST_SUCCESS=true,SPELL_AURA_APPLIED=true,SPELL_AURA_REFRESH=true}
            end
            function Blizzard_CombatLog_GenerateFullFlagList(v) return {[1]=v,[2]=v,[4]=v} end
            local selected=0
            function Blizzard_CombatLog_QuickButton_OnClick(i)
                Blizzard_CombatLog_Filters.currentFilter=i
                selected=selected+1
            end
            combat=false;COMBATLOG_FILTER_HOSTILE_UNITS=4
            fire('ADDON_LOADED','ForeverFieldbook');fire('PLAYER_LOGIN')
            assert(selected==0 and Blizzard_CombatLog_Filters.filters[1]==msbt)
            SlashCmdList.FOREVERFIELDBOOK('log all')
            local cfg=Blizzard_CombatLog_Filters
            local broad=cfg.filters[cfg.currentFilter]
            assert(cfg.currentFilter==2 and #cfg.filters==2 and broad.name=='Fieldbook All')
            assert(#Blizzard_CombatLog_Filter_Defaults.filters==1 and msbt.settings.hideBuffs and not msbt.filters[1].eventList.SPELL_AURA_APPLIED)
            assert(not broad.settings.hideBuffs and not broad.settings.hideDebuffs and DEFAULT_COMBATLOG_FILTER_TEMPLATE.settings.hideBuffs)
            assert(broad.filters[1].sourceFlags[4] and broad.filters[2].destFlags[4])
            assert(not broad.filters[1].destFlags and not broad.filters[2].sourceFlags)
            for _,branch in ipairs(broad.filters) do
                assert(branch.eventList.SPELL_CAST_SUCCESS and branch.eventList.SPELL_AURA_APPLIED and branch.eventList.SPELL_AURA_REFRESH)
            end
            SlashCmdList.FOREVERFIELDBOOK('log all');assert(#cfg.filters==2)
            Blizzard_CombatLog_QuickButton_OnClick(1)
            feed:Listen();onChatHide();feed:Update(4)
            assert(cfg.currentFilter==1 and diskCalls==0)
            C_ChatInfo={IsLoggingCombat=function() return true,false end}
            local lines={}
            feed:Report(function(s) lines[#lines+1]=s end)
            local report=table.concat(lines,' ')
            assert(report:find('MSBT combat',1,true) and report:find('Aura applications: off',1,true))
            assert(report:find('Hostile units selected as sources: off',1,true))
            assert(report:find('Combat log file: on',1,true) and report:find('Advanced Combat Logging: off',1,true))
            local watchName
            ns.SpellIDWindow={WatchBuff=function(_,name) watchName=name end}
            SlashCmdList.FOREVERFIELDBOOK('  WatchBuff   Bloodlust  ');assert(watchName=='Bloodlust')
            function InCombatLockdown() return true end
            SlashCmdList.FOREVERFIELDBOOK('log all');assert(cfg.currentFilter==1)
        ''')

    def test_background_feed_two_enemies_filter_replay_and_retention(self):
        lua = cast_client()
        load_feed(lua)
        lua.execute('''
            fire('ADDON_LOADED','ForeverFieldbook');fire('PLAYER_LOGIN')
            assert(filtered and onChatHide)
            filtered=false;onChatHide();assert(filtered)
            units.mouseover=spawn('b',false);units.mouseover.name='Other mob'
            units.mouseover.guid='Creature-0-1-2-3-43-b'
            units.targettarget=spawn('c',false);units.targettarget.name='Victim'
            units.targettarget.guid='Creature-0-1-2-3-44-c'
            fire('COMBAT_LOG_MESSAGE',secret,1,1,1,5)
            local e=assert(feed.entries[1]);assert(rawequal(e.message,secret))
            assert(e.targetID==42 and e.mouseoverID==43 and e.mouseover=='Other mob')
            units.target=units.mouseover;units.targettarget=nil
            fire('COMBAT_LOG_MESSAGE',secret,1,1,1,6)
            assert(feed.last==1 and e.targetID==42 and e.targettargetID==44 and e.targettarget=='Victim')
            assert(#ForeverFieldbookDB.combatLog==0)
            for i=1,260 do fire('COMBAT_LOG_MESSAGE','same line',1,1,1,5) end
            assert(feed.last==261 and feed.first==6 and not feed.entries[1] and feed.entries[261].targetID==43)
            ns.IsFieldbookSectionEnabled=function() return false end
            filtered=false;onChatHide();fire('COMBAT_LOG_MESSAGE','paused',1,1,1,5)
            assert(not filtered and feed.last==261 and diskCalls==0)
            publicTree(ForeverFieldbookDB)
        ''')

    def test_interrupted_spell_is_the_players_and_a_cancel_has_no_attacker(self):
        lua = cast_client()
        load_feed(lua)
        lua.execute('''
            fire('ADDON_LOADED','ForeverFieldbook')
            units.nameplate1=spawn('kicker',false);units.nameplate1.name='Interrupter'
            local guid='Creature-0-1-2-3-43-kicker';units.nameplate1.guid=guid
            function UnitTokenFromGUID(value) return value==guid and 'nameplate1' end
            C_Spell.GetSpellName=function(id) if id==116 then return 'Frostbolt' end end
            fire('UNIT_SPELLCAST_INTERRUPTED','player','unique',116,guid,70)
            fire('UNIT_SPELLCAST_CHANNEL_STOP','player','unique',116,guid,70)
            local row=ForeverFieldbookDB.combatLog[1]
            assert(row.kind=='interrupted' and row.spellID==116 and row.spellName=='Frostbolt')
            assert(row.creatureID==43 and row.creature=='Interrupter' and row.targetID==42)
            for _,event in ipairs({'UNIT_SPELLCAST_INTERRUPTED','UNIT_SPELLCAST_CHANNEL_STOP'}) do
                fire(event,'player','moved',116,nil,71)
                fire(event,'player','normal',116,'',72)
                fire(event,'player','normal2',116,'0000000000000000',73)
            end
            assert(#ForeverFieldbookDB.combatLog==1 and not journal.entries[43])
            assert(not journal.entries[42].abilities.Frostbolt)
            units.nameplate1.guid='Creature-0-1-2-3-44-switched'
            fire('UNIT_SPELLCAST_INTERRUPTED','player','different',116,guid,77)
            row=ForeverFieldbookDB.combatLog[2];assert(row and not row.creatureID and row.targetID==42)
            fire('UNIT_SPELLCAST_CHANNEL_STOP','player','opaque-stop',116,secret,78)
            assert(#ForeverFieldbookDB.combatLog==2)
        ''')

    def test_control_without_aura_has_its_own_native_tooltip_and_never_teaches_target(self):
        lua = loc_client()
        load_feed(lua)
        lua.execute('''
            fire('ADDON_LOADED','ForeverFieldbook')
            C_Spell.GetSpellName=function(id) if issecretvalue(id) then return secret end;return 'Snap Kick' end
            apply('SCHOOL_INTERRUPT',27620)
            assert(feed.last==1 and feed.entries[1].spellID==27620 and feed.entries[1].targetID==43)
            local rows=ForeverFieldbookDB.combatLog
            assert(#rows==1 and rows[1].spellID==27620 and rows[1].spellName=='Snap Kick')
            assert(rows[1].kind=='control' and not rows[1].creatureID and rows[1].targetID==43)
            fire('LOSS_OF_CONTROL_UPDATE','player');assert(feed.last==1)
            active={{spellID=secret,displayText=secret,lockoutSchool=secret}}
            fire('LOSS_OF_CONTROL_ADDED','player',1)
            local e=feed.entries[2];assert(rawequal(e.spellID,secret) and rawequal(e.spellName,secret))
            assert(#rows==1 and not ability(43,27620))
            local tooltip={SetSpellByID=function(_,id) assert(rawequal(id,secret));return true end}
            assert(ns.SetObservedSpellTooltip(tooltip,e.spellID,e.spellName));publicTree(ForeverFieldbookDB)
            active={{spellID=secret,displayText=secret,auraInstanceID=10}}
            fire('LOSS_OF_CONTROL_ADDED','player',1)
            assert(feed.entries[3].creatureID==42 and feed.entries[3].targetID==43)
            local guid=units.nameplate1.guid
            log:Record('Creature A',111,'Associated debuff','aura:player:10',guid,'debuff')
            log:Record('Creature A',27620,'Snap Kick','aura:player:10',guid,'control')
            log:Record('Creature A',27620,'Snap Kick','aura:player:10',guid,'control')
            assert(#rows==3 and rows[2].kind=='debuff' and rows[3].spellID==27620)
            auras[11]={auraInstanceID=11,sourceUnit='nameplate1'}
            active={{spellID=27620,locType='SCHOOL_INTERRUPT',displayText='Interrupted',lockoutSchool=16,auraInstanceID=11}}
            fire('LOSS_OF_CONTROL_ADDED','player',1)
            local verified=rows[4]
            assert(verified.kind=='control' and verified.creatureID==42 and verified.targetID==43)
            assert(verified.effect=='Interrupted' and verified.school==16 and feed.last==3)
        ''')

    def test_only_a_matching_player_aura_can_later_identify_an_unknown_source(self):
        lua = loc_client()
        load_feed(lua)
        lua.execute('''
            fire('ADDON_LOADED','ForeverFieldbook')
            C_Spell.GetSpellName=function() return 'Snap Kick' end
            active={{auraInstanceID=20,spellID=27620,lockoutSchool=16,locType='SCHOOL_INTERRUPT'}}
            fire('LOSS_OF_CONTROL_ADDED','player',1)
            local rows=ForeverFieldbookDB.combatLog
            local row=rows[1];assert(row and not row.creatureID and row.targetID==43)
            assert(row.school==16 and row.effect=='SCHOOL_INTERRUPT' and not ability(43,27620))
            units.target=nil
            auras[21]={auraInstanceID=21,sourceUnit='nameplate1'}
            fire('UNIT_AURA','player',{addedAuras={auras[21]}})
            assert(not row.creatureID and not ability(42,27620))
            auras[20]={auraInstanceID=20,sourceUnit='nameplate1'}
            fire('UNIT_AURA','player',{addedAuras={auras[20]}})
            assert(#rows==1 and row.creatureID==42 and row.targetID==43)
            assert(ability(42,27620) and not ability(43,27620))
            active[2]={auraInstanceID=20,spellID=8646,locType='STUN'}
            fire('LOSS_OF_CONTROL_ADDED','player',2)
            assert(#rows==2 and rows[2].spellID==8646 and ability(42,8646))
        ''')

    def test_ids_survive_missing_names_and_same_named_spells_stay_editable(self):
        lua = cast_client()
        load_feed(lua)
        lua.execute('''
            fire('ADDON_LOADED','ForeverFieldbook')
            got={};cache={[8646]='Snap Kick'}
            C_Spell.GetSpellName=function(id) return cache[id] end
            C_Spell.RequestLoadSpellData=function(id) got[id]=true end
            fire('UNIT_SPELLCAST_SUCCEEDED','target','a',8646,1)
            local original=entry().abilities['Snap Kick'];original.note='My stun note'
            fire('UNIT_SPELLCAST_SUCCEEDED','target','b',27620,2)
            assert(entry().abilities['Spell ID 27620'].spellID==27620 and got[27620])
            cache[27620]='Snap Kick';fire('SPELL_DATA_LOAD_RESULT',27620,true)
            local second=entry().abilities['Snap Kick (27620)']
            assert(second and second.spellID==27620 and not entry().abilities['Spell ID 27620'])
            assert(ForeverFieldbookDB.combatLog[2].spellName=='Snap Kick' and original.note=='My stun note')
            combat=false
            assert(journal:AddManual(42,'Snap Kick (27620)','Lockout','27620'))
            assert(entry().abilities['Snap Kick (27620)'].note=='Lockout' and original.note=='My stun note')
            fire('UNIT_SPELLCAST_SUCCEEDED','target','c',27620,3)
            assert(entry().abilities['Snap Kick']==original and #ForeverFieldbookDB.combatLog==3)
            publicTree(ForeverFieldbookDB)
        ''')

    def test_pending_name_recovery_preserves_player_notes_and_previous_observations(self):
        lua = cast_client()
        load_feed(lua)
        lua.execute('''
            fire('ADDON_LOADED','ForeverFieldbook');journal:SetAutoRecordAbilities(false)
            combat=false
            assert(journal:AddManual(42,'Snap Kick','Unlinked note from an earlier fight'))
            C_Spell.GetSpellName=function() end
            fire('UNIT_SPELLCAST_SUCCEEDED','target','pending',27620,7)
            local abilities=entry().abilities
            local spells=ForeverFieldbookDB.bestiary.creatures[42].spells
            assert(abilities['Spell ID 27620'].state=='pending' and spells[27620].name=='Spell ID 27620')
            function UnitCastingInfo(unit)
                if unit=='target' then return 'Snap Kick',nil,nil,nil,nil,nil,nil,nil,27620,7 end
            end
            tick()
            assert(abilities['Snap Kick (27620)'].spellID==27620 and abilities['Snap Kick (27620)'].state=='pending')
            assert(not abilities['Spell ID 27620'] and spells[27620].name=='Snap Kick')
            C_Spell.GetSpellName=function(id) if id==27620 then return 'Snap Kick' end end
            assert(journal:ResolveAbility(42,'Snap Kick (27620)') and abilities['Snap Kick (27620)'].state=='confirmed')
            assert(not abilities['Snap Kick'].spellID and abilities['Snap Kick'].note=='Unlinked note from an earlier fight')
            UnitCastingInfo=nil
            fire('UNIT_SPELLCAST_SUCCEEDED','target','basic',99,8)
            assert(abilities['Spell ID 99'] and spells[99])
            C_Spell.GetSpellName=function(id) if id==99 then return 'Attack' end end
            fire('SPELL_DATA_LOAD_RESULT',99,true)
            assert(not spells[99] and not abilities['Spell ID 99'] and not abilities.Attack)
        ''')

    def test_post_fight_meter_uses_each_retained_session_only_once(self):
        lua = encounter_client()
        load_feed(lua)
        lua.execute('''
            fire('ADDON_LOADED','ForeverFieldbook');scan();assert(#ForeverFieldbookDB.combatLog==0)
            units.target=spawn('actor',false);units.target.name=creatureName
            units.target.guid='Creature-0-1-2-3-'..creatureID..'-actor'
            fire('PLAYER_TARGET_CHANGED')
            C_DamageMeter.GetAvailableCombatSessions=function() return {{sessionID=4},{sessionID=5}} end
            scan();scan()
            local rows=ForeverFieldbookDB.combatLog
            assert(#rows==2 and rows[1].sessionID~=rows[2].sessionID)
            for _,row in ipairs(rows) do
                assert(row.kind=='encounter' and row.creatureID==creatureID and row.spellID==spellID and not row.target)
            end
            assert(journal.entries[creatureID].abilities['Bottle of Poison'].origin=='Encounter summary')
            fire('DAMAGE_METER_RESET')
            C_DamageMeter.GetAvailableCombatSessions=function() return {{sessionID=4}} end
            scan();assert(#rows==3)
        ''')

    def test_death_recap_requires_a_fresh_fight_and_exact_visible_source(self):
        lua = cast_client()
        load_feed(lua)
        lua.execute('''
            local guid=units.target.guid
            local recap={{event='SPELL_DAMAGE',sourceGUID=guid,spellId=8646,spellName='Snap Kick'}}
            local link='old'
            C_DeathRecap={GetRecapLink=function() return link end,GetRecapEvents=function() return recap end}
            local callbacks={}
            C_Timer={After=function(_,fn) callbacks[#callbacks+1]=fn end}
            fire('ADDON_LOADED','ForeverFieldbook')
            fire('PLAYER_DEAD');assert(#ForeverFieldbookDB.combatLog==0)
            units.mouseover=units.target;units.target=spawn('other',false);units.target.guid='Creature-0-1-2-3-43-o'
            recap[2]={event='SPELL_DAMAGE',sourceGUID=guid,spellId=2,hideCaster=secret}
            recap[3]={event='SPELL_DAMAGE',sourceGUID='Player-1-2',spellId=3}
            recap[4]={event='SPELL_DAMAGE',sourceGUID='Creature-0-1-2-3-44-other',spellId=4}
            recap[5]={event='SWING_DAMAGE',sourceGUID=guid,spellId=5}
            link='new';for _,cb in ipairs(callbacks) do cb() end
            local rows=ForeverFieldbookDB.combatLog
            assert(#rows==1 and rows[1].kind=='recap' and rows[1].creatureID==42 and rows[1].spellID==8646)
            assert(not rows[1].target and journal.entries[42].abilities['Snap Kick'].origin=='Death recap damage')
            fire('PLAYER_DEAD');assert(#rows==1)
        ''')

    def test_reload_preserves_public_spells_and_meter_receipts_only(self):
        lua = backup_client(account=True)
        lua.execute('''
            function date() return '2026-12-02 12:10:00' end
            local log,feed=ns.BestiaryCombatLog,ns.BestiaryCombatFeed
            Enum.CombatLogMessageOrder={Newest=1,Oldest=2}
            feed:Message('WRAPPED_SESSION_ONLY',1,1,1,1)
            log:Record('Mob',secret,'Kick',nil,'Creature-0-1-2-3-42-a','cast')
            log:Encounter('Mob',42,8646,9);log:Encounter('Mob',42,8646,9)
            C_LossOfControl={GetActiveLossOfControlDataCount=function() return 1 end,
                GetActiveLossOfControlData=function() return {spellID=27620,lockoutSchool=16,displayText='Interrupted'} end}
            mainEvent(main,'LOSS_OF_CONTROL_ADDED','player',1)
            assert(#ForeverFieldbookDB.combatLog==3 and feed.last==2)
            assert(not disk(ForeverFieldbookDB):find('WRAPPED_SESSION_ONLY',1,true))
        ''')
        fresh = reload_client(lua)
        fresh.execute('''
            function date() return '2026-12-02 12:11:00' end
            local rows=ForeverFieldbookDB.combatLog
            assert(ns.BestiaryCombatFeed.last==0 and rows[1].spellIDRestricted and not rows[1].spellID)
            assert(rows[2].kind=='encounter' and not rows[2].targetID and rows[2].spellID==8646)
            assert(rows[3].kind=='control' and rows[3].spellID==27620 and not rows[3].creatureID)
            assert(rows[3].school==16 and rows[3].effect=='Interrupted')
            ns.BestiaryCombatLog:Encounter('Mob',42,8646,9);assert(#rows==3)
            ns.BestiaryCombatLog:Encounter('Mob',42,8646,10);assert(#rows==4)
        ''')

    def test_drawer_uses_native_spell_tooltips_and_shows_full_line_and_target_after_pull(self):
        lua = new_ui_client(['Scrollbars.lua', 'BestiaryJournal.lua', 'ActionButtons.lua',
                             'FieldbookShell.lua', 'BestiaryPages.lua', 'BestiaryBook.lua'])
        load_feed(lua)
        lua.execute('''
            StaticPopupDialogs={}
            local popupKey
            function StaticPopup_Show(key) popupKey=key end
            local db={};log:Initialize(db)
            journal=ns.CreateBestiaryJournal(db,function() return 42 end)
            book=ns.CreateBestiaryBook(journal);book:OpenAtUnit('target')
            local section=ForeverFieldbookBestiarySection
            log:Record('Mob',nil,'Snap Kick',nil,'Creature-0-1-2-3-42-a','cast')
            local wrapped='|Kblizzard-line|k'
            feed:Message(wrapped,1,1,1,5)
            npcID=43
            local function control(label)
                for _,o in ipairs(objects) do if o.text==label and o.kind=='Button' and o:IsShown() then return o end end
            end
            local function click(b) b.scripts.OnClick(b) end
            click(section.combatLogButton)
            local args,lines,details={},{},{}
            GameTooltip={SetOwner=function(self,current) self.owner=current end,IsOwned=function(self,o) return self.owner==o end,
                Hide=function(self) self.owner=nil end,Show=function() end,
                SetSpellByID=function(_,value) args[#args+1]=value;return true end,
                SetText=function() end,AddLine=function(_,line) lines[#lines+1]=line end,
                AddDoubleLine=function(_,label,value) details[label]=value end}
            local function hovered(field)
                for _,o in ipairs(objects) do
                    if o.fieldLabel==field and o:IsVisible() and o.entry then o.scripts.OnEnter(o);return o end
                end
                error('missing hover control '..field)
            end
            local observedSpell=hovered('Spell name')
            assert(args[1]=='Snap Kick' and lines[1]:find('Name match only',1,true))
            assert(db.combatLog[1].spellID==nil and details['Selected target (NPC 42)']=='Creature 42')
            click(observedSpell)
            assert(section.manualName:GetText()=='Snap Kick' and section.spellLink:GetText()=='')
            assert(not journal.entries[42].abilities['Snap Kick'],'reviewing does not confirm or invent an ID')
            section.manualNote:SetText('My draft')
            click(observedSpell);assert(section.manualNote:GetText()=='My draft')
            click(control('Live feed'))
            local body=hovered('Combat message')
            assert(body.sentence:GetText()==wrapped and lines[#lines]==wrapped and #args==1)
            assert(details['Selected target (NPC 42)']=='Creature 42' and #db.combatLog==1)
            local link
            GameTooltip.SetHyperlink=function(_,value) link=value end
            body.scripts.OnHyperlinkEnter(body,secret);assert(not link)
            body.scripts.OnHyperlinkEnter(body,'spell:27620');assert(link=='spell:27620' and not db.combatLog[1].spellID)
            assert(details['Linked spell ID']==27620)
            local function clickLink(value) body.scripts.OnHyperlinkClick(body,value,nil,'LeftButton') end
            clickLink(secret);clickLink('item:6742');clickLink('spell:6742bad');assert(#db.combatLog==1)
            clickLink('spell:27620:0:SPELL_INTERRUPT');clickLink('spell:27620')
            local linked=db.combatLog[2]
            assert(#db.combatLog==2 and linked.kind=='link' and linked.spellID==27620 and not linked.creatureID)
            assert(linked.targetID==42 and linked.time==body.entry.time and not journal.entries[42].abilities['Snap Kick'])
            clickLink('spell:6742:0:SPELL_DISPEL')
            assert(#db.combatLog==3 and db.combatLog[3].kind=='link' and db.combatLog[3].spellID==6742)
            body.sentence.SetFormattedText=function(self,format,...) self:SetText(string.format(format,...)) end
            C_Spell={GetSpellName=function() return 'Snap Kick' end}
            function GetSchoolString(mask) assert(mask==16);return 'Frost' end
            feed:PlayerControl({spellID=27620,displayText='Interrupted',lockoutSchool=16})
            section.combatLog.scripts.OnUpdate(section.combatLog,0.2)
            body=hovered('Combat message')
            assert(body.sentence:GetText():find('Snap Kick  (ID 27620)',1,true))
            assert(args[2]==27620 and details['Locked school']=='Frost')
            click(control('Saved spells'))
            log:Record('Mob',secret,secret,nil,'Creature-0-1-2-3-42-a','cast')
            section.combatLog.scripts.OnUpdate(section.combatLog,0.2)
            hovered('Spell ID');assert(rawequal(args[3],secret) and db.combatLog[4].spellIDRestricted)
            click(control('Clear'));StaticPopupDialogs[popupKey].OnAccept()
            assert(#db.combatLog==0)
            click(control('Live feed'))
            for _,o in ipairs(objects) do
                if o.fieldLabel=='Combat message' and o:IsVisible() and o.entry and o.entry.kind=='message' then body=o;break end
            end
            clickLink('spell:6742');assert(#db.combatLog==1 and db.combatLog[1].spellID==6742)
        ''')


if __name__ == '__main__':
    unittest.main()
