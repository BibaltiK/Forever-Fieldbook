"""A rendered Chronicle hint, a real click, and a reader with no source ID."""
import unittest

from test_lore_items import catalogue_ids, item_client


def click_client():
    lua = item_client()
    lua.execute('''
        openerGUID=nil;itemClass=15;enumItem=0;enumObject=4
        Enum.TooltipDataType={Item=enumItem,Object=enumObject,Unit=2}
        WorldFrame={};UIParent={}
        bagButton={GetBagID=function() return 0 end,GetID=function() return 7 end}
        customButton={IsObjectType=function(_,kind) return kind=='Button' end}
        function GetMouseFoci() return {focus or WorldFrame} end
        function IsModifierKeyDown() return modified end
        function GetLocale() return 'frFR' end
        GameTooltip={GetName=function() return 'GameTooltip' end,IsShown=function() return shown end,
            GetOwner=function() return owner end,GetTooltipData=function() return tooltipData end,
            GetPrimaryTooltipInfo=function() return {getterName=getter,getterArgs={0,7}} end,
            NumLines=function() return 1 end,AddLine=function(_,text) hint=plain(text) end}
        C_TooltipInfo={GetWorldCursor=function() return worldData end}
        TooltipDataProcessor={AddTooltipPostCall=function() end}
        t=ns.CreateLoreTracking(j,settings)
        t.tooltips=ns.CreateLoreTooltips(j,settings)
        function showSource(kind,id,name,button)
            shown=true;hint=nil;book.title='A different reader heading';book.page=0
            tooltipData={type=kind,id=id,lines={{leftText=name}}}
            if kind==enumItem then
                itemID=id;itemName=name;owner=button or bagButton;focus=owner
                getter=owner==bagButton and 'GetBagItem' or 'GetHyperlink';worldData=nil
            else owner=UIParent;focus=WorldFrame;getter='GetWorldCursor';worldData=tooltipData end
            t.tooltips:Append(GameTooltip,tooltipData)
        end
        function click() t:Event('GLOBAL_MOUSE_DOWN','RightButton') end
        function dismiss() shown=false;worldData=nil;tooltipData=nil;owner=nil end
        function assertSaved(sourceID,name)
            for _,e in pairs(j.entries) do
                if e.identity==sourceID and e.title==name and e.pages[1] then
                    assert(e.pages[1].raw==book.pages[1] and e.pages[1].personallyViewed)
                    return e
                end
            end
            error('Missing page for '..sourceID..' '..name..' — '..t:GetStatus())
        end
    ''')
    return lua


class ClickedSourceTests(unittest.TestCase):
    def test_pariahs_instructions_is_listed_on_hover_and_filled_after_reload(self):
        lua = click_client()
        lua.execute("""
            function GetLocale() return 'enUS' end
            local title="The Pariah's Instructions"
            local recorded,discoveries=0,0
            local function listen()
                j.onRecorded=function(e) assert(next(e.pages));recorded=recorded+1 end
                ns.RecordFieldbookDiscovery=function() discoveries=discoveries+1 end
            end
            listen();showSource(enumItem,17781,title)
            local e=assert(writing());local id,reference=e.id,e.reference
            assert(e.title==title and e.identity=='item:17781' and #j:List()==1)
            assert(j:WritingSummary(e).status=='unread' and not e.firstEncounter and #e.locations==0)
            local revision,serial=j.revision,j.db.serial
            showSource(enumItem,17781,title);assert(hint=='[AFB] Chronicle: Unread')
            assert(j.revision==revision and j.db.serial==serial and recorded==0 and discoveries==0)
            assert(j:Update(id,{title='My directions',notes='Return to Maraudon',revisit=true}))
            j=ns.CreateLoreJournal(saved);t=ns.CreateLoreTracking(j,settings)
            t.tooltips=ns.CreateLoreTooltips(j,settings);listen()
            showSource(enumItem,17781,title);assert(hint=='[AFB] Chronicle: Unread')
            click();dismiss();book.title='Reader heading';book.pages={'Opening instructions','Final instructions'}
            function ItemTextHasNextPage() return book.page==1 end
            begin();step(.3);e=assert(j:Get(id))
            assert(e.reference==reference and e.title=='My directions' and e.notes=='Return to Maraudon' and e.revisit)
            assert(e.sourceTitle==book.title and e.pages[1].raw==book.pages[1] and e.pages[1].personallyViewed)
            assert(t.tooltips:Status(title,17781,'item')=='[AFB] Chronicle: Missing pages (2)')
            book.page=2;t:Event('ITEM_TEXT_READY');step(.3);close()
            showSource(enumItem,17781,title);assert(not hint and #j:List()==1)
            click();dismiss();book.title='Reader heading';begin();step(.3);close()
            assert(recorded==1 and discoveries==1 and #j:List()==1)
            j=ns.CreateLoreJournal(saved);assert(j:WritingSummary(j:Get(id)).complete)
        """)

    def test_verified_heading_only_reread_reuses_the_sighted_item(self):
        lua = click_client()
        lua.execute("""
            function GetLocale() return 'enUS' end
            local title="The Pariah's Instructions"
            showSource(enumItem,17781,title);dismiss();local id=writing().id
            book.title=title;book.pages={'First','Second'}
            function ItemTextHasNextPage() return book.page==1 end
            begin();step(.3);book.page=2;t:Event('ITEM_TEXT_READY');step(.3);close()
            assert(#j:List()==1 and j:WritingSummary(j:Get(id)).complete)
            assert(j:Get(id).pages[2].raw=='Second')
        """)

    def test_empty_ready_for_a_known_writing_waits_for_the_words(self):
        for replacement in (False, True):
            with self.subTest(replacement=replacement):
                lua = click_client()
                lua.globals().replacement = replacement
                lua.execute("""
                    local title="The Pariah's Instructions"
                    function ItemTextFrame:IsEventRegistered() return not replacement end
                    showSource(enumItem,17781,title);local listed=writing()
                    click();dismiss();book.pages={''}
                    begin(0);step(4);assert(not next(listed.pages) and not listed.firstEncounter);close()
                    showSource(enumItem,17781,title);assert(hint=='[AFB] Chronicle: Unread')
                    click();dismiss();book.pages={'<HTML><BODY><IMG src="parchment"/></BODY></HTML>'}
                    begin(0);step(1);assert(not next(listed.pages))
                    book.pages[1]='The instructions have loaded';step(.6)
                    assert(#j:List()==1 and listed.pages[1].raw==book.pages[1] and j:WritingSummary(listed).complete)
                """)

    def test_item_quest_panel_fills_the_unread_listing(self):
        lua = click_client()
        lua.execute('''
            showSource(enumItem,17781,'Instructions');local e=writing()
            click();dismiss();function GetQuestText() return 'Quest panel instructions' end
            function UnitName() return nil end
            function GetTitleText() return 'Panel heading' end
            t:Event('QUEST_DETAIL');step(.3)
            assert(#j:List()==1 and e.pages[1].raw=='Quest panel instructions')
            assert(e.sourceKind=='object-dialogue' and e.sourceTitle=='Panel heading')
        ''')

    def test_unread_click_to_single_page_with_an_unrelated_heading(self):
        for kind, source_id, button in [('item', 3899, 'bagButton'), ('item', 3899, 'customButton'),
                                         ('gameobject', 177199, 'nil')]:
            with self.subTest(kind=kind, button=button):
                lua = click_client()
                lua.execute(f'''
                    local name='Nom du texte';local kind={'enumItem' if kind=='item' else 'enumObject'}
                    showSource(kind,{source_id},name,{button})
                    assert(hint=='[AFB] Chronicle: Unread')
                    local listed=writing()
                    if kind==enumItem then assert(listed and pageCount(listed)==0) else assert(not listed) end
                    step(12);click();dismiss();C_Item.GetItemInfo=nil
                    assert(writing()==listed);begin(0);step(1)
                    local e=assertSaved('{kind}:{source_id}',name)
                    assert((not listed or e.id==listed.id) and #j:List()==1)
                    assert(e.sourceTitle==book.title and j:WritingSummary(e).complete)
                    close();j=ns.CreateLoreJournal(saved)
                    assert(j:Get(e.id).pages[1].raw==book.pages[1])
                    assert(not ns.CreateLoreTooltips(j,settings):Status(name,{source_id},'{kind}'))
                ''')

    def test_click_lasts_for_one_reader_including_its_later_pages(self):
        lua = click_client()
        lua.execute('''
            showSource(enumObject,177199,'Plaque');click();dismiss()
            book.pages={'Page one','Page two'}
            function ItemTextHasNextPage() return book.page==1 end
            begin();step(15);book.page=2;t:Event('ITEM_TEXT_BEGIN');t:Event('ITEM_TEXT_READY');step(1)
            local e=assertSaved('gameobject:177199','Plaque')
            assert(e.pages[2].raw=='Page two' and j:WritingSummary(e).complete)
            close();book.title='A different source';begin(0);step(4)
            assert(#j:List({kind='writing'})==1)
        ''')

    def test_gurubashi_click_tracks_the_missing_pages_across_reopens(self):
        lua = click_client()
        lua.execute('''
            local name=ns.Lore.ReadableItemTitle(3899)
            book.pages={};for i=1,11 do book.pages[i]='Displayed page '..i end
            function ItemTextHasNextPage() return book.page<#book.pages end
            local function openVolume(page,expected)
                showSource(enumItem,3899,name);assert(hint=='[AFB] Chronicle: '..expected)
                click();dismiss();book.title='Stone of the Tides';begin(page);step(.3)
            end
            openVolume(1,'Unread');local e=assertSaved('item:3899',name);close()
            openVolume(2,'Missing pages (2)')
            for i=3,11 do book.page=i;t:Event('ITEM_TEXT_READY');step(.3) end
            close();j=ns.CreateLoreJournal(saved);e=assert(j:Get(e.id))
            assert(#j:List({kind='writing'})==1 and j:WritingSummary(e).complete)
            for i=1,11 do assert(e.pages[i].raw==book.pages[i] and e.pages[i].personallyViewed) end
            assert(not ns.CreateLoreTooltips(j,settings):Status(name,3899,'item'))
        ''')

    def test_each_catalogued_tooltip_opens_an_anonymous_single_page(self):
        lua = click_client()
        lua.globals().ids = lua.table_from(catalogue_ids())
        lua.execute('''
            C_Item.GetItemInfo=nil
            local function check(kind,id,title,button)
                if not title then return end
                local name='Localized '..id
                showSource(kind,id,name,button)
                assert(hint=='[AFB] Chronicle: Unread',title)
                click();dismiss();begin(0);step(.3)
                local source=kind==enumItem and 'item' or 'gameobject'
                local e=assertSaved(source..':'..id,name)
                assert(j:WritingSummary(e).complete and not t.tooltips:Status(name,id,source),title)
                close();assert(j:Delete(e.id))
            end
            for _,id in ipairs(ids) do
                check(enumItem,id,ns.Lore.ReadableItemTitle(id),customButton)
                check(enumObject,id,ns.Lore.ReadableObjectTitle(id))
            end
        ''')

    def test_world_tooltip_without_an_id_keeps_the_source_and_reader_names(self):
        lua = click_client()
        lua.execute('''
            function GetLocale() return 'enUS' end
            for _,name in ipairs({'The Guardians of Tirisfal','Aegwynn and the Dragon Hunt'}) do
                showSource(enumObject,nil,name);assert(hint=='[AFB] Chronicle: Unread')
                click();dismiss();begin(0);step(.4);close()
                local e=assert(j:List({query=name})[1])
                assert(e.title==name and e.identity=='' and e.pages[1].sourceTitle==book.title)
                assert(j:Update(e.id,{title='My copy'}))
                assert(not t.tooltips:Status(name,nil,'gameobject'))
            end
            j=ns.CreateLoreJournal(saved)
            assert(#j:List({query=book.title})==2)
            assert(not ns.CreateLoreTooltips(j,settings):Status('The Guardians of Tirisfal',nil,'gameobject'))
        ''')

    def test_contradictory_native_source_wins_even_with_the_same_name(self):
        lua = click_client()
        lua.execute('''
            showSource(enumItem,10839,'Crystallized Note');click();dismiss()
            itemID=10840;openerGUID='Item-0-OTHER'
            begin(0);step(.4)
            assertSaved('item:10840','Crystallized Note')
            assert(t.tooltips:Status('Crystallized Note',10839,'item')=='[AFB] Chronicle: Unread')
        ''')

    def test_visible_source_survives_id_loss_at_mouse_down(self):
        for kind, source_id, button, lost in [
                ('item', 3899, 'bagButton', 'itemID=nil;tooltipData.id=nil'),
                ('gameobject', 177199, 'nil', 'worldData=nil;tooltipData.id=nil')]:
            with self.subTest(kind=kind):
                lua = click_client()
                lua.execute(f'''
                    showSource({'enumItem' if kind=='item' else 'enumObject'},{source_id},'Livre',{button})
                    assert(hint);{lost};click();dismiss();begin(0);step(.4)
                    assertSaved('{kind}:{source_id}','Livre')
                ''')

    def test_current_bag_slot_wins_over_a_stale_tooltip(self):
        lua = click_client()
        lua.execute('''
            showSource(enumItem,3899,'Stale item name')
            itemID=10840;itemName='New item name';click();dismiss();begin(0);step(.4)
            assertSaved('item:10840','New item name')
        ''')

    def test_native_bag_use_can_identify_the_hinted_item_before_or_after_ready(self):
        for opening in ["use();dismiss();begin(0)", "begin(0);use();dismiss()"]:
            with self.subTest(opening=opening):
                lua = click_client()
                lua.execute('''
                    showSource(enumItem,3899,'Livre',customButton)
                    function use() nativeHooks.UseContainerItem(0,7) end
                ''' + opening + '''
                    step(.4);local e=assertSaved('item:3899','Livre')
                    assert(j:WritingSummary(e).complete)
                    close();begin(0);step(4);assert(#j:List({kind='writing'})==1)
                ''')

    def test_an_immediately_closed_reader_preserves_only_a_delivered_page(self):
        lua = click_client()
        lua.execute('''
            showSource(enumItem,3899,'Livre',customButton);click();dismiss()
            t:Event('ITEM_TEXT_BEGIN');close();step(1);assert(pageCount(writing())==0)
            showSource(enumItem,3899,'Livre',customButton);click();dismiss()
            begin(0);book.pages={};close();step(1)
            local e=assert(writing(),t:GetStatus())
            assert(e.identity=='item:3899' and e.pages[1].raw=='Synthetic quest letter text')
            assert(e.pages[1].personallyViewed and not t.tooltips:Status('Livre',3899,'item'))
        ''')

    def test_ready_without_begin_in_a_hidden_replacement_reader(self):
        lua = click_client()
        lua.execute('''
            showSource(enumItem,3899,'Livre',customButton);click();dismiss()
            function ItemTextFrame:IsEventRegistered() return false end
            ItemTextFrame:Hide();t:Event('ITEM_TEXT_READY')
            local e=assertSaved('item:3899','Livre')
            assert(j:WritingSummary(e).complete)
        ''')

    def test_unnumbered_replacement_reader_saves_the_opened_text(self):
        lua = click_client()
        lua.execute('''
            showSource(enumItem,3899,'Livre',customButton);click();dismiss()
            ItemTextGetPage=nil;ItemTextHasNextPage=nil
            function ItemTextFrame:IsEventRegistered() return false end
            begin();local e=assert(writing())
            book.pages[1]='Prefetched text';t:Event('ITEM_TEXT_READY');close()
            assert(e.identity=='item:3899' and pageCount(e)==1)
            local _,p=next(e.pages)
            assert(not p.number and p.raw=='Synthetic quest letter text' and p.personallyViewed)
            assert(not j:WritingSummary(e).complete and not t.tooltips:Status('Livre',3899,'item'))
        ''')

    def test_repeated_begin_and_late_reader_heading_keep_the_click(self):
        lua = click_client()
        lua.execute('''
            showSource(enumItem,3899,'Livre',customButton);click();dismiss()
            book.title=nil;t:Event('ITEM_TEXT_BEGIN');t:Event('ITEM_TEXT_BEGIN')
            step(15);t:Event('ITEM_TEXT_READY');book.title='Late reader heading';step(.4)
            local e=assertSaved('item:3899','Livre')
            assert(e.sourceTitle==book.title and j:WritingSummary(e).complete)
        ''')

    def test_item_link_preview_cannot_identify_a_later_reader(self):
        lua = click_client()
        lua.execute('''
            tooltipData={type=enumItem,id=3899,lines={{leftText='Livre'}}}
            ItemRefTooltip=GameTooltip
            GameTooltip={IsShown=function() return false end}
            hint=nil;t.tooltips:Append(ItemRefTooltip,tooltipData);assert(hint=='[AFB] Chronicle: Unread')
            click();begin(0);step(4);assert(not writing())
        ''')

    def test_next_click_can_open_another_book_with_the_same_reader_heading(self):
        lua = click_client()
        lua.execute('''
            showSource(enumItem,10839,'Crystallized Note');click();dismiss();begin();step(1)
            local first=assertSaved('item:10839','Crystallized Note')
            showSource(enumItem,10840,'Crystallized Note');assert(hint=='[AFB] Chronicle: Unread')
            click();close();dismiss();book.pages={'Second note'};begin();step(1)
            assert(#j:List({kind='writing'})==2)
            assert(first.pages[1].raw~='Second note')
            for _,e in ipairs(j:List({kind='writing'})) do
                if e.id~=first.id then assert(e.identity=='item:10840' and e.pages[1].raw=='Second note') end
            end
        ''')

    def test_a_click_can_open_a_delayed_gossip_or_quest_reader(self):
        for event in ['GOSSIP_SHOW', 'QUEST_DETAIL']:
            with self.subTest(event=event):
                lua = click_client()
                lua.execute(f'''
                    showSource(enumObject,177199,'Inscription');click();dismiss()
                    function UnitName() return nil end
                    function GetGossipText() return panel end
                    function GetQuestText() return panel end
                    function GetTitleText() return 'A quest heading' end
                    openerGUID='GameObject-0-1-2-3-177199-ABC';t:Event('{event}');openerGUID=nil
                    step(1);assert(not writing());panel=book.pages[1];step(.3)
                    assertSaved('gameobject:177199','Inscription')
                    assert(t:CaptureCurrent() and #j:List({{kind='writing'}})==1)
                ''')

    def test_unrelated_clicks_expiry_mail_and_npcs_cannot_spend_the_hint(self):
        for action in [
            "dismiss()", "focus={};click();dismiss()", "modified=true;click();dismiss()",
            "owner={};focus=owner;click();dismiss()", "tooltipData.id=10839;click();dismiss()",
            "focus.IsObjectType=function() return false end;click();dismiss()",
            "click();dismiss();step(11)", "click();dismiss();t:Event('GLOBAL_MOUSE_DOWN','LeftButton')",
            "click();dismiss();t:Event('MAIL_SHOW');t:Event('MAIL_CLOSED')",
            "t:Event('MAIL_SHOW');click();dismiss();t:Event('MAIL_CLOSED')",
            "click();dismiss();t:Event('PLAYER_LEAVING_WORLD')",
            "click();dismiss();openerGUID='Creature-0-1-2-3-99-ABC'",
            "click();dismiss();openerGUID=secret",
            "click();dismiss();openerGUID='Item-0-OTHER';function C_Item.GetItemIDByGUID() return secret end",
            "click();dismiss();itemID=8383;useBag()",
            "click();dismiss();function ItemTextGetCreator() return 'A player' end",
            "click();dismiss();settings.autoArchiveLore=false",
        ]:
            with self.subTest(action=action):
                lua = click_client()
                lua.execute("showSource(enumItem,3899,'Book',customButton);assert(hint);local listed=writing();"
                            + action + ";begin(0);step(4);assert(#j:List()==1 and writing()==listed "
                            "and pageCount(listed)==0 and not listed.firstEncounter)")


if __name__ == '__main__':
    unittest.main()
