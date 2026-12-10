"""Exercise Copy and automatic recording through the stock mail reader's hooks."""
import unittest

from ui_test_harness import new_ui_client


def mail_client():
    lua = new_ui_client(['AtlasJournal.lua', 'SectionVisibility.lua', 'LoreJournal.lua',
                         'LoreSettings.lua', 'LoreMail.lua'])
    lua.execute(r'''
        L=ns.Lore;settings={};ForeverFieldbookDB=settings
        saved={};j=ns.CreateLoreJournal(saved)
        ns.LoreSettings.Initialize(settings)
        messages={};UIErrorsFrame={AddMessage=function(_,msg) messages[#messages+1]=msg end}
        GameTooltip=CreateFrame('GameTooltip')
        function GameTooltip:SetOwner(owner) self.owner=owner;self.lines={} end
        function GameTooltip:IsOwned(owner) return self.owner==owner end
        function GameTooltip:AddLine(line) table.insert(self.lines,line) end
        function GetLocale() return 'enUS' end
        mail={{subject='Supply order',sender='Test Courier',body='First paragraph.\n\nSecond paragraph.'},
              {subject='Supply order',sender='Test Courier',body='A different order.'}}
        function GetInboxNumItems() return #mail end
        function GetInboxHeaderInfo(index)
            local m=mail[index];return nil,nil,m.sender,m.subject
        end
        function GetInboxText(index)
            assert(OpenMailFrame:IsVisible() and index==InboxFrame.openMailID,'Read outside the open letter')
            return mail[index].body
        end
        EventUtil={ContinueOnAddOnLoaded=function(name,callback)
            assert(name=='Blizzard_MailFrame');loadMail=callback
        end}
        function hooksecurefunc(frame,method,callback)
            local original=assert(frame[method])
            frame[method]=function(...) original(...);callback(...) end
        end
        ns.LoreSettings.refreshMail=ns.InitializeLoreMail(j,settings)
        assert(loadMail and not ForeverFieldbookCopyMailButton)
        OpenMailFrame=CreateFrame('Frame',nil,UIParent);OpenMailFrame:Hide()
        function OpenMailFrame:Update() end
        InboxFrame={openMailID=0}
        OpenMailReplyButton=CreateFrame('Button',nil,OpenMailFrame)
        OpenMailReplyButton:SetSize(82,22)
        loadMail()
        button=ForeverFieldbookCopyMailButton
        function button.icon:SetDesaturated(value) self.grey=value end
        function open(index)
            InboxFrame.openMailID=index
            OpenMailFrame:Update()
            if not OpenMailFrame:IsShown() then
                OpenMailFrame:Show();OpenMailFrame.scripts.OnShow(OpenMailFrame)
            end
        end
        function click() button.scripts.OnClick(button) end
    ''')
    return lua


class LoreMailTests(unittest.TestCase):
    def test_copy_tooltip_duplicate_and_renamed_archive_after_reload(self):
        lua = mail_client()
        lua.execute(r'''
            OpenMailReplyButton:SetEnabled(false)
            open(1);assert(not next(j.entries) and button:IsEnabled() and not button.icon.grey)
            assert(button:GetParent()==OpenMailFrame and button:IsVisible())
            assert(button:GetText()=='Copy' and button.icon:GetTexture()==L.MAIL_ICON)
            local point,anchor,relative=button:GetPoint()
            assert(point=='RIGHT' and anchor==OpenMailReplyButton and relative=='LEFT')
            button.scripts.OnEnter(button)
            assert(GameTooltip.lines[1]:lower():find("copy this letter to lorekeeper's chronicle",1,true))
            click()
            local e=assert(j:List()[1])
            assert(e.title=='Supply order' and e.sourceTitle==e.title and e.sourceName=='Test Courier')
            assert(e.sourceKind=='mail' and e.subtype=='Mail' and e.identity=='')
            local page=e.pages[1]
            assert(page.raw==mail[1].body and page.sender==mail[1].sender and page.source==mail[1].sender)
            assert(page.origin=='captured' and page.personallyViewed and j:WritingSummary(e).complete)
            assert(button.icon.grey and GameTooltip.lines[2]==L.MAIL_DUPLICATE)
            local revision=j.revision
            click();assert(#messages==1 and messages[1]==L.MAIL_DUPLICATE and j.revision==revision)
            assert(j:Update(e.id,{title='My title',subtype='Personal letter'}))
            local reloaded=ns.CreateLoreJournal(saved)
            assert(L.IsMail(reloaded:Get(e.id)) and reloaded:List({query='Courier'})[1])
            local result,err=reloaded:CopyMail('Different subject','Another sender',page.raw)
            assert(not result and err==L.MAIL_DUPLICATE)
            open(2);assert(not button.icon.grey);click()
            assert(#j:List()==2 and #messages==1)
            assert(j:Delete(e.id));open(1);assert(not button.icon.grey);click()
            assert(#j:List()==2 and button.icon.grey)
        ''')

    def test_copy_uses_the_displayed_letter_if_the_inbox_slot_changes_before_redraw(self):
        lua = mail_client()
        lua.execute('''
            open(1);local displayed=mail[1].body
            mail[1]=mail[2];click()
            assert(j:List()[1].pages[1].raw==displayed)
            OpenMailFrame:Update();assert(not button.icon.grey);click()
            assert(#j:List()==2 and j:HasWritingText(mail[2].body))
        ''')

    def test_matching_source_transcription_blocks_copy_and_private_notes_do_not(self):
        lua = mail_client()
        lua.execute('''
            local e=assert(j:Create('writing',{title='Transcription',notes=mail[1].body}))
            assert(j:AddPassage(e.id,{raw=mail[2].body,nature='source',method='transcribed'}))
            open(1);assert(not button.icon.grey);click()
            open(2);assert(button.icon.grey);click()
            assert(#j:List()==2 and #messages==1 and messages[1]==L.MAIL_DUPLICATE)
        ''')

    def test_auto_records_only_opened_text_and_rechecks_on_native_updates(self):
        lua = mail_client()
        lua.execute('''
            mail[1].body=nil;open(1)
            ns.LoreSettings.Set('autoArchiveLore',false)
            ns.LoreSettings.Set('autoRecordMail',true)
            assert(not button:IsEnabled() and not next(j.entries))
            mail[1].body='Delivered after opening';OpenMailFrame:Update()
            local e=assert(j:List()[1])
            assert(#j:List()==1 and e.pages[1].raw==mail[1].body and button.icon.grey)
            local revision=j.revision
            OpenMailFrame:Update();OpenMailFrame:Hide();open(1)
            assert(j.revision==revision and #messages==0)
            j:Delete(e.id);assert(not button.icon.grey)
            OpenMailFrame:Update();assert(not next(j.entries))
            open(2);assert(#j:List()==1 and j:List()[1].pages[1].raw==mail[2].body)
            ns.LoreSettings.Set('autoRecordMail',false)
            open(1);assert(not button.icon.grey and #j:List()==1)
            ns.LoreSettings.Set('autoRecordMail',true)
            assert(button.icon.grey and #j:List()==2 and #messages==0)
        ''')

    def test_stale_index_hidden_section_restricted_text_and_capacity(self):
        lua = mail_client()
        lua.execute('''
            ns.LoreSettings.Set('autoRecordMail',true)
            ns.SetFieldbookSectionEnabled('lore',false);open(1);click()
            assert(not button:IsShown() and not next(j.entries))
            mail[1].body=secret;ns.SetFieldbookSectionEnabled('lore',true)
            assert(button:IsShown() and not button:IsEnabled() and not next(j.entries))
            mail[1].body='Public text';mail[1].sender=secret;OpenMailFrame:Update()
            assert(not button:IsEnabled() and not next(j.entries))
            open(3);assert(not button:IsEnabled())
            OpenMailFrame:Hide();OpenMailFrame:Update();assert(not next(j.entries))
            L.MAX_ARCHIVE_BYTES=8;open(2)
            assert(#messages==1 and messages[1]:find('full') and not next(j.entries))
            OpenMailFrame:Update();assert(#messages==1)
            L.MAX_ARCHIVE_BYTES=33554432;click();assert(#j:List()==1)
        ''')


if __name__ == '__main__':
    unittest.main()
