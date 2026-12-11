"""World-book openings with a replacement reader that owns native pagination."""
import unittest

from test_lore_clicked_sources import click_client


def reader():
    lua = click_client()
    lua.execute('''
        ItemTextFrame:Hide()
        function ItemTextFrame:IsEventRegistered(event)
            assert(event=='ITEM_TEXT_READY');return false
        end
        pageRequests=0
        function ItemTextNextPage() pageRequests=pageRequests+1 end
        function ItemTextPrevPage() pageRequests=pageRequests+1 end
        function ItemTextHasNextPage() return book.page<#book.pages end
        function deliver(page)
            book.page=page;t:Event('ITEM_TEXT_READY')
        end
        local objectID=175736
        objectName=ns.Lore.ReadableObjectTitle(objectID)
        objectGUID='GameObject-0-1-2-3-'..objectID..'-ABC'
        book.title=objectName;book.pages={'Opening text','Middle text','Final text'}
        local tooltips=t.tooltips
        t=ns.CreateLoreTracking(j,settings);t.tooltips=tooltips
        assert(t.navigationHooked)
    ''')
    return lua


class ReplacementReaderTests(unittest.TestCase):
    def test_inflight_page_from_previous_book_cannot_spend_the_next_click(self):
        for live_opener in (True, False):
            with self.subTest(live_opener=live_opener):
                lua = reader()
                lua.globals().liveOpener = live_opener
                lua.execute('''
                    settings.loreOnlyOpenedPages=false
                    showSource(enumObject,177199,'Previous plaque');click();dismiss()
                    if liveOpener then openerGUID='GameObject-0-1-2-3-177199-ABC' end
                    book.title='Old heading';book.pages={'Old opening','Still the old book'};begin()
                    local previous=assertSaved('gameobject:177199','Previous plaque')
                    showSource(enumObject,175736,objectName);click();dismiss()
                    book.title='Old heading';deliver(2)
                    assert(#j:List()==1,'Prefetch consumed the click for the next book')
                    if liveOpener then
                        assert(previous.pages[2].raw=='Still the old book' and not previous.pages[2].personallyViewed)
                    end
                    close();close();openerGUID=nil
                    book.title='New heading';book.pages={'New text'};begin();close()
                    local e=assertSaved('gameobject:175736',objectName)
                    assert(previous.pages[1].raw=='Old opening' and e.sourceTitle=='New heading')
                    assert(pageCount(e)==1 and j:WritingSummary(e).complete and #j:List()==2)
                ''')

    def test_two_closes_before_reopening_keep_the_new_world_click(self):
        lua = reader()
        lua.execute('''
            showSource(enumObject,177199,'Previous plaque');click();dismiss()
            book.pages={'Previous inscription'};begin()
            local previous=assertSaved('gameobject:177199','Previous plaque')
            showSource(enumObject,175736,objectName);assert(hint=='[FFB] Chronicle: Unread')
            click();dismiss();close();close()
            book.title='Heading inside the book';book.pages={'New opening','New ending'}
            begin();deliver(2);close();step(1)
            local e=assertSaved('gameobject:175736',objectName)
            assert(pageCount(e)==1 and e.sourceTitle==book.title)
            assert(previous.pages[1].raw=='Previous inscription' and #j:List()==2)
            assert(t.tooltips:Status(objectName,175736)=='[FFB] Chronicle: Missing pages (2)')
            assert(pageRequests==0)
        ''')

    def test_keyboard_ready_with_hidden_stock_reader_precedes_prefetch(self):
        for only_opened in (True, False):
            with self.subTest(only_opened=only_opened):
                lua = reader()
                lua.globals().settings.loreOnlyOpenedPages = only_opened
                lua.execute('''
                    openerGUID=objectGUID
                    assert(t.tooltips:Status(objectName,175736)=='[FFB] Chronicle: Unread')
                    deliver(1);step(.017);deliver(2);step(.017);deliver(3);close()
                    j=ns.CreateLoreJournal(saved)
                    local e=assert(writing(),'Keyboard opening was lost')
                    assert(e.identity=='gameobject:175736' and e.pages[1].raw=='Opening text')
                    assert(e.pages[1].personallyViewed and #j:List()==1 and pageRequests==0)
                    local hint=ns.CreateLoreTooltips(j,settings):Status(objectName,175736)
                    if settings.loreOnlyOpenedPages then
                        assert(pageCount(e)==1 and hint=='[FFB] Chronicle: Missing pages (2)')
                    else
                        assert(pageCount(e)==3 and j:WritingSummary(e).complete and not hint)
                        assert(not e.pages[2].personallyViewed and not e.pages[3].personallyViewed)
                    end
                ''')

    def test_hidden_ready_keeps_correspondence_and_disabled_tracking_out(self):
        for setup in [
                "t:Event('MAIL_SHOW');openerGUID=objectGUID",
                "openerGUID='Item-0-LETTER';itemID=8383;itemName=objectName",
                "function ItemTextGetCreator() return 'Player' end",
                "function ItemTextGetCreator() return secret end",
                "settings.autoArchiveLore=false;openerGUID=objectGUID"]:
            with self.subTest(setup=setup):
                lua = reader()
                lua.execute(setup + ";deliver(1);deliver(2);step(4);close();assert(not writing())")

    def test_late_ready_cannot_resurrect_a_closed_or_departed_reader(self):
        lua = reader()
        lua.execute('''
            function GetLocale() return 'enUS' end
            openerGUID=objectGUID;begin();close()
            openerGUID=nil;deliver(2);step(1)
            assert(not t.active and #j:List()==1 and pageCount(writing())==1)
            openerGUID=objectGUID;deliver(1);assert(t.active,'A live opener can start a new visit')
            t:Event('PLAYER_LEAVING_WORLD');deliver(2);assert(not t.active)
            t:Event('PLAYER_ENTERING_WORLD');deliver(1);assert(t.active)
        ''')

    def test_new_click_does_not_outlive_unrelated_close_or_world_change(self):
        for action in [
                "showSource(enumObject,175736,objectName);click();dismiss();close()",
                """openerGUID=objectGUID;begin();openerGUID=nil
                   showSource(enumObject,177199,'Another object');click();dismiss();close();close()
                   t:Event('PLAYER_LEAVING_WORLD')"""]:
            with self.subTest(action=action):
                lua = reader()
                lua.execute(action + '''
                    local count=#j:List();book.title='Unknown book';book.pages={'Other private text'}
                    begin();step(4);close();assert(#j:List()==count)
                ''')

    def test_loading_page_zero_does_not_hide_the_actual_opening_page(self):
        lua = reader()
        lua.execute('''
            openerGUID=objectGUID
            function ItemTextHasNextPage() return book.page>0 and book.page<#book.pages end
            book.pages[1]='';begin(0)
            book.pages[1]='Opening text';deliver(1);step(.017);deliver(2);deliver(3);close()
            local e=assert(writing(),'The loading page displaced page one')
            assert(pageCount(e)==1 and e.pages[1].raw=='Opening text' and e.pages[1].personallyViewed)
            assert(not j:WritingSummary(e).complete and pageRequests==0)
        ''')

    def test_unnumbered_world_book_preserves_first_delivery_without_mouse_click(self):
        lua = reader()
        lua.execute('''
            openerGUID=objectGUID;ItemTextGetPage=nil;ItemTextHasNextPage=nil
            begin();step(.017);deliver(2);close();step(1)
            local e=assert(writing(),'Lost the unnumbered opening text')
            local _,p=next(e.pages)
            assert(pageCount(e)==1 and not p.number and p.raw=='Opening text' and p.personallyViewed)
            assert(not j:WritingSummary(e).complete and pageRequests==0)
        ''')

    def test_explicit_capture_does_not_claim_an_unnumbered_prefetch_was_opened(self):
        lua = reader()
        lua.execute('''
            settings.autoArchiveLore=false;ItemTextGetPage=nil;ItemTextHasNextPage=nil
            showSource(enumObject,175736,objectName);click();dismiss()
            begin();deliver(2);assert(not writing())
            assert(t:CaptureCurrent());step(.3)
            local _,page=next(assert(writing()).pages)
            assert(page.raw=='Middle text' and page.method=='automatic' and not page.personallyViewed)
        ''')

    def test_named_world_cursor_survives_dismissed_tooltip_and_different_heading(self):
        lua = reader()
        lua.execute('''
            function GetLocale() return 'enUS' end
            showSource(enumObject,nil,objectName);assert(hint=='[FFB] Chronicle: Unread')
            shown=false;click();dismiss();book.title='Reader heading';begin();deliver(2);close()
            local e=assert(writing(),'Lost the object name from the click')
            assert(e.title==objectName and e.identity=='' and e.pages[1].raw=='Opening text')
            assert(t.tooltips:Status(objectName,175736)=='[FFB] Chronicle: Missing pages (2)')
        ''')

    def test_visible_world_hint_updates_without_moving_the_mouse(self):
        lua = reader()
        lua.execute('''
            settings.loreOnlyOpenedPages=false
            local refreshes=0
            function GameTooltip:RefreshDataNextUpdate()
                refreshes=refreshes+1
                later(0,function()
                    hint=nil;t.tooltips:Append(GameTooltip,tooltipData)
                end)
            end
            showSource(enumObject,175736,objectName);click()
            book.title=objectName;book.pages={'Opening text','Final text'};begin()
            step(.01);assert(hint=='[FFB] Chronicle: Missing pages (2)','Visible tooltip still says Unread')
            deliver(2);step(.01);assert(not hint and refreshes==2)
            close();showSource(enumObject,177199,'Other plaque');dismiss()
            openerGUID=objectGUID;begin();step(1);assert(refreshes==2)
        ''')


if __name__ == '__main__':
    unittest.main()
