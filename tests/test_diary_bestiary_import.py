"""WoW Forever Diary creatures into the Bestiary; imported kills earn no points. Synthetic data."""
import unittest

from ui_test_harness import new_ui_client


FIXTURE = r'''
    function diary(name)
        return {
            name=name,
            mobs={
                [1022]={zone='Sumpfland',kills=1,level=25,cls='normal',fam='Raptor',first=1796283153,last=1796283153},
                [2000]={zone='Elwynn',kills=60,level=10,cls='elite',fam='Beast',first=100,last=200},
                [3000]={zone='Elwynn',kills=5,level=8,first=5,last=6},
            },
            sighted={
                [2000]={n='Wolf',lv=10,z='Elwynn',t=150},
                [5000]={n='Gesichteter Ghul',lv=26,z='Dämmerwald',t=1796244055},
            },
        }
    end
    function accountCreatures()
        return {[1022]={n='Sumpfraptor',lv=25,z='Sumpfland',who='Bob'}}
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
    function fresh()
        ForeverFieldbookDB={bestiary={entries={},creatures={},deletedEntries={},
            points={version=1,earned=0,spent=0,credits={},reservations={}}}}
        ForeverFieldbookAccountDB={}
        WFDiaryChar=diary('Alice')
        WFDiaryDB={creatures=accountCreatures()}
    end
'''


def client():
    lua = new_ui_client(['BestiaryJournal.lua', 'DiaryImport.lua', 'BestiaryDiaryImport.lua'])
    lua.globals().playerName = 'Alice'
    lua.execute(FIXTURE)
    lua.execute('fresh()')
    return lua


class DiaryBestiaryTests(unittest.TestCase):
    def setUp(self):
        self.lua = client()

    def test_plan_names_creatures_from_sightings_and_skips_unnamed_ones(self):
        self.lua.execute('''
            local plan=ns.BestiaryDiaryImport.Plan(WFDiaryChar,ForeverFieldbookDB.bestiary,WFDiaryDB.creatures)
            local r=plan.report
            assert(r.creatures==3 and r.skipped==1 and r.kills==61,r.creatures..'/'..r.skipped..'/'..r.kills)
            assert(next(ForeverFieldbookDB.bestiary.entries)==nil,'planning must not write')
        ''')

    def test_apply_stores_kills_without_points_and_survives_reload(self):
        self.lua.execute('''
            local store=ForeverFieldbookDB.bestiary
            local plan=ns.BestiaryDiaryImport.Plan(WFDiaryChar,store,WFDiaryDB.creatures)
            local ok,err=ns.BestiaryDiaryImport.Apply(store,plan,1000)
            assert(ok,err)
            assert(countOf(store.entries)==3 and store.entries[2000].kills==60 and store.entries[2000].rank=='Elite')
            assert(store.entries[1022].category=='Raptor' and store.entries[1022].levelMin==25)
            assert(store.points.earned==0 and store.points.credits[2000].importedKills==60)
            local journal=ns.CreateBestiaryJournal(ForeverFieldbookDB,function() return nil end,ForeverFieldbookDB)
            local points,star,kills=journal:GetKillReward(2000)
            assert(points==0 and star==nil and kills==0,'imported kills earn no reward: '..points..' '..tostring(star)..' '..kills)
            assert(store.points.earned==0,'loading never derives points for imported creatures')
            assert(journal.entries[2000].kills==60,'the total still shows the kills')
            ForeverFieldbookDB.accountWideTracking=false
            local lines=ns.BestiaryDiaryImport.Run(false)
            assert(lines[1]:find('already received',1,true),lines[1])
        ''')

    def test_new_natural_kills_after_import_do_score(self):
        self.lua.execute('''
            local store=ForeverFieldbookDB.bestiary
            assert(ns.BestiaryDiaryImport.Apply(store,ns.BestiaryDiaryImport.Plan(WFDiaryChar,store,WFDiaryDB.creatures),1000))
            store.entries[2000].kills=store.entries[2000].kills+25
            local journal=ns.CreateBestiaryJournal(ForeverFieldbookDB,function() return nil end,ForeverFieldbookDB)
            local points=journal:GetKillReward(2000)
            assert(points>0,'a recorded kill after the import scores as usual, got '..points)
        ''')

    def test_existing_and_deleted_creatures_are_left_alone(self):
        self.lua.execute('''
            local store=ForeverFieldbookDB.bestiary
            store.entries[1022]={id=1022,name='Mine',kills=3,abilities={}}
            store.deletedEntries[5000]=true
            local plan=ns.BestiaryDiaryImport.Plan(WFDiaryChar,store,WFDiaryDB.creatures)
            assert(plan.report.duplicates==1 and plan.report.deleted==1 and plan.report.creatures==1 and plan.report.skipped==1)
        ''')

    def test_missing_point_ledger_refuses_and_writes_nothing(self):
        self.lua.execute('''
            ForeverFieldbookDB.bestiary.points=nil
            local before=snap(ForeverFieldbookDB.bestiary)
            local plan=ns.BestiaryDiaryImport.Plan(WFDiaryChar,ForeverFieldbookDB.bestiary)
            local ok,err=ns.BestiaryDiaryImport.Apply(ForeverFieldbookDB.bestiary,plan,1000)
            assert(not ok and err:find('Open the Bestiary once',1,true),tostring(err))
            assert(same(before,ForeverFieldbookDB.bestiary))
        ''')

    def test_run_follows_the_account_tracking_scope(self):
        self.lua.execute('''
            ns.GetSectionAccountTracking=function(db,section) return true end
            ForeverFieldbookAccountDB.bestiary={entries={},creatures={},deletedEntries={},points={version=1,earned=0,spent=0,credits={},reservations={}}}
            local lines=ns.BestiaryDiaryImport.Run(true)
            assert(lines[#lines]:find('Imported into the',1,true),lines[#lines])
            assert(countOf(ForeverFieldbookAccountDB.bestiary.entries)==3,'the account Bestiary receives the creatures')
            assert(countOf(ForeverFieldbookDB.bestiary.entries)==0,'the character Bestiary is untouched')
        ''')


if __name__ == '__main__':
    unittest.main()
