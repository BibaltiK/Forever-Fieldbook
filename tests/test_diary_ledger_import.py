"""WoW Forever Diary traders into the Merchant's Ledger; synthetic diary data, no live client."""
import unittest

from ui_test_harness import new_ui_client


FIXTURE = r'''
    function diary(name)
        return {
            name=name,
            traders={
                Deco={got=0,gave=0,first=1795383314,last=1795383314,zone='Verlies von Stormwind',count=1},
                Marisa={got=2,gave=1,first=1795383400,last=1795383500,zone='Sturmwind',count=3},
                Ohneort={got=0,gave=0,first=1795383314,last=1795383314},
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
    lua = new_ui_client(['AtlasJournal.lua', 'LedgerJournal.lua', 'DiaryImport.lua', 'LedgerDiaryImport.lua'])
    lua.globals().playerName = 'Alice'
    lua.execute(FIXTURE)
    lua.execute('ForeverFieldbookLedgerDB={};WFDiaryChar=diary("Alice")')
    return lua


class DiaryLedgerTests(unittest.TestCase):
    def setUp(self):
        self.lua = client()

    def test_plan_counts_contacts_skips_and_writes_nothing(self):
        self.lua.execute('''
            local plan=ns.LedgerDiaryImport.Plan(WFDiaryChar,ForeverFieldbookLedgerDB)
            local r=plan.report
            assert(r.contacts==2 and r.skipped==1 and r.duplicates==0,r.contacts..'/'..r.skipped)
            assert(next(ForeverFieldbookLedgerDB)==nil,'planning must not write')
        ''')

    def test_apply_records_merchants_with_their_zone_once(self):
        self.lua.execute('''
            local plan=ns.LedgerDiaryImport.Plan(WFDiaryChar,ForeverFieldbookLedgerDB)
            local ok,err=ns.LedgerDiaryImport.Apply(ForeverFieldbookLedgerDB,plan,1000)
            assert(ok,err)
            local j=ns.CreateLedgerJournal(ForeverFieldbookLedgerDB)
            assert(countOf(j.db.contacts)==2)
            local deco
            for _,e in pairs(j.db.contacts) do if e.name=='Deco' then deco=e end end
            assert(deco and deco.manualRoles.merchant and deco.sightings[1].zone=='Verlies von Stormwind')
            assert(ForeverFieldbookLedgerDB.diaryImport.ledger.contacts==2)
            local lines=ns.LedgerDiaryImport.Run(false)
            assert(lines[1]:find('already received',1,true),lines[1])
        ''')

    def test_existing_contact_is_not_duplicated(self):
        self.lua.execute('''
            local j=ns.CreateLedgerJournal(ForeverFieldbookLedgerDB)
            assert(j:Manual({name='Deco'}))
            local plan=ns.LedgerDiaryImport.Plan(WFDiaryChar,ForeverFieldbookLedgerDB)
            assert(plan.report.duplicates==1 and plan.report.contacts==1)
            assert(ns.LedgerDiaryImport.Apply(ForeverFieldbookLedgerDB,plan,1000))
            assert(countOf(ns.CreateLedgerJournal(ForeverFieldbookLedgerDB).db.contacts)==2)
        ''')

    def test_failure_restores_the_store_exactly(self):
        self.lua.execute('''
            ForeverFieldbookLedgerDB.schema=2
            local before=snap(ForeverFieldbookLedgerDB)
            local plan=ns.LedgerDiaryImport.Plan(WFDiaryChar,ForeverFieldbookLedgerDB)
            local ok,err=ns.LedgerDiaryImport.Apply(ForeverFieldbookLedgerDB,plan,1000)
            assert(not ok and err and err:find('read-only',1,true),tostring(err))
            assert(same(before,ForeverFieldbookLedgerDB))
        ''')

    def test_discovery_notices_are_suppressed(self):
        self.lua.execute('''
            local calls=0
            ns.RecordFieldbookDiscovery=function() calls=calls+1 end
            local plan=ns.LedgerDiaryImport.Plan(WFDiaryChar,ForeverFieldbookLedgerDB)
            assert(ns.LedgerDiaryImport.Apply(ForeverFieldbookLedgerDB,plan,1000))
            assert(calls==0,'no Annals discovery during the import')
        ''')


if __name__ == '__main__':
    unittest.main()
