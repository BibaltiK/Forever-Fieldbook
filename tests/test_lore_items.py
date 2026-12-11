"""Native item-source adapters, quest labels and correspondence boundaries."""
import re
from lua_files import lua_path
import unittest

from test_lore_tracking import client
from ui_test_harness import ROOT


def catalogue_ids():
    source = lua_path('LoreTooltips.lua').read_text(encoding='utf-8')
    return sorted({int(i) for i in re.findall(r'^\s*\[(\d+)\]\s*=', source, re.MULTILINE)})


def item_client():
    lua = client()
    lua.execute('''
        nativeHooks={};C_Timer={After=later}
        function GetTime() return ticks end
        function hooksecurefunc(owner,name,callback)
            if type(owner)=='string' then nativeHooks[owner]=name
            else nativeHooks[name]=callback end
        end
        book.title='Translated Letter from The Embalmer';book.pages={'Synthetic quest letter text'}
        itemID=3248;itemClass=12;itemName=book.title;openerGUID='Item-0-12345'
        C_Item={GetItemIDByGUID=function(guid) assert(guid==openerGUID);return itemID end,
            GetItemInfo=function(id)
                assert(id==itemID)
                return itemName,'item:'..id,nil,nil,nil,nil,nil,nil,nil,nil,nil,itemClass
            end}
        C_Container={UseContainerItem=function() end,GetContainerItemID=function() return itemID end}
        function UnitGUID(token) if token=='npc' then return openerGUID end end
        function ItemTextGetItem() return book.title end
        function ItemTextGetText() return book.pages[math.max(1,book.page)] end
        function ItemTextGetPage() return book.page end
        function ItemTextHasNextPage() return false end
        -- A known game item can establish eligibility when the creator API is
        -- absent, fails, or supplies an author the generic path cannot classify.
        ItemTextGetCreator=nil
        ItemTextFrame=CreateFrame('Frame');ItemTextFrame:Show()
        t=ns.CreateLoreTracking(j,settings)
        function useBag()
            nativeHooks.UseContainerItem(0,1)
        end
    ''')
    return lua


class LoreItemTests(unittest.TestCase):
    def test_picture_only_and_illustrated_writings_in_the_native_reader(self):
        lua = item_client()
        lua.execute(r'''
            local art='<HTML><BODY><P><IMG src="Interface/Pictures/Linken" /></P></BODY></HTML>'
            book.title='Faded Photograph';itemName=book.title;itemID=11108;book.pages={art}
            begin(0);step(1);assert(not writing() and t:GetStatus():find('illustration'))
            assert(t:CaptureCurrent());step(1);assert(not writing());close()
            openerGUID=nil;function ItemTextGetCreator() return nil end;book.pages={''}
            begin(0);step(1);assert(not writing());close();openerGUID='Item-0-12345'
            itemID=900009;itemName='Unlisted album';book.title=itemName
            for _,page in ipairs({art,'  |TA photo:32|t  ','|Aan-atlas:32:32|a'}) do
                book.pages={page};begin(0);step(1);assert(not writing());close()
            end
            book.pages={art..'A real caption'};begin(0);step(1)
            assert(writing().pages[1].raw==book.pages[1]);close();assert(j:Delete(writing().id))
            book.pages={art,'The written page'};function ItemTextHasNextPage() return book.page<#book.pages end
            begin();step(1);book.page=2;t:Event('ITEM_TEXT_READY');step(1)
            local e=assert(writing());assert(e.pages[1].raw==art and e.pages[2].raw=='The written page')
            assert(j:WritingSummary(e).complete)
        ''')

    def test_gurubashi_volume_without_an_item_opener(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;itemID=3899;itemName='Legends of the Gurubashi, Volume 3'
            book.title=itemName;book.pages={}
            for i=1,11 do book.pages[i]='Displayed Gurubashi page '..i end
            function ItemTextHasNextPage() return book.page<#book.pages end
            local hints=ns.CreateLoreTooltips(j,settings)
            assert(hints:Status(itemName,itemID,'item')=='[FFB] Chronicle: Unread')
            assert(not writing())
            begin();step(4)
            local e=assert(writing(),t:GetStatus())
            assert(e.title==itemName and e.identity=='' and pageCount(e)==1)
            assert(hints:Status(itemName,itemID,'item')=='[FFB] Chronicle: Missing pages (2)')
            for i=2,11 do book.page=i;t:Event('ITEM_TEXT_READY');step(.25) end
            close();j=ns.CreateLoreJournal(saved)
            e=assert(j:Get(e.id));assert(#j:List({kind='writing'})==1 and j:WritingSummary(e).complete)
            for i=1,11 do assert(e.pages[i].raw==book.pages[i] and e.pages[i].personallyViewed) end
            assert(not ns.CreateLoreTooltips(j,settings):Status(itemName,itemID,'item'))
        ''')

    def test_clicked_bag_tooltip_supplies_localized_uncached_readable(self):
        lua = item_client()
        lua.execute('''
            function GetLocale() return 'frFR' end
            openerGUID=nil;itemID=900002;itemClass=15;itemName='Un livre inconnu';book.title=itemName
            C_Item.GetItemInfo=nil
            local owner={};local child={GetParent=function() return owner end}
            function GetMouseFoci() return {child} end
            GameTooltip={IsShown=function() return true end,GetOwner=function() return owner end,
                GetPrimaryTooltipInfo=function() return {getterName='GetBagItem',getterArgs={0,7}} end}
            function C_Container.GetContainerItemInfo(bag,slot)
                assert(bag==0 and slot==7);return {itemID=itemID,isReadable=true,itemName=itemName}
            end
            t:Event('GLOBAL_MOUSE_DOWN','RightButton');assert(not writing())
            begin(0);step(1)
            local e=assert(writing(),t:GetStatus())
            assert(e.identity=='item:900002' and e.pages[1].raw==book.pages[1] and j:WritingSummary(e).complete)
            close();assert(j:Delete(e.id))
            function ItemTextGetCreator() return 'Player' end
            t:Event('GLOBAL_MOUSE_DOWN','RightButton');begin(0);step(4);assert(not writing())
        ''')

    def test_bag_slot_and_opening_guid_can_confirm_a_different_reader_heading(self):
        for opening in ["useBag();t:Event('ITEM_TEXT_BEGIN')", "t:Event('ITEM_TEXT_BEGIN');useBag()"]:
            with self.subTest(opening=opening):
                lua = item_client()
                lua.execute('''
                    itemID=3899;itemClass=15;itemName='Legends of the Gurubashi, Volume 3'
                    book.title='A different displayed heading'
                ''' + opening + '''
                    openerGUID=nil;t:Event('ITEM_TEXT_READY');step(1)
                    local e=assert(writing(),t:GetStatus())
                    assert(e.identity=='item:3899' and e.title==itemName and e.sourceTitle==book.title)
                    assert(e.pages[1].raw==book.pages[1])
                    assert(not ns.CreateLoreTooltips(j,settings):Status(itemName,itemID,'item'))
                ''')

    def test_clicked_volume_can_use_its_native_subtitle_with_no_reader_guid(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;itemID=3899;itemName='Legends of the Gurubashi, Volume 3'
            book.title='Stone of the Tides'
            function C_Item.GetItemInfo(id)
                return unpack({[1]=itemName,[2]='item:'..id,[12]=15,[18]='"Stone of the Tides"'},1,18)
            end
            useBag();begin();step(1)
            local e=assert(writing(),t:GetStatus())
            assert(e.identity=='item:3899' and e.title==itemName and e.sourceTitle==book.title)
            assert(e.pages[1].source==itemName and e.pages[1].sourceTitle==book.title)
            assert(j:Update(e.id,{title='My Gurubashi notes'}))
            for _,query in ipairs({itemName,book.title}) do assert(j:List({query=query})[1]==e) end
            close();assert(j:Delete(e.id))
            book.title='Unrelated heading';useBag();begin();step(4);assert(not writing())
            close();function UnitName() return 'Stone of the Tides' end
            function GetQuestText() return 'Displayed writing' end
            useBag();t:Event('QUEST_DETAIL')
            e=assert(writing());assert(e.title==itemName and e.sourceTitle=='Stone of the Tides')
        ''')

    def test_late_bag_hook_keeps_the_remaining_pages_in_the_same_archive(self):
        lua = item_client()
        lua.execute('''
            itemID=3899;itemName=ns.Lore.ReadableItemTitle(itemID);book.title=itemName
            book.pages={'Displayed first page','Automatically fetched page'};openerGUID=nil
            function ItemTextHasNextPage() return book.page==1 end
            function ItemTextFrame:IsEventRegistered() return false end
            settings.loreOnlyOpenedPages=false
            begin();local e=assert(writing());assert(e.identity=='' and e.pages[1].personallyViewed)
            useBag();book.page=2;t:Event('ITEM_TEXT_READY');step(1)
            assert(#j:List({kind='writing'})==1 and j:WritingSummary(e).complete,t:GetStatus())
            assert(e.pages[2].raw==book.pages[2] and not e.pages[2].personallyViewed)
        ''')

    def test_native_item_location_identifies_an_uncached_unlisted_book(self):
        lua = item_client()
        lua.execute('''
            itemID=900002;book.title='Preface';itemClass=15;C_Item.GetItemInfo=nil
            function C_Item.GetItemIDByGUID() return nil end
            local location={}
            function C_Item.GetItemLocation(guid) assert(guid==openerGUID);return location end
            function C_Item.GetItemID(loc) assert(loc==location);return itemID end
            begin();step(1)
            assert(writing().identity=='item:900002' and writing().pages[1].raw==book.pages[1])
            close();assert(j:Delete(writing().id))
            function C_Item.GetItemIDByGUID() return secret end
            begin();step(4);assert(not writing())
        ''')

    def test_saved_mail_is_excluded_with_uncached_item_data_and_a_book_title(self):
        lua = item_client()
        lua.execute('''
            itemID=8383;book.title='Legends of the Gurubashi, Volume 3';C_Item.GetItemInfo=nil
            function ItemTextGetCreator() return nil end
            function ItemTextHasNextPage() return true end
            begin();step(4);assert(not writing() and t:GetStatus():find('saved mail'))
            close();openerGUID=nil;useBag();begin();step(4)
            assert(not writing() and t:GetStatus():find('saved mail'))
        ''')

    def test_missing_item_opener_respects_conflicting_or_private_sources(self):
        for setup in [
            "function ItemTextGetCreator() return 'Player' end",
            "function ItemTextGetCreator() return secret end",
            "function ItemTextGetCreator() error('unavailable') end",
            "openerGUID=secret", "openerGUID='Creature-0-1-2-3-42-ABC'",
            "itemID=8383;itemName='Plain Letter';useBag()", "t:Event('MAIL_SHOW')",
            "function GetLocale() return 'deDE' end", "settings.autoArchiveLore=false",
            "function ItemTextHasNextPage() return false end",
        ]:
            with self.subTest(setup=setup):
                lua = item_client()
                lua.execute("""
                    openerGUID=nil;book.title='Legends of the Gurubashi, Volume 3'
                    function ItemTextHasNextPage() return true end
                """ + setup + ";begin();step(5);assert(not writing())")

    def test_every_catalogued_readable_can_go_from_unread_to_captured(self):
        # Exercise new catalogue rows automatically, without an installed game or Spoken.
        ids = catalogue_ids()
        self.assertIn(3899, ids)
        lua = item_client()
        lua.globals().catalogueIDs = lua.table_from(ids)
        lua.execute('''
            openerGUID=nil
            local hints=ns.CreateLoreTooltips(j,settings)
            local button={GetBagID=function() return 0 end,GetID=function() return 3 end}
            function GetMouseFoci() return {button} end
            local titleCounts={}
            for _,id in ipairs(catalogueIDs) do
                for _,titleOf in ipairs({ns.Lore.ReadableItemTitle,ns.Lore.ReadableObjectTitle}) do
                    local title=titleOf(id)
                    if title then titleCounts[title]=(titleCounts[title] or 0)+1 end
                end
            end
            local function check(kind,id,title)
                if not title then return end
                itemID=id;itemName=title;book.title=title
                assert(hints:Status(title,id,kind)=='[FFB] Chronicle: Unread',title)
                -- Both source kinds can lose the opener in a multi-page reader.
                function ItemTextHasNextPage() return true end
                begin();step(.5)
                local e=assert(writing(),kind..':'..id..' '..title)
                assert(e.identity=='' and e.pages[1].raw==book.pages[1])
                local hint=titleCounts[title]>1 and 'Unread' or 'Missing pages (2)'
                assert(hints:Status(title,id,kind)=='[FFB] Chronicle: '..hint,title)
                close();assert(j:Delete(e.id))
                -- A one-page source can be identified by its slot or world GUID.
                function ItemTextHasNextPage() return false end
                if kind=='item' then t:Event('GLOBAL_MOUSE_DOWN','RightButton')
                else openerGUID='GameObject-0-1-2-3-'..id..'-ABC' end
                begin(0);step(.5)
                e=assert(writing(),title)
                assert(e.identity==kind..':'..id and j:WritingSummary(e).complete,title)
                assert(not hints:Status(title,id,kind),title)
                close();assert(j:Delete(e.id));openerGUID=nil
            end
            for _,id in ipairs(catalogueIDs) do
                check('item',id,ns.Lore.ReadableItemTitle(id))
                check('gameobject',id,ns.Lore.ReadableObjectTitle(id))
            end
        ''')

    def test_installed_readables_index_and_pages(self):
        export = ROOT.parent / 'Spoken_Readables' / 'Data' / 'Books.lua'
        if not export.is_file():
            self.skipTest('The optional Spoken Readables owner and page index is not installed')
        lua = item_client()
        load_export = lua.eval('''function(source)
            local env={}
            setfenv(assert(loadstring(source)),env)()
            return assert(env.SpokenReadablesData)
        end''')
        lua.globals().corpus = load_export(export.read_text(encoding='utf-8-sig'))
        lua.execute('''
            local hints=ns.CreateLoreTooltips(j,settings)
            function ItemTextHasNextPage() return book.page<#book.pages end
            for _,kind in ipairs({'item','object'}) do
                local owners=assert(corpus.owners[kind])
                local isItem=kind=='item'
                local titleOf=isItem and ns.Lore.ReadableItemTitle or ns.Lore.ReadableObjectTitle
                local sourceKind=isItem and 'item' or 'gameobject'
                for id,bookID in pairs(owners) do
                    local work=assert(corpus.books[bookID])
                    local source=sourceKind..':'..id
                    book.title=work.title;book.pages={}
                    local hasText=false
                    for n,pageID in ipairs(work.pages) do
                        local raw=assert(corpus.pages[pageID].text)
                        book.pages[n]=raw
                        if ns.Lore.Plain(raw):find('%S') then hasText=true end
                    end
                    if isItem then assert(ns.Lore.IsPictureOnlyItem(id)==(not hasText),source) end
                    if hasText then
                        assert(titleOf(id)==work.title,source..' catalogue mismatch: '..work.title)
                        assert(hints:Status(work.title,id,sourceKind)=='[FFB] Chronicle: Unread',source)
                    else
                        assert(isItem and not titleOf(id) and not hints:Status(work.title,id,sourceKind),source)
                    end
                    if isItem then
                        openerGUID=nil;itemID=id;itemName=work.title;useBag()
                    else openerGUID='GameObject-0-1-2-3-'..id..'-ABC' end
                    begin();step(1)
                    for n=2,#book.pages do book.page=n;t:Event('ITEM_TEXT_READY');step(1) end
                    local e=writing()
                    if hasText then
                        assert(e,source..' '..t:GetStatus())
                        assert(e.identity==source,source..' archived as '..e.identity)
                        assert(j:WritingSummary(e).complete,source..' '..t:GetStatus()..' ('..pageCount(e)..'/'..#book.pages..')')
                        assert(pageCount(e)==#book.pages and not hints:Status(work.title,id,sourceKind),source)
                        for n,raw in ipairs(book.pages) do assert(e.pages[n].raw==raw,source..' page '..n) end
                    else
                        assert(not e,source..' created a writing for a picture')
                    end
                    close();if e then assert(j:Delete(e.id)) end
                end
            end
        ''')

    def test_darkshire_world_book_without_an_opener(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;book.title='The Birth of the Lich King';book.pages={}
            for i=1,10 do book.pages[i]='Displayed page '..i end
            function ItemTextHasNextPage() return book.page<#book.pages end
            local hints=ns.CreateLoreTooltips(j,settings)
            assert(hints:Status(book.title,175748)=='[FFB] Chronicle: Unread')
            begin();step(5)
            local e=assert(writing(),t:GetStatus())
            assert(e.pages[1].raw==book.pages[1] and pageCount(e)==1)
            assert(hints:Status(book.title,175748)=='[FFB] Chronicle: Missing pages (2)')
            for i=2,10 do book.page=i;t:Event('ITEM_TEXT_READY');step(.25) end
            close();j=ns.CreateLoreJournal(saved)
            e=assert(j:Get(e.id));assert(pageCount(e)==10 and j:WritingSummary(e).complete)
            assert(ns.CreateLoreTooltips(j,settings):Status(book.title,175748)==nil)
        ''')

    def test_world_book_heading_cannot_override_conflicting_source(self):
        for setup in ["function ItemTextGetCreator() return 'Player' end",
                      "function ItemTextGetCreator() return secret end",
                      "function ItemTextGetCreator() error('restricted') end",
                      "openerGUID=secret", "openerGUID='Creature-0-1-2-3-42-ABC'",
                      "itemID=8383;itemName=book.title;useBag()", "t:Event('MAIL_SHOW')",
                      "function GetLocale() return 'deDE' end", "settings.autoArchiveLore=false",
                      "book.title='Unlisted world book'"]:
            with self.subTest(setup=setup):
                lua = item_client()
                lua.execute("""
                    openerGUID=nil;book.title='The Birth of the Lich King'
                    function ItemTextHasNextPage() return true end
                """ + setup + ";begin();step(5);assert(not writing())")

    def test_world_tooltip_callback_identifies_book_after_cursor_moves(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;book.title='A localized world book'
            function GetLocale() return 'frFR' end
            Enum.TooltipDataType={Object=4}
            C_TooltipInfo={GetWorldCursor=function() return nil end}
            TooltipDataProcessor={AddTooltipPostCall=function(_,fn) hover=fn end}
            t=ns.CreateLoreTracking(j,settings)
            hover(GameTooltip,{type=4,guid='GameObject-0-1-2-3-175748-ABC',
                lines={{leftText=book.title}}})
            assert(not writing());begin();step(1)
            assert(writing() and writing().identity=='gameobject:175748')
        ''')

    def test_world_click_refreshes_a_long_held_hover(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;book.title='Livre de Sombre-Comté'
            function GetLocale() return 'frFR' end
            WorldFrame={};function GetMouseFoci() return {WorldFrame} end
            Enum.TooltipDataType={Object=4}
            local cursor={type=4,id=175748,lines={{leftText=book.title}}}
            C_TooltipInfo={GetWorldCursor=function() return cursor end}
            TooltipDataProcessor={AddTooltipPostCall=function(_,fn) hover=fn end}
            t=ns.CreateLoreTracking(j,settings)
            hover(GameTooltip,cursor);step(10)
            t:Event('GLOBAL_MOUSE_DOWN','RightButton');cursor=nil
            assert(not writing());begin();step(1)
            assert(writing() and writing().identity=='gameobject:175748')
        ''')

    def test_manual_right_clicked_without_bag_use_hook_or_reader_guid(self):
        lua = item_client()
        lua.execute('''
            itemID=10789;itemName='Manual of Engineering Disciplines';book.title=itemName;openerGUID=nil
            local button={GetBagID=function() return 0 end,GetID=function() return 7 end}
            function GetMouseFoci() return {button} end
            function C_Container.GetContainerItemInfo(bag,slot)
                assert(bag==0 and slot==7);return {itemID=itemID,isReadable=true,itemName=itemName}
            end
            t:Event('GLOBAL_MOUSE_DOWN','LeftButton');begin();step(4)
            assert(not writing() and t:GetStatus():find('author check'));close()
            t:Event('GLOBAL_MOUSE_DOWN','RightButton');assert(not writing())
            begin();step(1);assert(writing().identity=='item:10789' and writing().pages[1].raw==book.pages[1])
            close();assert(j:Delete(writing().id))
            itemID=8383;itemClass=0
            t:Event('GLOBAL_MOUSE_DOWN','RightButton');begin();step(1);assert(not writing())
        ''')

    def test_manual_opener_only_available_at_begin(self):
        lua = item_client()
        lua.execute('''
            itemID=10789;itemName='Manual of Engineering Disciplines';book.title=itemName
            book.pages={'First engineering page','Second engineering page'}
            function ItemTextHasNextPage() return book.page<#book.pages end
            local hints=ns.CreateLoreTooltips(j,settings)
            assert(hints:Status(itemName,itemID,'item'))
            t:Event('ITEM_TEXT_BEGIN');openerGUID=nil
            t:Event('ITEM_TEXT_READY');step(1)
            local e=assert(writing());assert(e.identity=='item:10789' and e.subtype=='Quest item')
            book.page=2;t:Event('ITEM_TEXT_READY');step(1)
            assert(e.pages[2].raw==book.pages[2] and j:WritingSummary(e).complete)
            assert(not hints:Status(itemName,itemID,'item'));close()
            assert(j:Delete(e.id));begin();step(1)
            -- Only the multi-page heading remains; the old item ID expired on close.
            assert(writing().identity=='' and writing().pages[1].raw==book.pages[1])
        ''')

    def test_uncatalogued_plaque_correlated_with_native_reader(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;book.title='A newly discovered plaque'
            Enum.TooltipDataType={Object=4}
            C_TooltipInfo={GetWorldCursor=function()
                return {type=4,id=900003,lines={{leftText=book.title}}}
            end}
            begin();step(1);assert(writing().identity=='gameobject:900003')
        ''')

    def test_uncatalogued_carried_quest_book_with_late_item_info(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;itemID=900002;itemName='An uncatalogued book';book.title=itemName
            local cached=C_Item.GetItemInfo
            C_Item.GetItemInfo=function(id) if ticks>=0.55 then return cached(id) end end
            useBag();begin();step(1)
            assert(writing().identity=='item:900002' and writing().pages[1].raw==book.pages[1])
        ''')

    def test_reader_with_initially_missing_source_retries_without_another_ready(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;itemID=10789;itemName='Manual of Engineering Disciplines';book.title=itemName
            C_Item.GetItemInfo=nil
            begin();step(.5);assert(not writing())
            openerGUID='Item-0-12345';step(1)
            assert(writing().identity=='item:10789' and writing().pages[1].raw==book.pages[1])
        ''')

    def test_uncatalogued_item_with_localized_heading_in_replacement_reader(self):
        lua = item_client()
        lua.execute('''
            function GetLocale() return 'deDE' end
            itemID=900002;itemName='Handbuch';book.title='Vorwort'
            ItemTextFrame:Hide();settings.loreOnlyOpenedPages=false
            begin();step(1);assert(writing().identity=='item:900002' and writing().pages[1].raw==book.pages[1])
            close();assert(not t:CaptureCurrent())
        ''')

    def test_dialogueui_prefetch_records_world_book_with_no_fieldbook_page_turns(self):
        for only_opened in (True, False):
            with self.subTest(only_opened=only_opened):
                lua = item_client()
                lua.globals().settings.loreOnlyOpenedPages = only_opened
                lua.execute('''
                    openerGUID='GameObject-0-1-2-3-900003-ABC'
                    book.title='World book in DialogueUI'
                    book.pages={'Opening page','Middle page','Final page'}
                    function ItemTextHasNextPage() return book.page<#book.pages end
                    local pageRequests=0
                    function ItemTextNextPage() pageRequests=pageRequests+1 end
                    function ItemTextPrevPage() pageRequests=pageRequests+1 end
                    ItemTextFrame:Hide()
                    function ItemTextFrame:IsEventRegistered(event)
                        assert(event=='ITEM_TEXT_READY');return false
                    end
                    t=ns.CreateLoreTracking(j,settings)
                    local function prefetch(page)
                        -- DialogueUI can call a cached native function, bypassing
                        -- Fieldbook's navigation hook, before any delayed sample.
                        t:Event('ITEM_TEXT_BEGIN');book.page=page;t:Event('ITEM_TEXT_READY')
                    end
                    begin()
                    later(.02,function() prefetch(2) end)
                    later(.04,function() prefetch(3) end)
                    later(.06,function() prefetch(2) end)
                    later(.08,function() prefetch(1) end)
                    step(1);close()
                    local e=assert(writing())
                    assert(#j:List({kind='writing'})==1 and e.identity=='gameobject:900003')
                    assert(e.pages[1].raw=='Opening page' and e.pages[1].personallyViewed)
                    assert(not t:CaptureCurrent())
                    if settings.loreOnlyOpenedPages then
                        assert(pageCount(e)==1 and not j:WritingSummary(e).complete)
                    else
                        assert(pageCount(e)==3 and j:WritingSummary(e).complete)
                        assert(e.pages[2].raw=='Middle page' and not e.pages[2].personallyViewed)
                        assert(e.pages[3].raw=='Final page' and e.pages[3].method=='automatic')
                    end
                    begin();step(1);close()
                    assert(#j:List({kind='writing'})==1 and pageRequests==0)
                ''')

    def test_uncatalogued_native_object_and_item_quest_panels(self):
        for guid, identity in [('GameObject-0-1-2-3-900003-ABC','gameobject:900003'),
                               ('Item-0-12345','item:900003')]:
            lua = item_client()
            lua.execute(f'''
                openerGUID='{guid}';itemID=900003;itemName='New writing'
                function UnitName() return itemName end
                function GetQuestText() return 'Displayed text' end
                t:Event('QUEST_DETAIL');assert(writing().identity=='{identity}')
            ''')

    def test_uncatalogued_nonquest_parchment_without_creator_api(self):
        lua = item_client()
        lua.execute('''
            itemID=900005;itemClass=15;itemName='An unlisted notebook';book.title=itemName
            begin();step(1);assert(writing().identity=='item:900005')
            close();assert(j:Delete(writing().id))
            function ItemTextGetCreator() return 'Player' end
            begin();step(1);assert(not writing());close()
            function ItemTextGetCreator() return secret end
            begin();step(1);assert(not writing());close()
            itemID=8383;function ItemTextGetCreator() return nil end
            begin();step(1);assert(not writing() and t:GetStatus():find('saved mail'))
        ''')

    def test_native_readable_bag_item_in_dialogue(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;itemID=900002;itemClass=15;itemName='An uncatalogued book'
            function C_Container.GetContainerItemInfo() return {itemID=itemID,isReadable=true} end
            function UnitName() return itemName end
            function GetQuestText() return 'Displayed writing' end
            t:Event('QUEST_DETAIL');useBag();step(1)
            assert(writing().identity=='item:900002' and writing().pages[1].raw=='Displayed writing')
        ''')

    def test_world_tooltip_dismissed_by_click(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;book.title='Archbishop Alonsus Faol';Enum.TooltipDataType={Object=4}
            local cursor
            C_TooltipInfo={GetWorldCursor=function() return cursor end}
            TooltipDataProcessor={AddTooltipPostCall=function(_,fn) hover=fn end}
            t=ns.CreateLoreTracking(j,settings)
            function point()
                cursor={type=4,id=177199,lines={{leftText=book.title}}};hover(GameTooltip);cursor=nil
            end
            point();step(3);begin();step(1);assert(not writing());close()
            point();assert(not writing());begin();step(1);assert(writing().identity=='gameobject:177199')
        ''')

    def test_keyboard_and_title_only_cursor_openers(self):
        for setup in [
            """function UnitGUID(token) if token=='softinteract' then
                return 'GameObject-0-1-2-3-177199-ABC' end end
                function UnitName(token) if token=='softinteract' then return book.title end end""",
            """Enum.TooltipDataType={Object=4};C_TooltipInfo={GetWorldCursor=function()
                return {type=4,lines={{leftText=book.title}}} end}""",
        ]:
            lua = item_client()
            lua.execute(setup + '''
                openerGUID=nil;book.title='Archbishop Alonsus Faol'
                local hints=ns.CreateLoreTooltips(j,settings)
                assert(hints:Status(book.title,177199));begin(0);step(1)
                assert(writing().pages[1].raw==book.pages[1] and not hints:Status(book.title,177199))
            ''')

    def test_item_with_distinct_page_heading_or_uncached_name(self):
        for setup in ["book.title='A different page heading'",
                      "function C_Item.GetItemInfo() return nil end;book.title=nil"]:
            lua = item_client()
            lua.execute(setup + '''
                local hints=ns.CreateLoreTooltips(j,settings)
                assert(hints:Status(itemName,itemID,'item'));begin();step(1)
                assert(writing().identity=='item:3248' and writing().pages[1].raw==book.pages[1])
                assert(not hints:Status('Localized tooltip heading',itemID,'item'))
            ''')

    def test_readable_quest_and_gossip_panels(self):
        for event, accessor in [('QUEST_GREETING','GetGreetingText'), ('QUEST_DETAIL','GetQuestText'),
                                ('QUEST_PROGRESS','GetProgressText'), ('QUEST_COMPLETE','GetRewardText'),
                                ('GOSSIP_SHOW','GetGossipText')]:
            for guid, name, source in [('GameObject-0-1-2-3-177199-ABC','Archbishop Alonsus Faol','gameobject:177199'),
                                       ('Item-0-12345','Translated Letter from The Embalmer','item:3248')]:
                with self.subTest(event=event, guid=guid):
                    lua = item_client()
                    lua.execute(f"""
                        openerGUID='{guid}';function UnitName() return '{name}' end
                        function UnitIsPlayer() return false end
                        C_GossipInfo={{GetText=function() return '' end}}
                        function {accessor}() return panel end
                        function GetTitleText() return 'Quest heading' end
                        t:Event('{event}');panel='Too late';t:Event('{'GOSSIP_CLOSED' if event=='GOSSIP_SHOW' else 'QUEST_FINISHED'}')
                        step(1);assert(not writing())
                        panel=nil;t:Event('{event}');panel='Visible words';step(1)
                        local e=assert(writing());assert(e.title=='{name}' and e.identity=='{source}')
                        assert(e.pages[1].raw==panel and t:CaptureCurrent() and #j:List({{kind='writing'}})==1)
                        local hints=ns.CreateLoreTooltips(j,settings)
                        assert(not hints:Status('{name}',{source.split(':')[1]},'{source.split(':')[0]}'))
                        assert(j:Delete(e.id));openerGUID='Creature-0-1-2-3-177199-ABC'
                        t:Event('{event}');step(1);assert(not writing())
                    """)

    def test_bag_hook_after_quest_dialogue_and_close(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;function UnitName() return itemName end
            function GetQuestText() return 'Displayed quest page' end
            t:Event('QUEST_DETAIL');useBag();step(1)
            assert(writing().identity=='item:3248' and writing().pages[1].raw=='Displayed quest page')
            assert(j:Delete(writing().id));t:Event('QUEST_FINISHED')
            t:Event('QUEST_DETAIL');step(1);assert(not writing())
        ''')

    def test_world_reader_uses_object_identity_and_displayed_text(self):
        lua = item_client()
        lua.execute('''
            book.title='Archbishop Alonsus Faol';book.pages={'Displayed inscription'}
            openerGUID='GameObject-0-1-2-3-177199-ABC'
            local hints=ns.CreateLoreTooltips(j,settings)
            assert(hints:Status(book.title,177199))
            begin(0);step(1)
            local e=assert(writing())
            assert(e.identity=='gameobject:177199' and e.title==book.title)
            assert(e.pages[1].raw=='Displayed inscription' and j:WritingSummary(e).complete)
            assert(not hints:Status(book.title,177199))
            close();begin(0);step(1);assert(#j:List({kind='writing'})==1)
            close();openerGUID='GameObject-0-1-2-3-900001-ABC';book.title='Another inscription'
            begin(0);step(1);assert(#j:List({kind='writing'})==2)
        ''')

    def test_cursor_object_requires_matching_read_and_respects_item_and_mail(self):
        lua = item_client()
        lua.execute('''
            Enum.TooltipDataType={Object=4}
            openerGUID=nil;book.title='Archbishop Alonsus Faol'
            local cursor={type=4,id=177199,lines={{leftText=book.title}}}
            C_TooltipInfo={GetWorldCursor=function() return cursor end}
            assert(not writing())
            t:Event('MAIL_SHOW');begin(0);step(1);assert(not writing())
            close();t:Event('MAIL_CLOSED')
            function ItemTextGetCreator() return 'Player' end
            begin(0);step(1);assert(not writing())
            close();ItemTextGetCreator=nil;openerGUID='Item-0-12345'
            begin(0);step(1);assert(not writing())
            close();openerGUID=nil;cursor.lines[1].leftText='Other'
            begin(0);step(1);assert(not writing())
            close();cursor.lines[1].leftText=book.title
            useBag();step(11)
            begin(0);step(1);assert(writing().identity=='gameobject:177199')
        ''')

    def test_quest_letter_with_missing_creator_is_captured_and_survives_reload(self):
        lua = item_client()
        lua.execute('''
            begin();step(1)
            local e=assert(writing());assert(e.subtype=='Quest item' and e.identity=='item:3248')
            assert(e.pages[1].raw=='Synthetic quest letter text' and j:WritingSummary(e).complete)
            local id=e.id;close();j=ns.CreateLoreJournal(saved)
            assert(j:Get(id).subtype=='Quest item' and j:Get(id).identity=='item:3248')
            t=ns.CreateLoreTracking(j,settings);begin();step(1)
            assert(#j:List({kind='writing'})==1)
        ''')

    def test_quest_identity_handles_author_and_failed_creator_without_collecting_mail(self):
        for creator in ["return 'The Embalmer'", "error('unavailable')", 'return secret']:
            lua = item_client()
            lua.execute('function ItemTextGetCreator() ' + creator + ''' end
                begin();step(1);assert(writing())
                close();assert(j:Delete(writing().id))
                t:Event('MAIL_SHOW');begin();step(1);assert(not writing())
                t:Event('MAIL_CLOSED');close()
                MailFrame=CreateFrame('Frame');MailFrame:Show()
                begin();step(1);assert(not writing())
            ''')

    def test_mailbox_state_ends_with_the_world_interaction(self):
        lua = item_client()
        lua.execute('''
            t:Event('MAIL_SHOW');begin();step(1);assert(not writing())
            t:Event('PLAYER_LEAVING_WORLD');begin();step(1)
            assert(writing().identity=='item:3248')
        ''')

    def test_unlisted_quest_readables_qualify_but_player_letters_do_not(self):
        lua = item_client()
        lua.execute('''
            itemID=900001;book.title='Custom quest writing';itemName=book.title
            begin();step(1);assert(writing().identity=='item:900001')
            close();assert(j:Delete(writing().id))
            itemID=8383;itemClass=0;book.title='Translated Letter from The Embalmer';itemName=book.title
            function ItemTextGetCreator() return 'Player' end
            begin();step(1);assert(not writing())
            ItemTextGetCreator=nil;close();begin();step(1);assert(not writing())
            assert(t:CaptureCurrent());step(1);assert(writing().subtype=='')
        ''')

    def test_bag_use_after_synchronous_ready_and_zero_page_are_supported(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;open=true;book.page=0
            t:Event('ITEM_TEXT_BEGIN');t:Event('ITEM_TEXT_READY');useBag();step(1)
            local e=assert(writing());assert(e.identity=='item:3248' and e.pages[1].sourcePage==0)
            assert(e.subtype=='Quest item' and j:WritingSummary(e).complete)
            close();assert(j:Delete(e.id))
            -- No leftover bag identity may authorize a later interaction.
            begin();step(1);assert(not writing())
        ''')

    def test_disabling_section_clears_pending_item_context(self):
        lua = item_client()
        lua.execute('''
            function ns.RegisterSectionVisibilityListener(section,callback)
                assert(section=='lore');visibilityChanged=callback
            end
            t=ns.CreateLoreTracking(j,settings);openerGUID=nil;useBag();visibilityChanged()
            begin();step(1);assert(not writing())
        ''')

    def test_mismatched_expired_and_restricted_sources_cannot_authorize_capture(self):
        for setup in ["openerGUID=nil;itemName='Other item';useBag()", 'itemID=secret',
                      'openerGUID=nil;useBag();step(11)', 'openerGUID=secret',
                      """openerGUID=nil;itemID=900002;useBag()
                         function C_Item.GetItemInfo() error("unavailable") end"""]:
            lua = item_client()
            lua.execute(setup + ';begin();step(1);assert(not writing())')

    def test_item_identity_is_rechecked_during_stabilization(self):
        lua = item_client()
        lua.execute('''
            begin();step(.06);itemID=3249;step(1)
            assert(not writing() and t:GetStatus():find('source changed'))
        ''')
        lua = item_client()
        lua.execute('''
            openerGUID=nil;open=true;book.page=1
            t:Event('ITEM_TEXT_BEGIN');t:Event('ITEM_TEXT_READY');useBag();step(.06)
            openerGUID='Item-0-12345';itemID=3249;step(1)
            assert(not writing() and t:GetStatus():find('source changed'))
        ''')

    def test_master_switch_without_container_api_cannot_identify_items(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;UseContainerItem=C_Container.UseContainerItem
            GetContainerItemID=function() return itemID end
            C_Container=nil;settings.autoArchiveLore=false
            t=ns.CreateLoreTracking(j,settings);useBag();begin();step(1);assert(not writing())
            assert(t:CaptureCurrent());step(1)
            assert(writing().identity~='item:3248','no container API must not identify the item')
        ''')

    def test_new_bag_use_cannot_reuse_a_quest_item_identity(self):
        lua = item_client()
        lua.execute('''
            openerGUID=nil;useBag();begin();step(1);assert(writing())
            assert(j:Delete(writing().id))
            -- Another same-titled item can open without a preceding CLOSED.
            t:Event('ITEM_TEXT_BEGIN');t:Event('ITEM_TEXT_READY')
            itemID=8383;itemClass=0;useBag();step(1)
            assert(not writing() and t:GetStatus():find('source changed'))
        ''')

    def test_predefined_nonquest_readable_uses_the_shared_registry(self):
        lua = item_client()
        lua.execute(lua_path('LoreTooltips.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', lua.globals().ns)
        lua.execute('''
            itemClass=0;begin();step(1)
            assert(writing() and writing().subtype=='' and writing().identity=='item:3248')
        ''')


if __name__ == '__main__':
    unittest.main()
