"""WoW Forever Diary herbs into the Gatherer's Compendium; synthetic diary data, no live client."""
import unittest

from ui_test_harness import new_ui_client


FIXTURE = r'''
    function diary(name)
        return {
            name=name,
            zoneMaps={['Dun Morogh']=1426,['Sturmwind']=1453},
            gather={
                [1426]={
                    {t=100,k='herb',item='Friedensblume',x=0.5,y=0.4},
                    {t=110,k='herb',item='Friedensblume',x=0.5001,y=0.4},
                    {t=120,k='herb',item='Erdwurzel',x=0.2,y=0.3},
                    {t=130,k='fish',item='Roher Fisch',x=0.1,y=0.1},
                    {k='herb',item='Ohne Zeit',x=0.1,y=0.1},
                },
                [1453]={{t=200,k='herb',item='Friedensblume',x=0.7,y=0.7}},
                [999]={{t=300,k='herb',item='Erdwurzel',x=0.1,y=0.1}},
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
    function trim(points)
        local keys={}
        for k in pairs(points) do keys[#keys+1]=k end
        table.sort(keys,function(a,b) if points[a].seenAt~=points[b].seenAt then return points[a].seenAt>points[b].seenAt end return a<b end)
        for i=257,#keys do points[keys[i]]=nil end
    end
'''


def client():
    lua = new_ui_client(['GatheringJournal.lua', 'DiaryImport.lua', 'GatheringDiaryImport.lua'])
    lua.globals().playerName = 'Alice'
    lua.execute(FIXTURE)
    lua.execute('''
        ns.CreatureLocations={TrimPoints=trim}
        ns.GatheringModelAllowed=function() return false end
        ForeverFieldbookGatheringDB={}
        WFDiaryChar=diary('Alice')
    ''')
    return lua


class DiaryGatheringTests(unittest.TestCase):
    def setUp(self):
        self.lua = client()

    def test_plan_groups_herbs_and_reports_skips_without_writing(self):
        self.lua.execute('''
            local plan=ns.GatheringDiaryImport.Plan(WFDiaryChar,ForeverFieldbookGatheringDB)
            local r=plan.report
            assert(r.herbs==2 and r.created==2 and r.merged==0,'herbs '..r.herbs)
            assert(r.locations==3 and r.points==4,'locations '..r.locations..' points '..r.points)
            assert(r.fish==1 and r.skipped==1,'fish '..r.fish..' skipped '..r.skipped)
            local f
            for _,e in ipairs(plan.records) do if e.id=='herb:friedensblume' then f=e end end
            assert(f.interactions==3 and f.completed==3 and f.firstSeen==100 and f.lastSeen==200)
            assert(f.zones['Dun Morogh'] and f.zones['Sturmwind'])
            assert(next(ForeverFieldbookGatheringDB)==nil,'planning must not write')
        ''')

    def test_apply_writes_entries_locations_and_marks_the_store_once(self):
        self.lua.execute('''
            local plan=ns.GatheringDiaryImport.Plan(WFDiaryChar,ForeverFieldbookGatheringDB)
            local ok,err=ns.GatheringDiaryImport.Apply(ForeverFieldbookGatheringDB,plan,1000)
            assert(ok,err)
            local saved=ForeverFieldbookGatheringDB
            assert(countOf(saved.entries)==2)
            local f=saved.entries['herb:friedensblume']
            assert(f.kind=='herb' and f.name=='Friedensblume' and f.reference:find('^gathering:'))
            assert(f.locations[1426] and countOf(f.locations[1426].points)==2)
            assert(f.locations[1453].name=='Sturmwind')
            assert(saved.diaryImport.gathering.created==2)
            local lines=ns.GatheringDiaryImport.Run(false)
            assert(lines[1]:find('already received',1,true),lines[1])
        ''')

    def test_existing_entry_is_merged_without_double_counting(self):
        self.lua.execute('''
            ForeverFieldbookGatheringDB.schema=1
            ForeverFieldbookGatheringDB.referenceOrigin='test';ForeverFieldbookGatheringDB.referenceSerial=0
            ForeverFieldbookGatheringDB.entries={['herb:friedensblume']={id='herb:friedensblume',name='Friedensblume',kind='herb',
                interactions=5,completed=5,firstSeen=50,lastSeen=60,zones={['Elwynn']=true},locations={},note='mine',loot={},reference='gathering:test:1'}}
            local plan=ns.GatheringDiaryImport.Plan(WFDiaryChar,ForeverFieldbookGatheringDB)
            assert(plan.report.merged==1 and plan.report.created==1)
            local ok,err=ns.GatheringDiaryImport.Apply(ForeverFieldbookGatheringDB,plan,1000)
            assert(ok,err)
            local f=ForeverFieldbookGatheringDB.entries['herb:friedensblume']
            assert(f.interactions==5 and f.completed==5,'counts of an existing entry stay as they were')
            assert(f.firstSeen==50 and f.lastSeen==200 and f.note=='mine')
            assert(f.zones.Elwynn and f.zones['Dun Morogh'] and f.zones.Sturmwind)
            assert(countOf(ForeverFieldbookGatheringDB.entries)==2)
        ''')

    def test_failure_restores_the_store_exactly(self):
        self.lua.execute('''
            local many={}
            for i=1,300 do many[i]={t=400+i,k='herb',item='Viel',x=i/1000,y=0.5} end
            WFDiaryChar.gather[1426]=many
            ns.CreatureLocations=nil
            local before=snap(ForeverFieldbookGatheringDB)
            local plan=ns.GatheringDiaryImport.Plan(WFDiaryChar,ForeverFieldbookGatheringDB)
            local ok,err=ns.GatheringDiaryImport.Apply(ForeverFieldbookGatheringDB,plan,1000)
            assert(not ok and err and err:find('Too many locations',1,true),tostring(err))
            assert(same(before,ForeverFieldbookGatheringDB),'a failed import leaves the store exactly as it was')
            assert(ForeverFieldbookGatheringDB.diaryImport==nil)
        ''')

    def test_other_character_or_missing_diary_writes_nothing(self):
        self.lua.execute('''
            WFDiaryChar.name='Bob'
            local lines=ns.GatheringDiaryImport.Run(true)
            assert(lines[1]:find('another character',1,true),lines[1])
            assert(next(ForeverFieldbookGatheringDB)==nil)
            WFDiaryChar=nil
            lines=ns.GatheringDiaryImport.Run(true)
            assert(lines[1]:find('not loaded',1,true),lines[1])
            assert(next(ForeverFieldbookGatheringDB)==nil)
        ''')

    def test_run_preview_and_confirm_report_the_counts(self):
        self.lua.execute('''
            local lines=ns.GatheringDiaryImport.Run(false)
            assert(lines[1]:find('2 entries new',1,true) and lines[1]:find('1 fish records',1,true),lines[1])
            assert(lines[#lines]:find('Nothing has been written yet',1,true))
            local done=ns.GatheringDiaryImport.Run(true)
            assert(done[#done]:find('Imported into the',1,true) and done[#done]:find('2 entries new',1,true),done[#done])
        ''')

    def test_import_follows_the_selected_storage(self):
        self.lua.execute('''
            accountStore={}
            ns.SelectSectionStorage=function(section,personal) assert(section=='gathering');return accountStore end
            local lines=ns.GatheringDiaryImport.Run(true)
            assert(countOf(accountStore.entries)==2,'the account archive receives the herbs')
            assert(ForeverFieldbookGatheringDB.entries==nil,'the character archive is untouched')
        ''')


if __name__ == '__main__':
    unittest.main()
