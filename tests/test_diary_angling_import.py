"""WoW Forever Diary fish into the Angler's Almanac; synthetic diary data, no live client."""
import unittest

from ui_test_harness import new_ui_client


FIXTURE = r'''
    function diary(name)
        return {
            name=name,nameLang='deDE',
            zoneMaps={['Dun Morogh']=1426,['Sturmwind']=1453},
            catch={[6308]={name='Roher Stoppelfuehlerwels',n=3}},
            gather={
                [1426]={
                    {t=100,k='fish',item='Roher Stoppelfuehlerwels',x=0.5,y=0.4},
                    {t=110,k='fish',item='Roher Stoppelfuehlerwels',x=0.5,y=0.4},
                    {t=120,k='fish',x=0.1,y=0.1},
                    {t=125,k='herb',item='Friedensblume',x=0.1,y=0.1},
                },
                [1453]={{t=200,k='fish',item='Roher Stoppelfuehlerwels',x=0.7,y=0.7}},
                [999]={{t=300,k='fish',item='Roher Stoppelfuehlerwels',x=0.1,y=0.1}},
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
    function totalEvents(store)
        local j=ns.CreateAnglingJournal(store)
        local n=0
        for _,a in pairs(j.db.aggregates) do n=n+a.events end
        return n,j
    end
'''


def client():
    lua = new_ui_client(['AtlasJournal.lua', 'AnglingJournal.lua', 'DiaryImport.lua', 'AnglingDiaryImport.lua'])
    lua.globals().playerName = 'Alice'
    lua.execute(FIXTURE)
    lua.execute('ForeverFieldbookAnglingDB={};WFDiaryChar=diary("Alice")')
    return lua


class DiaryAnglingTests(unittest.TestCase):
    def setUp(self):
        self.lua = client()

    def test_plan_keeps_usable_fish_and_counts_skips_without_writing(self):
        self.lua.execute('''
            local plan=ns.AnglingDiaryImport.Plan(WFDiaryChar)
            local r=plan.report
            assert(r.events==3 and r.waters==1+1 and r.species==1,'events '..r.events..' waters '..r.waters..' species '..r.species)
            assert(r.skipped==2,'skipped '..r.skipped)
            assert(plan.events[1].itemID==6308 and plan.events[1].token=='wfdiary:1426:1')
            assert(next(ForeverFieldbookAnglingDB)==nil,'planning must not write')
        ''')

    def test_apply_records_observations_once_and_marks_the_store(self):
        self.lua.execute('''
            local plan=ns.AnglingDiaryImport.Plan(WFDiaryChar)
            local ok,err=ns.AnglingDiaryImport.Apply(ForeverFieldbookAnglingDB,plan,1000)
            assert(ok,err)
            local n,j=totalEvents(ForeverFieldbookAnglingDB)
            assert(n==3,'three observations, got '..n)
            local item=j.db.items[j.db.itemKeys['item:6308']]
            assert(item and item.name=='Roher Stoppelfuehlerwels' and item.itemID==6308)
            assert(ForeverFieldbookAnglingDB.diaryImport.angling.events==3)
            local lines=ns.AnglingDiaryImport.Run(false)
            assert(lines[1]:find('already received',1,true),lines[1])
        ''')

    def test_repeated_plan_and_apply_do_not_count_again(self):
        self.lua.execute('''
            local plan=ns.AnglingDiaryImport.Plan(WFDiaryChar)
            assert(ns.AnglingDiaryImport.Apply(ForeverFieldbookAnglingDB,plan,1000))
            local before=totalEvents(ForeverFieldbookAnglingDB)
            ForeverFieldbookAnglingDB.diaryImport=nil
            assert(ns.AnglingDiaryImport.Apply(ForeverFieldbookAnglingDB,plan,1000))
            assert(totalEvents(ForeverFieldbookAnglingDB)==before,'tokens prevent double counting')
        ''')

    def test_failure_restores_the_store_exactly(self):
        self.lua.execute('''
            ForeverFieldbookAnglingDB.schema=2
            local before=snap(ForeverFieldbookAnglingDB)
            local plan=ns.AnglingDiaryImport.Plan(WFDiaryChar)
            local ok,err=ns.AnglingDiaryImport.Apply(ForeverFieldbookAnglingDB,plan,1000)
            assert(not ok and err and err:find('read-only',1,true),tostring(err))
            assert(same(before,ForeverFieldbookAnglingDB),'a failed import leaves the store exactly as it was')
        ''')

    def test_other_character_writes_nothing(self):
        self.lua.execute('''
            WFDiaryChar.name='Bob'
            local lines=ns.AnglingDiaryImport.Run(true)
            assert(lines[1]:find('another character',1,true),lines[1])
            assert(next(ForeverFieldbookAnglingDB)==nil)
        ''')

    def test_run_all_uses_the_registered_importers_and_the_selected_storage(self):
        self.lua.execute('''
            accountStore={}
            ns.SelectSectionStorage=function(section,personal) assert(section=='angling');return accountStore end
            local lines=ns.AnglingDiaryImport.Run(true)
            assert(lines[#lines]:find('Imported into the',1,true),lines[#lines])
            assert(totalEvents(accountStore)==3,'the account almanac receives the catches')
            assert(ForeverFieldbookAnglingDB.aggregates==nil,'the character almanac is untouched')
        ''')


if __name__ == '__main__':
    unittest.main()
