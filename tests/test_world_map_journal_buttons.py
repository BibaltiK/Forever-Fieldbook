"""Viewed-zone navigation, placement among foreign map controls and the saved switch."""
import unittest
from lua_files import lua_path

import test_locations as locations


class WorldMapJournalButtonTests(unittest.TestCase):
    def setUp(self):
        self.lua = locations.LocationsWindowTests().client(book=True)
        for module in ('SectionVisibility.lua', 'WorldMapJournalButtons.lua'):
            self.lua.execute(lua_path(module).read_text(encoding='utf-8'),
                             'ForeverFieldbook', self.lua.globals().ns)
        self.lua.execute('''
            ForeverFieldbookDB=db
            shell=ns.CreateBestiaryBook(j):GetShell()
            shell:RegisterSection('merchants',{title='Merchant’s Ledger',icon='coin',build=function() end,
                getFilteredZone=function() return merchantZone end,
                onOpen=function(context) merchantZone=context and context.zone end})
            GameTooltip={SetOwner=function(self,b) self.owner=b end,
                IsOwned=function(self,b) return self.owner==b end,
                Hide=function(self) self.owner=nil end,Show=function() end,
                SetText=function() end,AddLine=function(self,s) self.line=s end}
            function hooksecurefunc(frame,key,post)
                local original=frame[key]
                frame[key]=function(...) original(...);post(...) end
            end
            function HideUIPanel(frame) frame:Hide() end
            ns.InitializeWorldMapJournalButtons(j,shell)
            assert(not ForeverFieldbookWorldMapBestiaryButton)
            map=CreateFrame('Frame',nil,UIParent)
            view=CreateFrame('Frame',nil,map); map.ScrollContainer=view
            function view:GetRect() return 100,100,400,300 end
            local canvas=CreateFrame('Frame',nil,view)
            function map:GetCanvas() return canvas end
            function canvas:GetChildren() error('Map pins must not be scanned') end
            local maps={[1]={name='Continent',mapType=2},[2]={name='Test zone',mapType=3},
                [3]={name='Unknown zone',mapType=3},[4]={name='Cave',mapType=5,parentMapID=2}}
            function C_Map.GetMapInfo(id) return maps[id] end
            viewed=2
            function map:GetMapID() return viewed end
            function map:OnMapChanged() end
            function browse(id) viewed=id;map:Show();map.scripts.OnShow(map);map:OnMapChanged() end
            WorldMapFrame=map
            for _,f in ipairs(objects) do
                if f.scripts.OnEvent then f.scripts.OnEvent(f,'ADDON_LOADED','Blizzard_WorldMap') end
            end
            icon=assert(ForeverFieldbookWorldMapBestiaryButton)
            coin=assert(ForeverFieldbookWorldMapMerchantButton)
        ''')

    def test_browsed_zone_replaces_filters_and_unrecorded_zone_stays_empty(self):
        self.lua.execute('''
            local other=j:Ensure(43,false,'Other creature');other.locations.Elsewhere=true
            shell:ShowSection('bestiary',{creatureID=43})
            local b=ForeverFieldbookBestiarySection
            b.search:SetText('Other');b.review.scripts.OnClick()
            browse(4);icon.scripts.OnEnter(icon)
            assert(GameTooltip.line:find('Test zone',1,true))
            icon.scripts.OnClick()
            assert(map:IsShown() and shell.active=='bestiary')
            eq(b.search:GetText(),'');eq(b.rows[1].id,42);eq(b.rows[2].id,nil)
            assert(not b.review.afbSelected and b.detail:IsShown())
            browse(3);icon.scripts.OnClick()
            eq(b.rows[1].id,nil);assert(not b.detail:IsShown())
            assert(b.empty:GetText():find('Unknown zone',1,true))
            shell:ShowSection('bestiary');eq(b.rows[1].id,nil)
            b.locationFrame:Refresh()
            local found=false
            for _,row in ipairs(b.locationFrame.rows) do
                if row.value=='Unknown zone' then found=row:GetChecked() end
            end
            assert(found and not e.locations['Unknown zone'])
            b.listFilterButton.scripts.OnClick(b.listFilterButton,'RightButton')
            assert(b.rows[1].id and b.rows[2].id)
            browse(1);assert(not icon:IsShown());browse(999);assert(not icon:IsShown())
        ''')

    def test_same_zone_toggles_and_different_journal_or_zone_opens(self):
        self.lua.execute('''
            local frame
            for _,button in ipairs({icon,coin}) do
                browse(2);button.scripts.OnClick()
                frame=shell:GetFrame();assert(frame:IsShown())
                browse(3);button.scripts.OnClick();assert(frame:IsShown())
                button.scripts.OnEnter(button);assert(GameTooltip.line:find('Already showing Unknown zone',1,true))
                button.scripts.OnClick();assert(not frame:IsShown() and map:IsShown())
                button.scripts.OnClick();assert(frame:IsShown())
                shell:Hide()
            end
            browse(2);icon.scripts.OnClick();coin.scripts.OnClick()
            assert(frame:IsShown() and shell.active=='merchants' and merchantZone=='Test zone')
            icon.scripts.OnClick();assert(frame:IsShown() and shell.active=='bestiary')
            local b=ForeverFieldbookBestiarySection
            b.listFilterButton.ResetFilters()
            icon.scripts.OnClick();assert(frame:IsShown() and b.locationsButton:GetText()=='Locations (1)')
            browse(4);icon.scripts.OnClick();assert(not frame:IsShown(),'Child map uses the same zone filter')
            j:SetCloseMapOnJournalOpen(true);coin.scripts.OnClick()
            assert(frame:IsShown() and not map:IsShown())
            browse(2);coin.scripts.OnClick();assert(not frame:IsShown() and map:IsShown())
        ''')

    def test_reflows_around_scaled_and_late_controls_and_yields_a_full_edge(self):
        self.lua.execute('''
            local first=CreateFrame('Button',nil,map)
            function first:GetRect() return 100,368,32,32 end
            local second=CreateFrame('Button',nil,view);second:SetScale(2)
            function second:GetRect() return 50,168,16,16 end
            local function tick()
                for _,f in ipairs(objects) do
                    if f.parent==view and f:IsVisible() and f.scripts.OnUpdate then f.scripts.OnUpdate(f,0.5) end
                end
            end
            tick();eq(icon.point[5],-68);eq(coin.point[5],-102)
            second:Hide();tick();eq(icon.point[5],-36)
            function first:GetRect() return 100,100,32,300 end
            tick();assert(not icon:IsShown() and not coin:IsShown())
            function first:GetRect() return 100,100,32,260 end
            tick();assert(icon:IsShown() and not coin:IsShown())
            first:Hide();tick();assert(icon:IsShown() and coin:IsShown());eq(icon.point[5],-4);eq(coin.point[5],-38)
            assert(not first.point and not second.point)
        ''')

    def test_shortcuts_stay_put_when_another_button_follows_the_lowest(self):
        self.lua.execute('''
            local follower=CreateFrame('Button',nil,view)
            follower:SetSize(27,27)
            function follower:GetRect()
                local _,anchor=self:GetPoint()
                return 108,400-anchor.lastTop-30-3-27,27,27
            end
            for _,settings in ipairs({{true,true},{true,false},{false,true}}) do
                follower:Hide()
                j:SetWorldMapBestiaryButton(settings[1])
                j:SetWorldMapMerchantButton(settings[2])
                local lowest=settings[2] and coin or icon
                follower:SetPoint('TOP',lowest,'BOTTOM',2,-3)
                follower:Show()
                for i=1,4 do
                    for _,f in ipairs(objects) do
                        if f.parent==view and f:IsVisible() and f.scripts.OnUpdate then
                            f.scripts.OnUpdate(f,0.5)
                        end
                    end
                    if settings[1] then eq(icon.lastTop,4) end
                    eq(lowest.lastTop,settings[1] and settings[2] and 38 or 4)
                end
            end
        ''')

    def test_general_appearance_option_and_section_visibility(self):
        self.lua.execute('''
            shell:ShowSection('bestiary');shell:TogglePage('options')
            local o=shell.sections.bestiary.pages.options
            local toggle=o.showWorldMapBestiaryButton
            o.scripts.OnShow(o)
            assert(o.activeTab=='General' and toggle:IsShown() and toggle:GetChecked())
            eq(toggle.point[5],o.showMinimapButton.point[5])
            toggle:SetChecked(false);toggle.scripts.OnClick(toggle)
            assert(db.showWorldMapBestiaryButton==false and not icon:IsShown())
            browse(2);assert(not icon:IsShown())
            o.tabs.Journals.scripts.OnClick();assert(not toggle:IsShown())
            o.tabs.General.scripts.OnClick();toggle:SetChecked(true);toggle.scripts.OnClick(toggle)
            assert(icon:IsShown())
            shell:SetSectionEnabled('bestiary',false);assert(not icon:IsShown())
            shell:SetSectionEnabled('bestiary',true);assert(icon:IsShown())
        ''')

    def test_merchant_zone_and_independent_switches(self):
        self.lua.execute('''
            browse(4);coin.scripts.OnEnter(coin)
            assert(GameTooltip.line:find('merchants and services recorded in Test zone',1,true))
            coin.scripts.OnClick()
            assert(shell.active=='merchants' and merchantZone=='Test zone' and map:IsShown())
            browse(1);assert(not coin:IsShown());browse(3);assert(coin:IsShown())
            shell:ShowSection('bestiary');shell:TogglePage('options')
            local o=shell.sections.bestiary.pages.options
            o.scripts.OnShow(o)
            local toggle=o.showWorldMapMerchantButton
            assert(o.activeTab=='General' and toggle:IsShown() and toggle:GetChecked())
            toggle:SetChecked(false);toggle.scripts.OnClick(toggle)
            assert(db.showWorldMapMerchantButton==false and not coin:IsShown() and icon:IsShown())
            toggle:SetChecked(true);toggle.scripts.OnClick(toggle)
            shell:SetSectionEnabled('merchants',false);assert(not coin:IsShown() and icon:IsShown())
            shell:SetSectionEnabled('merchants',true);assert(coin:IsShown())
            j:SetWorldMapBestiaryButton(false);assert(not icon:IsShown());eq(coin.point[5],-4)
        ''')


    def test_close_map_preference_applies_to_both_successful_shortcuts(self):
        self.lua.execute('''
            shell:ShowSection('bestiary');shell:TogglePage('options')
            local o=shell.sections.bestiary.pages.options
            local toggle=o.closeMapOnJournalOpen
            o.scripts.OnShow(o)
            assert(o.activeTab=='General' and toggle:IsShown() and not toggle:GetChecked())
            toggle:SetChecked(true);toggle.scripts.OnClick(toggle)
            assert(db.closeMapOnJournalOpen==true and map:IsShown())
            o.scripts.OnShow(o);assert(toggle:GetChecked())
            for _,button in ipairs({icon,coin}) do
                browse(3);button.scripts.OnClick();assert(not map:IsShown())
            end
            browse(1);icon.scripts.OnClick();assert(map:IsShown())
            toggle:SetChecked(false);toggle.scripts.OnClick(toggle)
            for _,button in ipairs({icon,coin}) do
                browse(2);button.scripts.OnClick();assert(map:IsShown() and map:GetMapID()==2)
            end
        ''')


if __name__ == '__main__':
    unittest.main()
