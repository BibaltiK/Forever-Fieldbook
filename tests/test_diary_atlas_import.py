"""WoW Forever Diary landmarks into the Traveller's Atlas; synthetic diary data, no live client."""
import unittest

from ui_test_harness import new_ui_client


FIXTURE = r'''
    function diary(name)
        return {
            name=name,
            zoneMaps={['Ironforge']=1455,['Gnomeregan']=1426},
            events={
                {t=1793916377,k='landmark',map=1455,x=0.15,y=0.859,s='Sehenswuerdigkeit entdeckt: Ironforge'},
                {t=1793925499,k='landmark',map=1426,x=0.271,y=0.464,s='Sehenswuerdigkeit entdeckt: Gnomeregan'},
                {t=1793925600,k='landmark',map=1426,x=0.271,y=0.464,s='Sehenswuerdigkeit entdeckt: Gnomeregan'},
                {t=1793925700,k='landmark',map=999,x=0.1,y=0.1,s='Sehenswuerdigkeit entdeckt: Unbekannt'},
                {t=1793925800,k='kills',map=1426,x=0.1,y=0.1,s='kills'},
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
'''


def client():
    lua = new_ui_client(['AtlasJournal.lua', 'AtlasReferences.lua', 'DiaryImport.lua', 'AtlasDiaryImport.lua'])
    lua.globals().playerName = 'Alice'
    lua.execute(FIXTURE)
    lua.execute('ForeverFieldbookAtlasDB={};WFDiaryChar=diary("Alice")')
    return lua


class DiaryAtlasTests(unittest.TestCase):
    def setUp(self):
        self.lua = client()

    def test_plan_keeps_named_landmarks_and_counts_duplicates_and_skips(self):
        self.lua.execute('''
            local plan=ns.AtlasDiaryImport.Plan(WFDiaryChar)
            local r=plan.report
            assert(r.landmarks==2 and r.duplicates==1 and r.skipped==1,r.landmarks..'/'..r.duplicates..'/'..r.skipped)
            assert(plan.events[1].name=='Ironforge' and plan.events[1].x==1500 and plan.events[1].y==8590)
            assert(next(ForeverFieldbookAtlasDB)==nil,'planning must not write')
        ''')

    def test_apply_records_landmark_places_with_diary_times_once(self):
        self.lua.execute('''
            local plan=ns.AtlasDiaryImport.Plan(WFDiaryChar)
            local ok,err=ns.AtlasDiaryImport.Apply(ForeverFieldbookAtlasDB,plan,1000)
            assert(ok,err)
            local j=ns.CreateAtlasJournal(ForeverFieldbookAtlasDB)
            assert(countOf(j.records)==2)
            local seen=0
            for _,r in pairs(j.records) do
                seen=seen+1
                assert(r.category=='landmark' and r.explored==true and r.provenance.source=='WoW Forever Diary')
                assert(r.created==1793916377 or r.created==1793925499)
            end
            assert(seen==2)
            local lines=ns.AtlasDiaryImport.Run(false)
            assert(lines[1]:find('already received',1,true),lines[1])
        ''')

    def test_existing_place_with_the_same_name_and_map_is_not_duplicated(self):
        self.lua.execute('''
            local j=ns.CreateAtlasJournal(ForeverFieldbookAtlasDB)
            assert(j:Save({name='Gnomeregan',category='cave',mapID=1426,x=2710,y=4640,zone='Gnomeregan',subzone=''}))
            local plan=ns.AtlasDiaryImport.Plan(WFDiaryChar)
            assert(ns.AtlasDiaryImport.Apply(ForeverFieldbookAtlasDB,plan,1000))
            assert(countOf(ns.CreateAtlasJournal(ForeverFieldbookAtlasDB).records)==2,'one of the two landmarks already existed')
        ''')

    def test_failure_restores_the_store_exactly(self):
        self.lua.execute('''
            ForeverFieldbookAtlasDB.schema=2
            local before=snap(ForeverFieldbookAtlasDB)
            local plan=ns.AtlasDiaryImport.Plan(WFDiaryChar)
            local ok,err=ns.AtlasDiaryImport.Apply(ForeverFieldbookAtlasDB,plan,1000)
            assert(not ok and err and err:find('read-only',1,true),tostring(err))
            assert(same(before,ForeverFieldbookAtlasDB))
        ''')

    def test_discovery_notices_are_suppressed_during_import(self):
        self.lua.execute('''
            local calls=0
            ns.RecordFieldbookDiscovery=function() calls=calls+1 end
            local plan=ns.AtlasDiaryImport.Plan(WFDiaryChar)
            assert(ns.AtlasDiaryImport.Apply(ForeverFieldbookAtlasDB,plan,1000))
            assert(calls==0,'an import adds no Annals discovery')
            assert(ns.RecordFieldbookDiscovery~=nil,'the hook is restored')
        ''')

    def test_selected_storage_receives_the_landmarks(self):
        self.lua.execute('''
            accountStore={}
            ns.SelectSectionStorage=function(section,personal) assert(section=='atlas');return accountStore end
            ns.AtlasDiaryImport.Run(true)
            assert(countOf(ns.CreateAtlasJournal(accountStore).records)==2)
            assert(ForeverFieldbookAtlasDB.records==nil or next(ForeverFieldbookAtlasDB.records)==nil)
        ''')


if __name__ == '__main__':
    unittest.main()
