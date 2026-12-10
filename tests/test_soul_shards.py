"""Exercise warlock casts, item-instance attribution and logout using the addon event path."""
import unittest
from lua_files import lua_path
from kill_test_harness import ROOT, new_client


def client(saved="", player_class="WARLOCK"):
    lua = new_client(tracking=True, initialize=False)
    lua.globals().playerClass = player_class
    lua.execute("""
        local makeFrame = CreateFrame
        function CreateFrame(...)
            local frame = makeFrame(...)
            frame.RegisterUnitEvent = frame.RegisterEvent
            return frame
        end
        function UnitClass() return playerClass, playerClass end
        function UnitIsPlayer(unit) return unit == 'player' end
        function UnitClassification(unit) return units[unit] and units[unit].rank or 'normal' end
        function UnitChannelInfo() return channelName end
        function GetCursorInfo() return cursor end
        function InCombatLockdown() return false end
        function time() return 1800000000 end
        units.player = {level=60}
        NUM_BAG_SLOTS, bags = 1, {[0]={'old'}, [1]={}}
        C_Container = {
            GetContainerNumSlots=function() return 4 end,
            GetContainerItemID=function(b,s) return bags[b][s] and 6265 end
        }
        ItemLocation = {CreateFromBagAndSlot=function(_,b,s) return {bag=b,slot=s} end}
        C_Item = {
            GetItemGUID=function(loc) return bags[loc.bag][loc.slot] end,
            GetItemQualityColor=function(q) return q,0,0 end
        }
        C_Spell = {GetSpellName=function(id) return id==1120 and 'Drain Soul' or 'Other' end}
        Enum = {TooltipDataType={Item=1,Unit=2},SpellBookSpellBank={Player=0}}
        learnedRanks = {[1120]=true}
        C_SpellBook = {IsSpellKnown=function(id, bank)
            assert(bank==Enum.SpellBookSpellBank.Player)
            return learnedRanks[id] or false
        end}
        callbacks = {}
        TooltipDataProcessor = {AddTooltipPostCall=function(kind,fn) callbacks[kind]=fn end}
        GameTooltip = {
            IsForbidden=function() return false end,
            GetProcessingTooltipInfo=function() return tooltipInfo end
        }
        GameTooltipTextLeft1 = {
            SetText=function(self,v) self.title=v end,
            SetTextColor=function(self,r) self.quality=r end
        }
        function hover(b,s)
            tooltipInfo = {getterName='GetBagItem',getterArgs={b,s}}
            GameTooltipTextLeft1.title=nil
            callbacks[1](GameTooltip,{id=6265})
            return GameTooltipTextLeft1.title,GameTooltipTextLeft1.quality
        end
        button = {
            GetBagID=function() return 1 end, GetID=function() return 1 end,
            IsForbidden=function() return false end,
            CreateTexture=function() return {
                SetTexture=function() end, SetBlendMode=function() end, SetPoint=function() end,
                SetVertexColor=function(self,r) self.quality=r end,
                Show=function(self) self.shown=true end, Hide=function(self) self.shown=false end
            } end
        }
        container = {IsShown=function() return true end, HookScript=function() end,
            EnumerateValidItems=function() return ipairs({button}) end}
        function ContainerFrameUtil_EnumerateContainerFrames() return ipairs({container}) end
        function drain(cast)
            fire('UNIT_SPELLCAST_SENT','player',UnitName('target'),cast,8289)
            fire('UNIT_SPELLCAST_CHANNEL_START','player',cast,8289)
        end
        function boss()
            units.target=spawn('one',false)
            units.target.name,units.target.level,units.target.rank='Onyxia',-1,'worldboss'
            fire('PLAYER_TARGET_CHANGED')
        end
        function serialize(v)
            if type(v)=='string' then return string.format('%q',v) end
            if type(v)~='table' then return tostring(v) end
            local out={}
            for k,x in pairs(v) do out[#out+1]='['..serialize(k)..']='..serialize(x) end
            return '{'..table.concat(out,',')..'}'
        end
    """)
    for file in ["BestiaryBackups.lua", "SoulShards.lua"]:
        lua.execute(lua_path(file).read_text(encoding="utf-8"), "ForeverFieldbook", lua.globals().ns)
    lua.execute(saved)
    lua.execute("fire('ADDON_LOADED','ForeverFieldbook'); fire('PLAYER_ENTERING_WORLD')")
    return lua


class SoulShardTests(unittest.TestCase):
    def test_capture_and_reload(self):
        lua = client()
        lua.execute("""
            boss(); drain('boss')
            units.target=nil; fire('PLAYER_TARGET_CHANGED')
            fire('UNIT_SPELLCAST_CHANNEL_STOP','player','boss',8289)
            bags[1][1],bags[0][2]='first','bonus'
            fire('BAG_UPDATE_DELAYED'); fire('BAG_UPDATE_DELAYED')
            local e=ForeverFieldbookAccountDB.bestiary.entries[42]
            assert(e.soulCaptures==1 and e.soulQuality==5 and e.kills==0)
            assert(ForeverFieldbookDB.soulShards.bonus.name=='Onyxia' and not ForeverFieldbookDB.soulShards.old)
            assert(hover(1,1)=="Onyxia's Soul" and button.fieldbookSoulBorder.quality==5)
            bags[1][1],bags[0][3]=nil,'first'; fire('BAG_UPDATE_DELAYED')
            assert(not button.fieldbookSoulBorder.shown and not hover(0,1))
            boss(); drain('another'); bags[1][1]='second'; fire('PLAYER_LOGOUT')
            assert(e.soulCaptures==2 and ForeverFieldbookDB.soulShards.second.quality==5)
            assert(not ForeverFieldbookAccountDB.soulShards)
        """)
        saved = "\n".join(
            f"{key}=" + lua.eval(f"serialize({key})")
            for key in ["ForeverFieldbookDB", "ForeverFieldbookAccountDB", "bags"]
        )
        reloaded = client(saved)
        reloaded.execute("""
            fire('BAG_UPDATE_DELAYED')
            assert(ForeverFieldbookAccountDB.bestiary.entries[42].soulCaptures==2)
            assert(hover(0,3)=="Onyxia's Soul" and GameTooltipTextLeft1.quality==5)
            assert(button.fieldbookSoulBorder.shown and not hover(0,1))
            SlashCmdList.AZEROTHFIELDBOOK('wipe'); SlashCmdList.AZEROTHFIELDBOOK('wipe confirm')
            assert(not ForeverFieldbookAccountDB.bestiary.entries[42] and ForeverFieldbookDB.soulShards.first.name=='Onyxia')
        """)

    def test_ambiguous_or_unsuccessful_gains(self):
        lua = client()
        lua.execute("""
            boss(); drain('cancel'); fire('UNIT_SPELLCAST_CHANNEL_STOP','player','cancel',8289)
            clock=4; bags[0][2]='late'; fire('BAG_UPDATE_DELAYED')
            drain('bank'); fire('BANKFRAME_OPENED'); bags[1][1]='withdrawal'
            fire('BANKFRAME_CLOSED'); fire('BAG_UPDATE_DELAYED')
            drain('refund'); fire('UNIT_PET','player'); bags[1][2]='refund'; fire('BAG_UPDATE_DELAYED')
            bags[0][3]=secret; drain('partial'); bags[0][3]='old-hidden'; fire('BAG_UPDATE_DELAYED')
            assert(not ForeverFieldbookDB.soulShards and not ForeverFieldbookAccountDB.bestiary.entries[42].soulCaptures)
        """)

    def test_cast_target_and_quality(self):
        lua = client("ForeverFieldbookDB={version=1,accountWideTracking=false}")
        lua.execute("""
            boss()
            local victim=spawn('two',false)
            victim.guid,victim.name,victim.rank='Creature-0-1-2-3-73-2','Wyrmguard','elite'
            units.mouseover=victim
            fire('UNIT_SPELLCAST_SENT','player','Wyrmguard','macro',1120)
            units.mouseover=nil
            channelName='Drain Soul'
            fire('UNIT_SPELLCAST_CHANNEL_START','player','macro',secret)
            bags[0][2]='elite'; fire('BAG_UPDATE_DELAYED')
            local e=ForeverFieldbookDB.bestiary.entries[73]
            assert(e.soulCaptures==1 and e.soulQuality==2 and e.name=='Wyrmguard')
            assert(not ForeverFieldbookDB.bestiary.entries[42].soulCaptures)
            assert(hover(0,2)=="Wyrmguard's Soul")
        """)

    def test_other_classes(self):
        lua = client(player_class="MAGE")
        lua.execute("boss(); drain('cast'); bags[1][1]='unrelated'; fire('BAG_UPDATE_DELAYED')")
        self.assertIsNone(lua.eval("ForeverFieldbookDB.soulShards"))
        self.assertIsNone(lua.eval("callbacks[1]"))

    def test_spellbook_visibility(self):
        capture_journal = """
            local initialize = ns.InitializeSoulShards
            ns.InitializeSoulShards = function(db, journal, ...)
                activeJournal = journal
                initialize(db, journal, ...)
            end
        """
        lua = client(capture_journal + "learnedRanks={}")
        lua.execute("""
            assert(not activeJournal.knowsDrainSoul)
            for _, id in ipairs({1120, 8288, 8289, 11675}) do
                local revision = activeJournal.revision
                learnedRanks = {[id]=true}; fire('SPELLS_CHANGED')
                assert(activeJournal.knowsDrainSoul and activeJournal.revision > revision)
                learnedRanks = {}; fire('SPELLS_CHANGED')
                assert(not activeJournal.knowsDrainSoul)
            end
        """)
        mage = client(capture_journal, player_class="MAGE")
        mage.execute("fire('SPELLS_CHANGED'); assert(not activeJournal.knowsDrainSoul)")

    def test_baganator_reused_button_and_capture_time_quality(self):
        lua = client()
        lua.execute("""
            local live=setmetatable({BGRUpdateQuests=function() end,IsVisible=function() return true end},
                {__index=button})
            function hooksecurefunc(owner,method,fn) owner.afterUpdate=fn end
            Baganator={API={Skins={RegisterListener=function() end,
                GetAllFrames=function() return {{region=live,regionType='ItemButton'}} end}}}
            fire('PLAYER_REGEN_ENABLED')
            beginKill('common'); units.target.level=59; drain('first')
            bags[1][1]='common'; fire('BAG_UPDATE_DELAYED')
            assert(live.fieldbookSoulBorder.quality==1)
            fire('UNIT_SPELLCAST_CHANNEL_STOP','player','first',8289)
            clock=5; units.target.level=56; drain('second')
            bags[1][2],bags[1][1]='common','grey'; fire('BAG_UPDATE_DELAYED')
            assert(live.fieldbookSoulBorder.quality==0)
            assert(ForeverFieldbookDB.soulShards.common.quality==1)
            bags[1][1]=nil; live:afterUpdate(); assert(not live.fieldbookSoulBorder.shown)
        """)

    def test_restricted_target_resolves_after_combat(self):
        lua = client()
        lua.execute("""
            local victim=spawn('hidden',false)
            victim.name,victim.guid,victim.rank,victim.level=secret,secret,'worldboss',-1
            units.target=victim; fire('PLAYER_TARGET_CHANGED')
            drain('hidden'); bags[1][1]='captured'
            fire('UNIT_SPELLCAST_CHANNEL_STOP','player','hidden',8289)
            assert(not ForeverFieldbookDB.soulShards)
            clock=8
            victim.name,victim.guid='Onyxia','Creature-0-1-2-3-42-one'
            bags[1][2]='unrelated'; fire('PLAYER_REGEN_ENABLED')
            assert(hover(1,1)=="Onyxia's Soul" and GameTooltipTextLeft1.quality==5)
            assert(not hover(1,2) and ForeverFieldbookAccountDB.bestiary.entries[42].soulCaptures==1)
        """)

    def test_header_backup_and_account_merge(self):
        from test_zone_colours import client as book_client
        lua = book_client()
        lua.execute("""
            book:Refresh(); assert(section.killCount:GetText()=='Kills: 1')
            j.knowsDrainSoul=true; book:Refresh()
            assert(section.killCount:GetText()=='Kills: 1')
            e.soulCaptures=0; book:Refresh()
            assert(section.killCount:GetText()=='Kills: 1')
            e.soulCaptures=1; book:Refresh()
            assert(section.killCount:GetText()=='Kills: 1   Souls: 1')
            e.soulCaptures,e.soulQuality=3,5; book:Refresh()
            assert(section.killCount:GetText()=='Kills: 1   Souls: 3')
            j.knowsDrainSoul=false; book:Refresh()
            assert(section.killCount:GetText()=='Kills: 1' and e.soulCaptures==3)
            local backup=assert(j:CreateBackup())
            local restored=assert(ns.BestiaryBackups.Decode(assert(ns.BestiaryBackups.Encode(backup))))
            assert(restored.bestiary.entries[42].soulCaptures==3 and restored.bestiary.entries[42].soulQuality==5)
            settings.accountWideTracking=true
            local account=ns.InitializeTracking(settings)
            local other={accountWideTracking=true,bestiary={entries={[42]={
                id=42,name=e.name,soulCaptures=2,soulQuality=1
            }}}}
            ns.InitializeTracking(other); ns.InitializeTracking(other)
            local merged=account.bestiary.entries[42]
            assert(merged.soulCaptures==5 and merged.soulQuality==5)
        """)


if __name__ == "__main__":
    unittest.main()
