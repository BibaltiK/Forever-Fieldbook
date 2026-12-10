"""Exercise both settings surfaces against the same full-TOC Lua client."""
import unittest

from test_player_names_preservation import full_client


def settings_client(saved="{version=1}"):
    lua = full_client(saved, initialize=False)
    lua.execute("""
        Settings={}; panels={}; registrations=0
        function Settings.RegisterCanvasLayoutCategory(panel,name)
            assert(not root);root={name=name,children={}}
            function root:SetExpanded(value) self.expanded=value end
            panels[name]=panel
            return root
        end
        function Settings.RegisterCanvasLayoutSubcategory(parent,panel,name)
            assert(parent==root and not panels[name])
            table.insert(root.children,name);panels[name]=panel
            return {name=name}
        end
        function Settings.RegisterAddOnCategory(category)
            assert(category==root);registrations=registrations+1
        end
        function openPage(name)
            if activeCanvas then activeCanvas:Hide() end
            activeCanvas=assert(panels[name])
            function activeCanvas:GetFrameStrata() return 'HIGH' end
            activeCanvas:Show();activeCanvas.scripts.OnShow(activeCanvas)
            return activeCanvas
        end
        function openBookOptions()
            shell:ShowSection('bestiary')
            local page=shell.sections.bestiary.pages.options
            page:Show();page.scripts.OnShow(page)
            return page
        end
        function click(check,value)
            check:SetChecked(value);check.scripts.OnClick(check)
        end
        -- Native sliders dispatch OnValueChanged for programmatic SetValue too.
        local create=CreateFrame
        function CreateFrame(kind,name,parent,template)
            local frame=create(kind,name,parent,template)
            if template=='OptionsSliderTemplate' then
                function frame:SetValue(value)
                    if self.value==value then return end
                    self.value=value
                    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self,value) end
                end
            end
            return frame
        end
        StaticPopupDialogs={};YES='Yes';NO='No'
        mainEvent(main,'ADDON_LOADED','AzerothFieldbook')
        local _,book=debug.getupvalue(AzerothFieldbookNextEntry,1)
        shell=book:GetShell()
    """)
    return lua


class AddonSettingsTests(unittest.TestCase):
    def test_registration_and_control_parity_before_first_book_open(self):
        lua = settings_client("{version=1,darkMode=true,autoLockKills=17,"
                              "sectionVisibility={lore=false},accountTrackingSections={atlas=false}}")
        lua.execute("""
            assert(root.name=='Azeroth Fieldbook Rework' and root.expanded)
            assert(table.concat(root.children,',')=='General,Journals,Data')
            ns.RegisterFieldbookSettings(shell.options);assert(registrations==1)
            for _,panel in pairs(panels) do assert(not panel.scroll) end

            local before=capture()
            local tabs=openPage(root.name)
            for _,id in ipairs(shell.order) do assert(tabs.sectionVisibility[id]:GetChecked()==(id~='lore')) end
            assert(#shell.order==8 and not tabs.darkMode)
            for _,name in ipairs(root.children) do openPage(name) end
            assert(panels.General.darkMode:GetChecked() and panels.Journals.autoLockKills:GetText()=='17')
            assert(not panels.Data.trackingSections.atlas:GetChecked())
            assert(not panels.Journals.sectionVisibility and not panels.Data.sectionVisibility)
            assert(not shell:GetFrame(),'browsing addon settings built the book')
            unchanged(before,'reading all settings')

            local book=openBookOptions()
            local kinds={CheckButton=true,EditBox=true,Slider=true,Button=true}
            for _,name in ipairs(root.children) do
                book.tabs[name].scripts.OnClick()
                for key,control in pairs(book) do
                    if type(control)=='table' and kinds[control.kind] and control.parent
                        and control.parent.parent==book.scroll then
                        local copy=panels[name][key]
                        assert(control:IsShown()==(copy~=nil),name..' / '..key)
                        if copy then assert(copy~=control and copy:IsShown(),key) end
                    end
                end
                for _,id in ipairs(shell.order) do
                    assert(book.sectionVisibility[id]:IsShown()==(name=='Journals'),id)
                end
            end
            local count=#objects
            for _,name in ipairs(root.children) do openPage(name) end
            assert(#objects==count,'reopening categories duplicated controls')
        """)

    def test_edits_propagate_without_reopening_or_replaying_setters(self):
        lua = settings_client()
        lua.execute("""
            local general=openPage('General')
            general.backgroundBrightness:SetValue(0.75)
            assert(AzerothFieldbookDB.backgroundBrightness==0.75 and not shell:GetFrame())

            local book=openBookOptions()
            assert(book.backgroundBrightness:GetValue()==0.75)
            local journal=shell.options.journal
            local setBrightness=journal.SetBackgroundBrightness
            local writes=0
            function journal:SetBackgroundBrightness(value)
                writes=writes+1;setBrightness(self,value)
            end
            book.backgroundBrightness:SetValue(1.25)
            assert(general.backgroundBrightness:GetValue()==1.25 and writes==1)
            general.backgroundBrightness:SetValue(0.9)
            assert(book.backgroundBrightness:GetValue()==0.9 and writes==2)
            click(general.darkMode,true);assert(book.darkMode:GetChecked() and journal:GetDarkMode())
            click(book.darkMode,false);assert(not general.darkMode:GetChecked() and not journal:GetDarkMode())

            general.uiScale:SetValue(0.8)
            assert(book.uiScale:GetValue()==1 and journal:GetUIScale()==1)
            general.uiScale.scripts.OnMouseUp()
            assert(book.uiScale:GetValue()==0.8 and journal:GetUIScale()==0.8)
            book.uiScaleReset.scripts.OnClick();assert(general.uiScale:GetValue()==1)
            general.textSize:SetValue(2)
            assert(book.textSize:GetValue()==2 and book.textSizeReload.enabled and general.textSizeReload.enabled)
            book.textSizeReset.scripts.OnClick()
            assert(general.textSize:GetValue()==0 and not general.textSizeReload.enabled)

            local journals=openPage('Journals')
            book.tabs.Journals.scripts.OnClick()
            local edit=book.autoLockKills
            edit:SetText('23')
            click(journals.autoArchiveLore,false)
            assert(not book.autoArchiveLore:GetChecked() and edit:GetText()=='23')
            edit.scripts.OnEditFocusLost(edit)
            assert(journals.autoLockKills:GetText()=='23' and journal:GetAutoLockKills()==23)
            click(journals.autoLockEnabled,false)
            assert(not book.autoLockKills.enabled and not journals.autoLockKills.enabled)
            book.annalsReloadReminder.scripts.OnClick()
            assert(journals.annalsReloadReminder:GetText()=='Reload reminder: 90 minutes')

            local data=openPage('Data')
            book.tabs.Data.scripts.OnClick()
            click(data.trackingSections.atlas,false)
            assert(not book.trackingSections.atlas:GetChecked())
            assert(book.trackingSections.atlas.status:GetText()=='Pending reload')
            assert(book.trackingReload:GetText()==data.trackingReload:GetText())
            click(book.trackingSections.atlas,true)
            assert(data.trackingSections.atlas:GetChecked() and data.trackingSections.atlas.status:GetText()=='Account-wide')
            assert(writes==2,'refreshing other settings replayed the brightness setter')
        """)

    def test_all_hidden_tabs_are_recoverable_from_either_menu(self):
        lua = settings_client()
        lua.execute("""
            local rootPanel=openPage(root.name)
            for _,id in ipairs(shell.order) do click(rootPanel.sectionVisibility[id],false) end
            assert(#shell:GetVisibleSections()==0 and not shell:GetFrame())
            shell:Toggle();shell:TogglePage('options')
            local book=shell.sections.bestiary.pages.options
            book.scripts.OnShow(book);book.tabs.Journals.scripts.OnClick()
            for _,id in ipairs(shell.order) do assert(not book.sectionVisibility[id]:GetChecked()) end
            click(book.sectionVisibility.bestiary,true)
            assert(rootPanel.sectionVisibility.bestiary:GetChecked() and shell:IsSectionShown('bestiary'))
            click(rootPanel.sectionVisibility.annals,true)
            assert(book.sectionVisibility.annals:GetChecked() and #shell:GetVisibleSections()==2)
        """)

    def test_data_actions_share_backups_and_reset_confirmations(self):
        lua = settings_client()
        lua.execute("""
            local general=openPage('General')
            click(general.darkMode,true)
            local data=openPage('Data')
            data.backupButton.scripts.OnClick()
            assert(AzerothFieldbookBackups:IsShown() and AzerothFieldbookBackups.strata=='HIGH')
            local book=openBookOptions()
            local archive=shell.options.journal:GetBackups()
            assert(#archive.saved==1)
            local window=AzerothFieldbookBackups
            window:Hide();book.tabs.Data.scripts.OnClick();book.restoreButton.scripts.OnClick()
            assert(window==AzerothFieldbookBackups and window:IsShown() and window.strata=='MEDIUM' and #archive.saved==1)
            window:Hide();data.fieldbookBackups.scripts.OnClick()
            assert(AzerothFieldbookWholeBackups:IsShown() and AzerothFieldbookWholeBackups.strata=='HIGH')
            AzerothFieldbookWholeBackups:Hide()

            local shown
            function StaticPopup_Show(key) shown=key end
            data.resetBestiary.scripts.OnClick()
            assert(shown=='AZEROTHFIELDBOOK_BESTIARY_RESET_CONFIRM' and book.darkMode:GetChecked())
            StaticPopupDialogs[shown].OnAccept()
            assert(not book.darkMode:GetChecked() and not general.darkMode:GetChecked())
            local resets=0
            ns.FieldbookBackups.StageFullReset=function() resets=resets+1 end
            data.fullReset.scripts.OnClick()
            assert(shown=='AZEROTHFIELDBOOK_FULL_RESET_REVIEW' and resets==0)
            StaticPopupDialogs[shown].OnAccept()
            assert(shown=='AZEROTHFIELDBOOK_FULL_RESET_CONFIRM' and resets==0)
            StaticPopupDialogs[shown].OnAccept();assert(resets==1)
        """)


if __name__ == '__main__':
    unittest.main()
