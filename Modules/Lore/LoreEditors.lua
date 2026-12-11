local _, ns = ...
local Tr=ns.Tr
local L,U=ns.Lore,ns.AtlasUI
local kindNames={writing=Tr("Writing"),landmark=Tr("Landmark"),person=Tr("Person"),mystery=Tr("Mystery")}
local statuses={open=Tr("Open"),investigating=Tr("Investigating"),resolved=Tr("Resolved by me")}
local function tags(text)
    local out={};for tag in (text or ""):gmatch("[^,]+") do tag=tag:match("^%s*(.-)%s*$");if tag~="" then out[#out+1]=tag end end;return out
end
function L.InstallEditors(c)
    local j,state=c.journal,c.state
    function c:ClosePanel()
        for _,p in pairs(self.panels) do
            if p:IsShown() and p.StoreDraft then p:StoreDraft() end
            p:Hide();for _,input in ipairs(p.inputs or {}) do input:ClearFocus() end
        end
        self.panel=nil;self.main:Show();self:Refresh()
    end
    function c:Panel(key,title)
        self:ClosePanel();local p=self.panels[key]
        if not p then p=U.Panel(self.frame,self.shell,title,function() c:ClosePanel() end);self.panels[key]=p end
        p.title:SetText(title);p.message:SetText("");self.main:Hide();self.panel=p;p:Show();return p
    end
    function c:Edit(kind,id)
        local e=id and j:Get(id);if id and not e then return end
        kind=e and e.kind or kind
        if not kindNames[kind] then return end
        local p=self:Panel("edit",e and string.format(Tr("Edit %s"),kindNames[kind]) or string.format(Tr("Record %s"),kindNames[kind]))
        if not p.name then
            p.scroll,p.body=U.Scroll(p,24,-56,810,505);local b=p.body
            p.name=U.Field(b,Tr("Title (original source title is preserved)"),2,0,382,200)
            p.subtype=U.Field(b,Tr("Subtype / person's title (optional)"),424,0,370,80)
            p.tags=U.Field(b,Tr("Tags (comma separated)"),2,-61,382,1000)
            p.revisit=U.Check(b,Tr("Revisit / follow up"),424,-77,320,function() end)
            U.Label(b,Tr("Description / your observations (private)"),2,-125,382,"GameFontNormalSmall")
            p.description=U.TextArea(b,7,-151,353,144,16000)
            U.Label(b,Tr("Personal notes (private)"),424,-125,370,"GameFontNormalSmall")
            p.notes=U.TextArea(b,429,-151,340,144,32000)
            p.theoryLabel=U.Label(b,Tr("Working theory (private)"),2,-320,382,"GameFontNormalSmall")
            p.theory,p.theoryScroll=U.TextArea(b,7,-346,353,112,16000)
            p.nextLabel=U.Label(b,Tr("Next step (private)"),424,-320,370,"GameFontNormalSmall")
            p.nextStep,p.nextScroll=U.TextArea(b,429,-346,340,112,4000)
            p.status=U.MenuButton(b,Tr("Open"),2,-484,382,function(button)
                c:Menu(button,function(_,root) for _,key in ipairs({"open","investigating","resolved"}) do
                    root:CreateButton(statuses[key],function() p.statusID=key;p.status:SetText(statuses[key]) end)
                end end)
            end)
            p.hint=U.Label(b,"",2,-324,792,"GameFontHighlightSmall")
            p.inputs={p.name,p.subtype,p.tags,p.description,p.notes,p.theory,p.nextStep};p.drafts={}
            function p:StoreDraft()
                if not self.key then return end
                self.drafts[self.key]={title=self.name:GetText(),subtype=self.subtype:GetText(),tags=tags(self.tags:GetText()),
                    revisit=self.revisit:GetChecked()==true,description=self.description:GetText(),notes=self.notes:GetText(),
                    theory=self.theory:GetText(),nextStep=self.nextStep:GetText(),status=self.statusID}
            end
            p.save=U.Button(p,Tr("Save entry"),24,-571,180,function()
                p:StoreDraft();local fields=p.drafts[p.key];local saved,err
                if p.entryID then saved,err=j:Update(p.entryID,fields) else saved,err=j:Create(p.kind,fields) end
                if not saved then p.message:SetText(L.Safe(err or Tr("Entry could not be saved.")));return end
                local id=p.entryID or saved.id
                p.drafts[p.key]=nil;p.key=nil;c:ClosePanel();c:Select(id);c:Message(Tr("Entry saved. Source text and personal interpretation remain separate."))
            end)
            U.Button(p,Tr("Discard this draft"),220,-571,180,function()
                p.drafts[p.key]=nil;p.key=nil;c:ClosePanel()
            end)
        end
        p.entryID=id;p.kind=kind;p.key=id or "new:"..kind
        local data=p.drafts[p.key] or e or {}
        p.name:SetText(data.title or "");p.subtype:SetText(data.subtype or "");p.tags:SetText(table.concat(data.tags or {},", "))
        p.revisit:SetChecked(data.revisit==true);p.description:SetText(data.description or "");p.notes:SetText(data.notes or "")
        p.theory:SetText(data.theory or "");p.nextStep:SetText(data.nextStep or "");p.statusID=data.status or "open"
        p.status:SetText(statuses[p.statusID] or Tr("Open"))
        local mystery=kind=="mystery"
        for _,control in ipairs({p.theoryLabel,p.nextLabel,p.status}) do control:SetShown(mystery) end
        p.theoryScroll:SetShown(mystery);p.nextScroll:SetShown(mystery)
        p.hint:SetShown(not mystery);p.hint:SetText(kind=="writing" and Tr("Preserve source text with Add passage / transcription after saving. Editing this title changes your label, not the original title or captured pages.") or
            kind=="landmark" and Tr("Add locations after saving. Your observation position and the landmark's position are distinct. No Atlas discovery is created.") or
            Tr("Record a supported NPC or save its displayed passage from the catalogue. Manual records preserve only what you enter."))
        p.body:SetHeight(mystery and 523 or 430);p.scroll:SetVerticalScroll(0)
        if mystery then p.message:SetText(Tr("Resolved by me records your conclusion; it does not establish canonical truth. You can reopen this mystery.")) end
    end
    function c:Passage()
        local e=j:Get(state.selected);if not e then return end
        local p=self:Panel("passage",Tr("Add source / observation / interpretation"))
        if not p.raw then
            p.source=U.Field(p,Tr("Source / speaker / description"),24,-58,806,200)
            p.nature=U.MenuButton(p,Tr("Preserved source text"),24,-118,380,function(button)
                c:Menu(button,function(_,root) for _,row in ipairs({{"source",Tr("Preserved source text")},{"observation",Tr("Direct observation")},{"account",Tr("Reported account")},{"interpretation",Tr("Personal interpretation")}}) do
                    root:CreateButton(row[2],function() p.natureID=row[1];p.nature:SetText(row[2]) end)
                end end)
            end)
            U.Label(p,Tr("Manual transcription is labelled as manually recorded. Preserve corrections as a new passage; captured originals stay unchanged."),24,-156,805,"GameFontHighlightSmall")
            -- Unlimited edit buffer: validation refuses oversized source text instead
            -- of silently cutting a pasted transcription at the widget limit.
            p.raw=U.TextArea(p,29,-205,778,330,0)
            p.inputs={p.source,p.raw};p.drafts={};p.natureID="source"
            function p:StoreDraft()
                if self.entryID then self.drafts[self.entryID]={raw=self.raw:GetText(),source=self.source:GetText(),nature=self.natureID} end
            end
            p.save=U.Button(p,Tr("Save manual passage"),24,-571,240,function()
                local result,err=j:AddPassage(p.entryID,{raw=p.raw:GetText(),source=p.source:GetText(),origin="manual",nature=p.natureID,method="manual"})
                if not result then p.message:SetText(L.Safe(err or Tr("Passage could not be saved.")));return end
                p.drafts[p.entryID]=nil;p.entryID=nil;c:ClosePanel();c:Message(Tr("Manual passage saved separately from captured evidence."))
            end)
            U.Button(p,Tr("Discard this draft"),282,-571,220,function() p.drafts[p.entryID]=nil;p.entryID=nil;c:ClosePanel() end)
        end
        p.entryID=e.id;local d=p.drafts[e.id] or {}
        p.source:SetText(d.source or e.sourceTitle or j:Title(e));p.raw:SetText(d.raw or "");p.natureID=d.nature or "source"
        p.nature:SetText(({source=Tr("Preserved source text"),observation=Tr("Direct observation"),account=Tr("Reported account"),interpretation=Tr("Personal interpretation")})[p.natureID])
    end
    function c:Translation()
        local e=j:Get(state.selected);if not e then return end
        local reading=state.reading[e.id];local selected
        for _,row in ipairs(self:Sources(e)) do if reading and row.id==reading.source then selected=row;break end end
        local source=selected and selected.page
        if not source or source.nature~='source' or source.private or not L.Text(L.Plain(source.raw or ''),L.MAX_PAGE_BYTES) then
            self:Message(Tr('Choose a nonempty source page or source passage in the reader, then Add translation.'));return
        end
        local p=self:Panel('translation',Tr('Translate selected source'))
        if not p.raw then
            p.context=U.Label(p,'',24,-57,800,'GameFontHighlightSmall')
            p.from=U.Field(p,Tr('Original language (enter Unknown if uncertain)'),24,-104,385,80)
            p.to=U.Field(p,Tr('Translation language'),446,-104,385,80)
            U.Label(p,Tr('Original text — preserved with your translation'),24,-170,800,'GameFontNormalSmall')
            p.original=U.ReadArea(p,29,-192,778,112)
            U.Label(p,Tr('Your translation / readable transcription'),24,-323,450,'GameFontNormalSmall')
            p.captured=U.MenuButton(p,Tr('Use captured text…'),540,-313,290,function(button)
                c:Menu(button,function(_,root)
                    root:SetScrollMode(400);local found=false
                    for _,entry in ipairs(j:List({kind='writing'})) do
                        if entry.sourceTitle==p.originalDetails.sourceTitle or j:Title(entry)==p.originalDetails.sourceTitle then
                            local keys={};for key,page in pairs(entry.pages) do if page.origin=='captured' then keys[#keys+1]=key end end
                            table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
                            for _,key in ipairs(keys) do
                                local page=entry.pages[key];local raw=page.raw
                                if raw~=p.originalDetails.sourceRaw and L.Plain(raw):find('%S') then
                                    found=true
                                    root:CreateButton(L.Safe(string.format(Tr('%s • page %s • %s'),j:Title(entry),tostring(page.number or '?'),L.Plain(raw):sub(1,90))),function()
                                        p.raw:SetText(L.Plain(raw));p.message:SetText(Tr('Captured text copied into this draft. Check the page and language before saving the translation.'))
                                    end)
                                end
                            end
                        end
                    end
                    if not found then root:CreateTitle(Tr('No different captured text for this title.'));root:CreateTitle(Tr('Open the readable source yourself, or enter a transcription.')) end
                end)
            end)
            p.raw=U.TextArea(p,29,-348,778,180,0)
            p.inputs={p.from,p.to,p.raw};p.drafts={}
            function p:StoreDraft()
                if self.key then self.drafts[self.key]={raw=self.raw:GetText(),from=self.from:GetText(),to=self.to:GetText()} end
            end
            p.save=U.Button(p,Tr('Save translation'),24,-571,220,function()
                local t=L.Copy(p.originalDetails);t.fromLanguage=p.from:GetText();t.toLanguage=p.to:GetText()
                local result,err=j:AddPassage(p.entryID,{raw=p.raw:GetText(),origin='manual',nature='translation',method='manual',
                    source=t.sourceTitle,sourceTitle=t.sourceTitle,translation=t,private=false})
                if not result then p.message:SetText(L.Safe(err or Tr('Translation could not be saved.')));return end
                p.drafts[p.key]=nil;p.key=nil;c:ClosePanel();c:Select(p.entryID);c:Page(0,'passage:'..result.id)
                c:Message(Tr('Translation saved. Share > Export report > Local sources includes it. The recipient can attach it to their original entry.'))
            end)
            U.Button(p,Tr('Discard this draft'),260,-571,220,function() p.drafts[p.key]=nil;p.key=nil;c:ClosePanel() end)
        end
        p.entryID=e.id;p.key=e.id..':'..selected.id
        local title=source.sourceTitle
        if not title or title=='' then title=selected.report and selected.report.sourceTitle or e.sourceTitle end
        if not title or title=='' then title=j:Title(e) end
        p.originalDetails={translator=L.Player(),sourceTitle=title,sourceRaw=source.raw,page=source.number or selected.number}
        local d=p.drafts[p.key] or {}
        p.from:SetText(d.from or '');p.to:SetText(d.to or 'Common');p.raw:SetText(d.raw or '')
        p.context:SetText(L.Safe(string.format(Tr('%s • %s\nTranslation by %s. Enter readable text or choose your captured version.'),title,selected.label,p.originalDetails.translator)))
        p.original:SetText(L.Plain(source.raw),true)
        p.message:SetText(Tr('Saved as a shareable player contribution, with its original text. It does not replace the source or verify the translation.'))
    end
    function c:Location(index,placed)
        local e=j:Get(state.selected);if not e then return end
        local existing=index and L.VisibleLocations(e)[index]
        local p=self:Panel("location",existing and Tr("Location details") or Tr("Add a location"))
        if not p.zone then
            p.meaning=U.MenuButton(p,Tr("Observation position"),24,-66,385,function(button)
                c:Menu(button,function(_,root) for _,key in ipairs({"observation","landmark","read","encounter","found","reported","mentioned"}) do
                    root:CreateButton(L.locationLabels[key],function()
                        p.meaningID=key;p.meaning:SetText(L.locationLabels[key])
                        if key=='mentioned' then p.x:SetText('');p.y:SetText('') end
                    end)
                end end)
            end)
            p.zone=U.Field(p,Tr("Zone"),24,-113,385,160);p.subzone=U.Field(p,Tr("Subzone / area"),446,-113,385,160)
            p.mapID=U.Field(p,Tr("Map ID (optional)"),24,-182,385,12)
            p.x=U.Field(p,Tr("X % (optional)"),446,-182,178,12);p.y=U.Field(p,Tr("Y % (optional)"),650,-182,178,12)
            p.label=U.Field(p,Tr("Location context / explanation"),24,-255,806,1000)
            p.current=U.Button(p,Tr("Use current observation position"),24,-330,385,function()
                p:Fill(L.CurrentLocation("observation"));p.message:SetText(Tr("This is the player's observation position. Choose Landmark position only after deliberately placing it."))
            end)
            p.clear=U.Button(p,Tr("Leave coordinates unknown"),446,-330,385,function() p.x:SetText("");p.y:SetText("") end)
            U.Label(p,Tr("Read here means where a text was opened. Found here requires an established acquisition location. Places merely mentioned remain text without invented coordinates. To place a landmark deliberately, close this form, use Location view and Place on map."),24,-389,800,"GameFontHighlight")
            p.inputs={p.zone,p.subzone,p.mapID,p.x,p.y,p.label};p.drafts={}
            function p:Fields()
                return {meaning=self.meaningID,zone=self.zone:GetText(),subzone=self.subzone:GetText(),mapID=self.mapID:GetText(),
                    x=self.x:GetText(),y=self.y:GetText(),label=self.label:GetText()}
            end
            function p:StoreDraft() if self.key then self.drafts[self.key]=self:Fields() end end
            function p:Fill(v,draft)
                self.meaningID=v.meaning or "observation";self.meaning:SetText(L.locationLabels[self.meaningID] or self.meaningID)
                self.zone:SetText(v.zone or "");self.subzone:SetText(v.subzone or "");self.mapID:SetText(v.mapID and tostring(v.mapID) or "")
                self.x:SetText(v.x and (draft and v.x or tostring(v.x/100)) or "")
                self.y:SetText(v.y and (draft and v.y or tostring(v.y/100)) or "");self.label:SetText(v.note or v.label or "")
            end
            p.save=U.Button(p,Tr("Add location"),24,-571,220,function()
                local values=p:Fields();local x,y,err=ns.Atlas.Coordinates(values.x,values.y)
                if err then p.message:SetText(err);return end
                local mapID=tonumber(values.mapID)
                if values.mapID~="" and (not mapID or mapID<1 or mapID%1~=0) then p.message:SetText(Tr("Use a valid map ID or leave it blank."));return end
                values.x,values.y,values.mapID=x,y,mapID;values.origin="manual";values.method="manual";values.precision=x and "manual" or "unknown"
                values.note=values.label;values.label=nil
                local ok;ok,err=j:AddLocation(p.entryID,values)
                if not ok then p.message:SetText(L.Safe(err or Tr("Location could not be saved.")));return end
                p.drafts[p.key]=nil;p.key=nil;c:ClosePanel();state.location=#j:Get(p.entryID).locations;state.mapID=mapID;c:Refresh()
            end)
            p.remove=U.Button(p,Tr("Remove location…"),262,-571,220,function()
                c:Confirm(Tr("Remove location"),Tr("Remove this location? Preserved text and other locations remain."),function()
                    return j:RemoveLocation(p.entryID,p.locationID)
                end)
            end)
        end
        p.entryID=e.id;p.index=index;p.locationID=existing and existing.id;p.key=e.id..":"..tostring(index or "new")
        local draft=not placed and p.drafts[p.key] or nil
        p:Fill(placed or draft or existing or L.CurrentLocation("observation"),type(draft)=='table')
        p.save:SetShown(not existing);p.remove:SetShown(existing~=nil and not existing.reported)
        for _,control in ipairs({p.meaning,p.zone,p.subzone,p.mapID,p.x,p.y,p.label,p.current,p.clear}) do control:SetEnabled(not existing) end
        if existing then p.message:SetText(existing.reported and Tr("Received location claim. It is kept with its report, separate from your own observations.") or Tr("Original location evidence is retained. Add an adjusted location separately or remove a mistaken location explicitly.")) end
    end
    function c:Confirm(title,description,action)
        local p=self:Panel("confirm",title)
        if not p.description then
            p.description=U.Label(p,"",24,-78,800,"GameFontHighlight");p.description:SetWordWrap(true);p.description:SetSpacing(5)
            p.accept=U.Button(p,Tr("Confirm"),24,-571,200,function()
                local ok,err=p.action();if ok then c:ClosePanel();c:Refresh() else p.message:SetText(L.Safe(err or Tr("Could not complete the change."))) end
            end)
        end
        p.description:SetText(L.Safe(description));p.action=action
    end
    function c:Relationships()
        local e=j:Get(state.selected);if not e then return end
        local p=self:Panel("links",Tr("Related entries — references keep their own records"))
        if not p.search then
            p.search=U.Search(p,29,-77,794,200)
            p.reason=U.Field(p,Tr("Connection (optional): mentions the same emblem, conflicting account…"),24,-119,804,500)
            p.mode=U.Button(p,Tr("Show linked only"),24,-184,220,function() p.linked=not p.linked;p.offset=0;p:Render() end)
            p.rows={};p.inputs={p.search,p.reason}
            for i=1,6 do
                local row=U.Button(p,"",24,-225-(i-1)*46,576,function() end);row:SetHeight(40)
                row.open=U.Button(p,Tr("Open"),614,-230-(i-1)*46,98,function()
                    if row.data then local ok,err=c.references:Open(row.data);if not ok then p.message:SetText(L.Safe(err)) end end
                end)
                row.action=U.Button(p,Tr("Link"),723,-230-(i-1)*46,106,function()
                    local d=row.data;if not d then return end;local ok,err
                    if d.index then ok,err=j:RemoveLink(p.entryID,d.key,d.section)
                    else ok,err=j:AddLink(p.entryID,{section=d.section,id=d.key,label=d.name,explanation=p.reason:GetText()}) end
                    if not ok then p.message:SetText(L.Safe(err or Tr("Could not update relationship."))) end
                    p:Render()
                end)
                p.rows[i]=row
            end
            p.previous=U.Button(p,Tr("Previous"),24,-521,140,function() p.offset=math.max(0,p.offset-6);p:Render() end)
            p.next=U.Button(p,Tr("Next"),178,-521,140,function() p.offset=p.offset+6;p:Render() end)
            p.count=U.Label(p,"",340,-527,487,"GameFontHighlightSmall")
            function p:Render()
                local entry=j:Get(self.entryID);if not entry then return end
                local rows={};local query=self.search:GetText():lower()
                if self.linked then
                    for i,v in ipairs(entry.links or {}) do
                        local current,title=c.references:Resolve(v)
                        if ((v.label or "").." "..(v.explanation or "").." "..title):lower():find(query,1,true) then
                            local row=L.Copy(v);row.key=v.id;row.name=v.label;row.reason=v.explanation
                            row.index=i;row.title=title;row.missing=current.missing;rows[#rows+1]=row
                        end
                    end
                else
                    rows=c.references:List(query,self.entryID)
                    for _,row in ipairs(rows) do for index,v in ipairs(entry.links or {}) do
                        if v.section==row.section and v.id==row.key then row.index=index;row.reason=v.explanation end
                    end end
                end
                self.offset=math.max(0,math.min(self.offset,math.floor(math.max(0,#rows-1)/6)*6))
                for i,row in ipairs(self.rows) do
                    local d=rows[self.offset+i];row.data=d
                    row:SetShown(d~=nil);row.open:SetShown(d~=nil);row.action:SetShown(d~=nil)
                    if d then
                        row:SetText(L.Safe(d.name..(d.missing and Tr(" [unavailable]") or "").."\n"..d.title..(d.reason and d.reason~="" and " • "..d.reason or "")))
                        row.action:SetText(d.index and Tr("Unlink") or Tr("Link"))
                    end
                end
                self.mode:SetText(self.linked and Tr("Search all known entries") or Tr("Show linked only"))
                self.previous:SetEnabled(self.offset>0);self.next:SetEnabled(self.offset+6<#rows)
                self.count:SetText(string.format(Tr("%s references / matching entries"),#rows))
            end
            p.search:HookScript("OnTextChanged",function() if p.entryID then p.offset=0;p:Render() end end)
        end
        if p.entryID~=e.id then p.entryID=e.id;p.offset=0;p.linked=false;p.search:SetText("");p.reason:SetText("") end
        p:Render();p.message:SetText(Tr("Links share no ownership. Unlinking or deleting a mystery never deletes its evidence. Missing references keep their saved labels."))
    end
    function c:RemovePassage()
        local e=j:Get(state.selected);if not e then return end
        local p=self:Panel("removePassage",Tr("Remove an individual manual passage"))
        if not p.choose then
            p.choose=U.MenuButton(p,Tr("Choose a manual passage"),24,-85,790,function(button)
                c:Menu(button,function(_,root)
                    local found=false;local entry=j:Get(p.entryID)
                    for i,v in ipairs(entry and entry.passages or {}) do if v.origin=="manual" then
                        found=true;root:CreateButton(L.Safe((v.source or Tr("Manual passage")).." • "..L.Plain(v.raw or ""):sub(1,100)),function() p.passageID=v.id;p.choose:SetText(string.format(Tr("Selected manual passage %s"),i));p.confirm:SetEnabled(true) end)
                    end end
                    if not found then root:CreateTitle(Tr("No manual passages to remove")) end
                end)
            end)
            U.Label(p,Tr("Captured source text stays preserved. Remove manual annotations/transcriptions individually here, without deleting the entry or its captured evidence."),24,-155,790,"GameFontHighlight")
            p.confirm=U.Button(p,Tr("Remove selected manual passage"),24,-571,360,function()
                local ok,err=j:RemovePassage(p.entryID,p.passageID)
                if ok then c:ClosePanel() else p.message:SetText(L.Safe(err or Tr("Passage could not be removed."))) end
            end)
        end
        p.entryID=e.id;p.passageID=nil;p.choose:SetText(Tr("Choose a manual passage"));p.confirm:SetEnabled(false)
    end
end
