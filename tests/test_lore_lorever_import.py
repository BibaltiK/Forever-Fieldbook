"""Lorever archive import into Lorekeeper's Chronicle; synthetic Lorever data, no live client."""
import unittest

from ui_test_harness import new_ui_client


FIXTURE = r'''
    function fixtureCatalogue()
        return {
            medivh={'figure','Medivh',''},
            ['the-last-guardian']={'book','The Last Guardian','book'},
            ['tirisfal-glades']={'region','Tirisfal Glades',''},
            talk={'topic','Talk',''},
            twinA={'figure','Twin',''},
            twinB={'region','Twin',''},
        }
    end
    function fixture()
        return {
            settings={language='deDE'},
            localNames={deDE={medivh='Medivh DE',['the-last-guardian']='Der letzte Waechter'}},
            chars={
                ['Alice-CAMWOW EU5 Realm 3 PvE']={unlocked={medivh=100,['medivh@2']=110,['the-last-guardian']=120,['tirisfal-glades#chap']=130,talk=140}},
                ['Alice-']={unlocked={['tirisfal-glades']=150}},
                ['Alicia-REALM']={unlocked={medivh=5}},
                ['Bob-REALM']={unlocked={['bob-only']=5,medivh=6}},
            },
            texts={
                ['The Last Guardian']={pages={[1]='Page one',[3]='Page three'},count=2,at=500},
                ["Verner's Note"]={pages={[1]='A note'},count=1,at=501,mail=true,from='Verner'},
            },
            foundAt={
                ['The Last Guardian']={map=1453,x=38.5,y=62.25,zone='Sturmwind',subzone='Park',at=600},
                ['Unknown Scroll']={zone='Elwynn',subzone='',at=601},
                ['Twin']={zone='Nowhere',subzone='',at=602},
            },
        }
    end
    function snap(v,seen)
        if type(v)~='table' then return v end
        seen=seen or {}
        if seen[v] then return seen[v] end
        local out={};seen[v]=out
        for k,x in pairs(v) do out[snap(k,seen)]=snap(x,seen) end
        return out
    end
    function same(a,b)
        if type(a)~=type(b) then return false end
        if type(a)~='table' then return a==b end
        for k,v in pairs(a) do if not same(v,b[k]) then return false end end
        for k in pairs(b) do if a[k]==nil then return false end end
        return true
    end
    function countOf(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
    -- Planning always works on a copy, so a dry run never writes to the archive.
    function run(source,player,store,confirm)
        local plan=ns.LoreverImport.Plan(source,player,ns.CreateLoreJournal(snap(store)),ns.LoreverCatalogue)
        if confirm then
            local before=snap(store)
            local ok,err=ns.LoreverImport.Apply(ns.CreateLoreJournal(store),plan,store,before,1000)
            return plan,ok,err
        end
        return plan
    end
'''


def client():
    lua = new_ui_client(['AtlasJournal.lua', 'LoreJournal.lua', 'LoreverImport.lua'])
    lua.globals().playerName = 'Alice'
    lua.execute(FIXTURE)
    lua.execute('ns.LoreverCatalogue=fixtureCatalogue();store={};source=fixture()')
    return lua


class LoreverImportTests(unittest.TestCase):
    def setUp(self):
        self.lua = client()

    def test_plan_uses_only_the_importing_character_and_reports_skips(self):
        self.lua.execute('''
            local plan=run(source,'Alice',store,false)
            local keys={}
            for _,r in ipairs(plan.records) do keys[r.ref]=r end
            assert(keys['lorever:medivh'].kind=='person' and keys['lorever:medivh'].title=='Medivh DE')
            local guardian=keys['lorever:the-last-guardian']
            assert(guardian.title=='The Last Guardian' and guardian.subtype=='Book' and guardian.pages[1] and guardian.pages[3])
            assert(#guardian.locations==1)
            local landmark=keys['lorever:tirisfal-glades']
            assert(landmark.kind=='landmark' and landmark.parts['tirisfal-glades#chap']==130 and landmark.parts['tirisfal-glades']==150)
            local mail=keys["lorever:text:verner's note"]
            assert(mail.sourceKind=='mail' and mail.sourceName=='Verner' and mail.subtype=='Mail')
            assert(keys['lorever:text:unknown scroll']==nil,'a place without text is not a writing')
            assert(keys['lorever:text:twin']==nil,'a writing without text is not imported')
            assert(keys['lorever:bob-only']==nil,'other characters are not imported')
            assert(plan.report.created==4 and plan.report.merged==0)
            assert(plan.report.topics==1 and plan.report.unknown==0 and plan.report.ambiguous==1)
            assert(plan.report.emptyWritings==2 and plan.report.locations==1,plan.report.emptyWritings..'/'..plan.report.locations)
            assert(keys['lorever:medivh'].parts.medivh==100 and keys['lorever:medivh'].parts['medivh@2']==110)
            assert(next(store)==nil,'planning must not write')
        ''')

    def test_discovered_writing_without_text_is_not_imported(self):
        self.lua.execute('''
            source.texts={};source.foundAt={}
            local plan=run(source,'Alice',store,true)
            assert(plan.report.emptyWritings==1 and plan.report.created==2,plan.report.emptyWritings..'/'..plan.report.created)
            local j=ns.CreateLoreJournal(store)
            for _,e in ipairs(j:List({kind='writing'})) do assert(false,'no writing without text: '..e.title) end
        ''')

    def test_two_titles_for_one_writing_count_copies_and_keep_the_first_text(self):
        self.lua.execute('''
            source.texts['Der letzte Waechter']={pages={[1]='Page one',[3]='Different three'},count=2,at=499}
            local plan=run(source,'Alice',store,false)
            assert(plan.report.duplicates==1 and plan.report.conflicts==1,plan.report.duplicates..'/'..plan.report.conflicts)
            local guardian
            for _,r in ipairs(plan.records) do if r.ref=='lorever:the-last-guardian' then guardian=r end end
            assert(guardian.pages[3].raw=='Different three','sorted titles make the kept text deterministic')
        ''')

    def test_other_character_imports_only_its_own_discoveries(self):
        self.lua.execute('''
            local plan=run(source,'Bob',store,false)
            assert(plan.report.unknown==1,'bob-only is not in the catalogue')
            local medivh
            for _,r in ipairs(plan.records) do if r.catalogueID=='medivh' then medivh=r end end
            assert(medivh and medivh.parts.medivh==6 and countOf(medivh.parts)==1)
        ''')

    def test_apply_writes_entries_pages_locations_and_is_idempotent(self):
        self.lua.execute('''
            local plan,ok,err=run(source,'Alice',store,true)
            assert(ok,err)
            local j=ns.CreateLoreJournal(store)
            local guardian
            for _,e in ipairs(j:List({kind='writing'})) do if e.importedFrom=='lorever:the-last-guardian' then guardian=e end end
            assert(guardian and guardian.origin=='imported' and guardian.pages[1].raw=='Page one' and guardian.pages[3].raw=='Page three')
            assert(guardian.pages[1].origin=='imported' and guardian.pages[1].method=='reported' and guardian.pages[1].nature=='source')
            local loc=guardian.locations[1]
            assert(loc.mapID==1453 and loc.x==3850 and loc.y==6225 and loc.origin=='imported' and loc.precision=='player' and loc.meaning=='found-here')
            local medivh
            for _,e in ipairs(j:List({kind='person'})) do if e.importedFrom=='lorever:medivh' then medivh=e end end
            assert(medivh and medivh.parts.medivh==100 and medivh.parts['medivh@2']==110)
            local mail
            for _,e in ipairs(j:List({kind='writing'})) do if e.sourceKind=='mail' then mail=e end end
            assert(mail and mail.sourceName=='Verner')
            assert(countOf(store.entries)==4,'four new entries, got '..countOf(store.entries))
            assert(store.loreverImport and store.loreverImport.created==4)
            local again=run(source,'Alice',store,false)
            assert(again.report.created==0 and again.report.merged==4 and again.report.newPages==0 and again.report.newParts==0 and again.report.locations==1)
            local _,ok2,err2=run(source,'Alice',store,true)
            assert(ok2,err2)
            assert(countOf(store.entries)==4,'a repeat import must not duplicate entries')
            for id,e in pairs(store.entries) do assert(ns.Lore.ValidateEntry(e,id),'every imported entry stays valid') end
        ''')

    def test_matching_manual_entry_is_merged_and_keeps_annotations(self):
        self.lua.execute('''
            local j=ns.CreateLoreJournal(store)
            local manual=assert(j:Create('writing',{title='The Last Guardian',notes='my own note'}))
            local _,ok,err=run(source,'Alice',store,true)
            assert(ok,err)
            local kept=ns.CreateLoreJournal(store)
            local same=0
            for _,e in pairs(store.entries) do if e.title=='The Last Guardian' then same=same+1 end end
            assert(same==1,'the manual entry absorbs the Lorever record')
            local e=kept:Get(manual.id)
            assert(e.notes=='my own note' and e.origin=='manual' and e.pages[1].raw=='Page one')
            assert(e.importedFrom==nil and e.locations[1] and e.locations[1].origin=='imported')
        ''')

    def test_failure_restores_the_store_exactly(self):
        self.lua.execute('''
            local before=snap(store)
            source.texts['Huge']={pages={[1]=string.rep('x',131073)},count=1,at=700}
            local _,ok,err=run(source,'Alice',store,true)
            assert(not ok and err and err:find('128 KiB',1,true),tostring(err))
            assert(same(before,store),'a failed import leaves the store exactly as it was')
        ''')

    def test_lorever_source_is_never_changed(self):
        self.lua.execute('''
            local before=snap(source)
            run(source,'Alice',store,true)
            assert(same(before,source),'Lorever data must stay unchanged')
        ''')

    def test_run_plans_then_confirms_with_chat_lines(self):
        self.lua.execute('''
            LoreverDB=fixture();ForeverFieldbookLoreDB={}
            UnitName=function() return 'Alice' end
            local lines=ns.LoreverImport.Run(false)
            assert(lines[1]:find('4 entries new',1,true),lines[1])
            assert(lines[2]:find('1 topics',1,true),lines[2])
            assert(lines[#lines]:find('Nothing has been written',1,true))
            assert(next(ForeverFieldbookLoreDB)==nil,'dry run leaves the character archive untouched')
            local done=ns.LoreverImport.Run(true)
            assert(done[3]:find('Imported into the',1,true) and done[3]:find(': 4 entries new',1,true),done[3])
            assert(countOf(ForeverFieldbookLoreDB.entries)==4)
        ''')

    def test_import_follows_the_selected_chronicle_storage(self):
        self.lua.execute('''
            LoreverDB=fixture();ForeverFieldbookLoreDB={}
            UnitName=function() return 'Alice' end
            accountStore={}
            ns.SelectSectionStorage=function(section,personal) assert(section=='lore');return accountStore end
            local lines=ns.LoreverImport.Run(true)
            assert(lines[1]:find('into the',1,true) and lines[#lines]:find('Imported into the',1,true),lines[#lines])
            assert(countOf(accountStore.entries)==4,'the account-wide archive receives the import')
            assert(ForeverFieldbookLoreDB.entries==nil,'the character archive is not written when account-wide storage is selected')
        ''')

    def test_missing_lorever_data_writes_nothing(self):
        self.lua.execute('''
            LoreverDB=nil;ForeverFieldbookLoreDB={}
            local lines=ns.LoreverImport.Run(true)
            assert(lines[1]:find('not loaded',1,true))
            assert(next(ForeverFieldbookLoreDB)==nil)
        ''')


class LoreverCatalogueTests(unittest.TestCase):
    def test_generated_catalogue_is_titles_and_ids_only(self):
        lua = new_ui_client(['LoreverCatalogue.lua'])
        lua.execute('''
            local c=ns.LoreverCatalogue
            local n=0 for _ in pairs(c) do n=n+1 end
            assert(n>2000,'catalogue has '..n)
            assert(c.medivh[1]=='figure' and c.medivh[2]=='Medivh')
            assert(c['the-last-guardian'][1]=='book' and c['the-last-guardian'][3]=='book')
            assert(c.talk==nil or c.talk[1]=='topic')
        ''')


if __name__ == '__main__':
    unittest.main()
