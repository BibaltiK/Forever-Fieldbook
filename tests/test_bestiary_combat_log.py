"""Persistent observations, session-only restricted fields and drawer controls."""
import unittest
from lua_files import lua_path

from kill_test_harness import ROOT
from test_auto_casts import cast_client
from test_fieldbook_backups import client as backup_client, reload_client
from test_loss_of_control import client as loc_client
from ui_test_harness import new_ui_client


def load_log(lua):
    lua.execute(lua_path('BestiaryCombatLog.lua').read_text(encoding='utf-8'),
                'ForeverFieldbook', lua.globals().ns)
    lua.execute('''
        function date(format) return format == '%Y-%m-%d %H:%M:%S' and '2026-12-01 12:00:01' or 'today' end
        log = ns.BestiaryCombatLog
        captured, unique = {}, {}
        local record = log.Record
        function log:Record(...)
            local row = record(self, ...)
            if row and not unique[row] then
                unique[row] = true
                captured[#captured+1] = row
            end
            return row
        end
    ''')


class CombatLogTests(unittest.TestCase):
    def test_player_debuffs_survive_reload_and_only_credit_a_verified_caster(self):
        lua = backup_client()
        lua.execute('''
            combat = true
            function date() return '2026-12-08 12:00:00' end
            local target = 42
            local source = 'Creature-0-1-2-3-43-spider'
            function UnitGUID(unit)
                if unit == 'target' then return 'Creature-0-1-2-3-' .. target .. '-one' end
                if unit == 'nameplate1' then return source end
            end
            function UnitName(unit)
                if unit == 'target' then return 'Target ' .. target end
                if unit == 'nameplate1' then return 'Forest Spider' end
            end
            function UnitPlayerControlled(unit) return unit == 'player' end
            local poison = {name='Poison', spellId=secret, sourceUnit=secret, auraInstanceID=20}
            local curse = {name='Curse', spellId=222, auraInstanceID=21}
            local auras = {poison, curse}
            C_UnitAuras = {GetAuraDataByIndex=function(unit, i, filter)
                if unit == 'player' and filter == 'HARMFUL' then return auras[i] end
            end}
            ForeverFieldbookDB.displaySpellIDWindow = false
            ns.SpellIDWindow:ApplySettings()
            local rows = ForeverFieldbookDB.combatLog
            assert(#rows == 2 and rows[1].spellIDRestricted and not rows[1].creatureID)
            assert(rows[2].kind == 'debuff' and rows[2].spellID == 222 and not rows[2].creature)
            target = 44
            poison.sourceUnit, poison.spellId = 'nameplate1', 744
            ns.SpellIDWindow:ApplySettings()
            ns.SpellIDWindow:ApplySettings()
            assert(#rows == 2 and rows[1].creatureID == 43 and rows[1].targetID == 42)
            assert(rows[1].spellID == 744 and not rows[1].spellIDRestricted)
            -- A new application after the old one fades is a new observation.
            poison.auraInstanceID = 22
            poison.sourceUnit = 'player'
            ns.SpellIDWindow:ApplySettings()
            assert(#rows == 3 and rows[3].spellID == 744 and not rows[3].creatureID)
        ''')
        fresh = reload_client(lua)
        fresh.execute('''
            local rows = ForeverFieldbookDB.combatLog
            assert(#rows == 3 and rows[1].creature == 'Forest Spider' and rows[1].spellName == 'Poison')
            assert(rows[1].spellID == 744 and rows[1].target == 'Target 42')
            assert(rows[2].spellName == 'Curse' and rows[2].spellID == 222 and not rows[2].creatureID)
            assert(rows[3].kind == 'debuff' and rows[3].targetID == 44 and not rows[3].creature)
        ''')

    def test_hidden_caster_buff_saves_the_recipient_and_id_across_reload(self):
        lua = backup_client()
        lua.execute('''
            combat = true
            function date() return '2026-12-07 12:34:56' end
            function UnitExists(unit) return unit == 'target' end
            function UnitGUID(unit) if unit == 'target' then return 'Creature-0-1-2-3-5239-aaa' end end
            function UnitName(unit) if unit == 'target' then return 'Gordunni Mage-Lord' end end
            local buff = {sourceUnit=secret, spellId=6742, name='Bloodlust', auraInstanceID=17}
            C_UnitAuras = {GetAuraDataByIndex=function(unit, index, filter)
                if unit == 'target' and filter == 'HELPFUL' and index == 1 then return buff end
            end}
            ForeverFieldbookDB.displaySpellIDWindow = false
            ns.SpellIDWindow:ApplySettings()
            ns.SpellIDWindow:ApplySettings()
            assert(#ForeverFieldbookDB.combatLog == 1, 'one observation of the buff recipient')
        ''')
        fresh = reload_client(lua)
        fresh.execute('''
            local rows = ForeverFieldbookDB.combatLog
            local row = assert(rows[1])
            assert(#rows == 1 and row.kind == 'buff' and row.spellID == 6742 and row.spellName == 'Bloodlust')
            assert(row.creatureID == 5239 and row.creature == 'Gordunni Mage-Lord' and not row.caster)
            local creature = ForeverFieldbookDB.bestiary.entries[5239]
            assert(not (creature and creature.abilities.Bloodlust), 'observing the buff does not teach a cast')
            SlashCmdList.AZEROTHFIELDBOOK('')
            local section = ForeverFieldbookBestiarySection
            section.combatLogButton.scripts.OnClick()
            local panel = section.combatLog:GetChildren()
            local visible = {}
            for _, object in ipairs(objects) do
                if object.parent == panel and object.kind == 'FontString' and object:IsVisible() then
                    visible[object:GetText()] = true
                end
            end
            assert(visible['12:34:56  Buff on'] and visible['Gordunni Mage-Lord'] and visible.Bloodlust and visible['6742'])
        ''')

    def test_watch_command_saves_the_returned_buff_when_only_named_lookup_works(self):
        lua = backup_client()
        lua.execute('''
            combat=true
            local exists,guid,name=UnitExists,UnitGUID,UnitName
            function UnitExists(unit) return unit=='target' or exists(unit) end
            function UnitGUID(unit) if unit=='target' then return 'Creature-0-1-2-3-5239-bbb' end return guid(unit) end
            function UnitName(unit) if unit=='target' then return 'Gordunni Mage-Lord' end return name(unit) end
            function date() return '2026-12-07 13:00:00' end
            local buff
            C_UnitAuras={
                GetAuraDataByIndex=function() error('unavailable') end,
                GetAuraDataBySpellName=function(unit,name,filter)
                    assert(unit=='target' and name=='Bloodlust' and filter=='HELPFUL')
                    return buff
                end,
            }
            ForeverFieldbookDB.displaySpellIDWindow=false
            ns.SpellIDWindow:ApplySettings()
            SlashCmdList.AZEROTHFIELDBOOK('watchbuff Bloodlust')
            assert(#ForeverFieldbookDB.combatLog==0)
            buff={sourceUnit=secret,spellId=70042,name='Bloodlust',auraInstanceID=18}
            ns.SpellIDWindow:ApplySettings()
            assert(#ForeverFieldbookDB.combatLog==1)
            local capture=assert(B.Decode(assert(B.Capture())))
            assert(B.CanRestore(capture) and capture.stores.ForeverFieldbookDB.combatLog[1].spellID==70042)
        ''')
        fresh = reload_client(lua)
        fresh.execute('''
            local row=ForeverFieldbookDB.combatLog[1]
            assert(row.kind=='buff' and row.creature=='Gordunni Mage-Lord' and row.creatureID==5239)
            assert(row.spellID==70042 and row.spellName=='Bloodlust' and not row.caster)
        ''')

    def test_serialized_rows_load_in_a_fresh_client_and_whole_backup(self):
        lua = backup_client(account=True)
        lua.execute('''
            function date() return '2026-12-01 23:59:58' end
            ns.BestiaryCombatLog:Record('Webspinner',secret,'Web',nil,'Creature-0-1-2-3-43-one')
            local saved=assert(B.Decode(assert(B.Capture())))
            assert(B.CanRestore(saved))
            local row=saved.stores.ForeverFieldbookDB.combatLog[1]
            assert(row.spellIDRestricted and row.spellID==nil and row.spellName=='Web')
            assert(not saved.stores.ForeverFieldbookAccountDB.combatLog)
            row.spellID={}
            assert(not B.CanRestore(saved))
        ''')
        fresh = reload_client(lua)
        fresh.execute('''
            local row=ForeverFieldbookDB.combatLog[1]
            assert(row.time=='2026-12-01 23:59:58' and row.creature=='Webspinner' and row.creatureID==43)
            assert(row.spellID==nil and row.spellIDRestricted and row.spellName=='Web')
            function date() return '2026-12-02 00:00:01' end
            ns.BestiaryCombatLog:Record('Webspinner',22,'Bite')
            assert(#ForeverFieldbookDB.combatLog==2 and ForeverFieldbookDB.combatLog[2].spellID==22)
        ''')

    def test_repeated_casts_enrichment_and_storage(self):
        lua = cast_client()
        load_log(lua)
        lua.execute('''
            fire('ADDON_LOADED','ForeverFieldbook')
            local guid = UnitGUID('target')
            local function castID(id, bar)
                fire('UNIT_SPELLCAST_SUCCEEDED', 'target', 'cast-guid', id, bar)
            end
            castID(secret, 100)
            local first = captured[1]
            assert(first.spellIDRestricted and first.spellID==nil and first.time=='2026-12-01 12:00:01' and first.creatureID==42)
            assert(ForeverFieldbookDB.combatLog[1]==first)
            publicTree(ForeverFieldbookDB)
            log:Cast('Target', 12544, 'Frost Armor', guid, log:CastToken(guid,100))
            assert(#captured==1 and first.spellID==12544 and first.spellName=='Frost Armor')
            assert(not first.spellIDRestricted)
            for bar=101,120 do castID(12544,bar) end
            assert(#captured==21 and captured[21].creature==units.target.name)
            castID(12544,120);assert(#captured==21)
            assert(entry().abilities['Frost Armor'] and captured[1]==first)
            publicTree(ForeverFieldbookDB)
            journal:ResetDatabase()
            assert(#ForeverFieldbookDB.combatLog==21)
            log:Initialize({})
            log:Record('Another character',42,'Cast')
            log:Initialize(ForeverFieldbookDB)
            castID(12544,120)
            assert(#ForeverFieldbookDB.combatLog==22)
        ''')

    def test_control_effect_uses_verified_source_and_joins_debuff_instance(self):
        lua = loc_client()
        load_log(lua)
        lua.execute('''
            apply(nil,nil,10)
            assert(#captured==1 and captured[1].creature=='Creature A' and captured[1].creatureID==42)
            assert(captured[1].spellID==12345 and captured[1].spellName=='Disarming Smash')
            apply(nil,nil,10)
            log:Record('Creature A',12345,'Disarming Smash','aura:player:10')
            assert(#captured==1)
        ''')

    def test_creature_click_uses_the_displayed_rows_npc_id(self):
        lua = new_ui_client(['Scrollbars.lua', 'BestiaryJournal.lua', 'ActionButtons.lua',
                             'FieldbookShell.lua', 'BestiaryPages.lua', 'BestiaryBook.lua'])
        load_log(lua)
        lua.execute('''
            journal=ns.CreateBestiaryJournal({},function() return 42 end)
            book=ns.CreateBestiaryBook(journal);book:OpenAtUnit('target')
            local section=ForeverFieldbookBestiarySection
            local view=section.combatLog
            for id=43,44 do
                journal:Ensure(id,false,'Forest Spider')
                assert(journal:AddManual(id,'Bite '..id,''))
            end
            local guid='Creature-0-1-2-3-'
            log:Record('Forest Spider',7,'Bite',nil,guid..'43-aaa')
            log:Record('Forest Spider',7,'Bite',nil,guid..'44-bbb')
            local function button(label,id)
                for _,b in ipairs(objects) do
                    if b:IsShown() and b.kind=='Button' and (label and b.text==label or id and b.creatureID==id) then return b end
                end
            end
            button('Combat Log').scripts.OnClick()
            local first=assert(button(nil,44))
            first.scripts.OnClick(first)
            assert(section.abilities[1].name=='Bite 44')
            log:Record('Forest Spider',7,'Bite',nil,guid..'43-ccc')
            view.scripts.OnUpdate(view,0.2)
            assert(first.creatureID==43,'a reused row points to its current observation')
            first.scripts.OnClick(first)
            assert(section.abilities[1].name=='Bite 43')
            journal:DeleteEntry(44)
            local stale=assert(button(nil,44))
            stale.scripts.OnClick(stale)
            assert(section.abilities[1].name=='Bite 43' and not journal.entries[44])
            view.scripts.OnUpdate(view,0.1)
            assert(not button(nil,44))
            local unknown=log:Record('Forest Spider',7,'Bite','unknown',secret)
            assert(not unknown.creatureID)
            assert(log:Record('Forest Spider',7,'Bite','unknown',guid..'43-ccc')==unknown and unknown.creatureID==43)
        ''')

    def test_drawer_animation_paging_and_hidden_capture(self):
        lua = new_ui_client(['SectionVisibility.lua', 'Scrollbars.lua', 'BestiaryJournal.lua', 'ActionButtons.lua',
                             'FieldbookShell.lua', 'BestiaryPages.lua', 'BestiaryBook.lua'])
        load_log(lua)
        lua.execute('''
            ForeverFieldbookDB={}
            log:Initialize(ForeverFieldbookDB)
            StaticPopupDialogs={}
            function StaticPopup_Show(key) popup=key end
            function StaticPopup_Hide(key) if popup==key then popup=nil end end
            journal=ns.CreateBestiaryJournal(ForeverFieldbookDB,function() return 42 end)
            book=ns.CreateBestiaryBook(journal)
            local shell=book:GetShell()
            shell:ShowSection('bestiary')
            local home=ForeverFieldbookBestiarySection
            local homeRow,homeButton=home.abilityEditorToggle,home.combatLogButton
            assert(home.empty:IsVisible() and homeButton:IsVisible() and not homeRow:IsVisible())
            assert(homeButton.point[1]=='LEFT' and homeButton.point[2]==homeRow and homeButton.point[3]=='RIGHT')
            local homeRowWidth,homeRowY=homeRow:GetWidth(),homeRow.point[3]
            homeButton.scripts.OnClick();assert(home.combatLog:IsVisible())
            homeButton.scripts.OnClick();home.combatLog.scripts.OnUpdate(home.combatLog,0.2)
            book:OpenAtUnit('target')
            local root=shell:GetFrame()
            local ids={'gathering','atlas','annals','merchants','treasure','angling','lore'}
            for _,id in ipairs(ids) do shell:RegisterSection(id,{title=id,build=function() end}) end
            local section=ForeverFieldbookBestiarySection
            local view=section.combatLog
            local function find(parent, label)
                for _,object in ipairs(objects) do
                    if object.parent==parent and object:IsShown() and (not label or object.text==label) then return object end
                end
            end
            local toggle=find(section,'Combat Log')
            local panel=find(view)
            local resolve,confirm=section.resolveButton,section.confirmAbilityButton
            assert(confirm:GetText()=='Confirm')
            -- The host does not propagate ancestor visibility to child scripts.
            section.abilityEditor.scripts.OnShow(section.abilityEditor)
            assert(resolve.point[3]==confirm.point[3] and toggle.point[2]==confirm and toggle.point[3]=='RIGHT')
            assert(resolve.point[2]+resolve:GetWidth()<confirm.point[2])
            assert(toggle.point[4]==8 and toggle:GetHeight()==confirm:GetHeight())
            assert(view.point[1]=='BOTTOMLEFT' and view.point[2]==root and view.point[3]=='BOTTOMRIGHT')
            local bottomInset=view.point[5]
            assert(bottomInset==4)
            local function click(b) b.scripts.OnClick(b) end
            local function step(seconds) view.scripts.OnUpdate(view,seconds) end
            assert(not view:IsShown())
            click(toggle);step(0.09)
            assert(panel.point[4]<0 and panel.point[4]>-panel:GetWidth())
            assert(view:GetHeight()+bottomInset==root:GetHeight()-40-root.navigation:GetHeight()-4)
            click(toggle);step(0.2);assert(not view:IsShown())
            for i=1,19 do log:Record('Creature '..i,i,'Spell '..i) end
            click(toggle);step(0.2)
            assert(view:IsShown() and panel.point[4]==0 and find(panel,'Spell 19'))
            click(find(panel,'Older'));assert(find(panel,'Spell 16') and not find(panel,'Spell 13'))
            log:Record('Creature 20',20,'Spell 20');step(0.1)
            assert(find(panel,'Spell 16') and not find(panel,'Spell 20'))
            shell:SetSectionEnabled('lore',false)
            -- The widget host does not dispatch native size or visibility scripts.
            root.navigation.scripts.OnSizeChanged(root.navigation)
            assert(view:GetHeight()+bottomInset==root:GetHeight()-40-root.navigation:GetHeight()-4)
            assert(find(panel,'Spell 13') and not find(panel,'Spell 12'))
            for i=1,#ids-1 do shell:SetSectionEnabled(ids[i],false) end
            root.navigation.scripts.OnHide(root.navigation)
            assert(not root.navigation:IsShown() and panel:GetHeight()+bottomInset==root:GetHeight() and find(panel,'Spell 1'))
            for _,id in ipairs(ids) do shell:SetSectionEnabled(id,true) end
            root.navigation.scripts.OnShow(root.navigation)
            assert(find(panel,'Spell 16') and not find(panel,'Spell 13'))
            click(panel.closeButton);step(0.2);assert(not view:IsShown())
            for _,o in ipairs(objects) do
                if o.parent==panel and o.kind=='FontString' then
                    o.SetFormattedText=function(self,format,value)
                        assert(format=='* %s' and rawequal(value,secret))
                        self:SetText('* native display')
                    end
                end
            end
            log:Record(secret,secret,secret,'cast:restricted')
            click(toggle);step(0.2)
            assert(find(panel,'* native display') and #ForeverFieldbookDB.combatLog==21)
            local saved=ForeverFieldbookDB.combatLog[21]
            assert(saved.creatureRestricted and saved.spellIDRestricted and saved.spellNameRestricted)
            assert(not saved.creature and not saved.spellID and not saved.spellName)
            assert(find(panel,'Spell 20'))
            local owner
            GameTooltip={SetOwner=function(_,control) owner=control end, SetText=function(_,s) tooltipTitle=s end,
                AddLine=function(_,s) tooltipText=s end,Show=function() end,Hide=function() owner=nil end,
                IsOwned=function(_,control) return owner==control end}
            local hover
            for _,o in ipairs(objects) do
                if o.fieldLabel=='Spell ID' and o.restricted and o:IsShown() then hover=o;break end
            end
            hover.scripts.OnEnter(hover)
            assert(tooltipTitle=='Spell ID restricted' and tooltipText:find('WoW restricted',1,true))
            log:Initialize(ForeverFieldbookDB);step(0.1)
            assert(hover.restricted and find(panel,'Restricted') and find(panel,'Spell 20'))
            assert(not find(panel,'* native display'))
            local divider=section.abilityEditorToggle
            local fullWidth=divider:GetWidth()
            click(divider)
            assert(not section.abilityEditor:IsShown() and divider.caption:GetText()=='Show ability editor')
            assert(view:IsShown() and toggle:IsVisible() and toggle.point[2]==divider)
            assert(toggle.point[1]=='LEFT' and toggle.point[3]=='RIGHT' and toggle.point[5]==0)
            assert(divider:GetWidth()+toggle.point[4]+toggle:GetWidth()==fullWidth)
            assert(divider.caption.point[1]=='TOPRIGHT' and divider.caption.point[2]==divider)
            local collapsedWidth,collapsedY=divider:GetWidth(),divider.point[3]
            assert(collapsedWidth==homeRowWidth and collapsedY==homeRowY)
            click(toggle);step(0.2);click(toggle);step(0.2);assert(view:IsVisible())
            assert(not section.abilityEditor:IsShown())
            click(divider);assert(divider:GetWidth()==fullWidth and toggle.point[2]==confirm)
            journal:SetEntryConfirmed(42,true);book:Refresh()
            assert(not divider:IsShown() and toggle:IsVisible() and toggle.point[2]==divider)
            assert(toggle.point[1]=='LEFT' and toggle.point[3]=='RIGHT' and toggle.point[4]==8 and toggle.point[5]==0)
            assert(divider:GetWidth()==collapsedWidth and divider.point[3]==collapsedY)
            local clear=find(panel,'Clear')
            click(clear);assert(popup and #ForeverFieldbookDB.combatLog==21)
            StaticPopup_Hide(popup);assert(#ForeverFieldbookDB.combatLog==21)
            log:Record('Mage',9,'Frost','cast:next')
            click(clear);StaticPopupDialogs[popup].OnAccept()
            assert(#ForeverFieldbookDB.combatLog==0 and find(panel,'No abilities recorded.') and not clear:IsEnabled())
            log:Record('Mage',9,'Frost','cast:next');assert(#ForeverFieldbookDB.combatLog==0)
            log:Record('Mage',9,'Frost','cast:new');step(0.1)
            assert(#ForeverFieldbookDB.combatLog==1 and clear:IsEnabled() and find(panel,'Frost'))
        ''')


if __name__ == '__main__':
    unittest.main(verbosity=2)
