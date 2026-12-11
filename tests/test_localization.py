from pathlib import Path
from lua_files import lua_path, ROOT
import re
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/'.codex-test-deps'))
from lupa.lua51 import LuaRuntime

CATALOG_DIR = ROOT/'Locales'/'deDE'
ENTRY = re.compile(r'^\s*\["((?:\\.|[^"\\])*)"\]\s*=', re.MULTILINE)
PLACEHOLDER = re.compile(r'%[-+ #0]*\d*(?:\.\d+)?[sdfgx%]')


def runtime(client, choice=None):
    lua = LuaRuntime()
    lua.execute("ns={}")
    lua.execute(lua_path('Locale.lua').read_text(encoding='utf-8'), 'ForeverFieldbook', lua.globals().ns)
    lua.execute(f"function GetLocale() return '{client}' end")
    lua.execute("ForeverFieldbookAccountDB = {}")
    if choice:
        lua.execute(f"ForeverFieldbookAccountDB.language = '{choice}'")
    lua.execute("ns.Locale:Register('deDE', {['Sample text']='Beispieltext', ['%d kills']='%d Abschüsse'})")
    return lua


def test_resolution_and_fallback():
    lua = runtime('deDE')
    lua.execute("assert(ns.Tr('Sample text')=='Beispieltext')")
    lua.execute("assert(ns.Tr('%d kills', 3)=='3 Abschüsse')")
    lua.execute("assert(ns.Tr('Unknown text')=='Unknown text')")
    lua.execute("assert(ns.Tr('%d items', 2)=='2 items')")
    for client in ('enUS', 'enGB', 'frFR', 'zhCN'):
        lua = runtime(client)
        lua.execute("assert(ns.Tr('Sample text')=='Sample text')")
        lua.execute("assert(ns.Locale:Selected()=='enUS')")
    lua = runtime('frFR', 'deDE')
    lua.execute("assert(ns.Tr('Sample text')=='Beispieltext', 'explicit choice overrides client')")
    lua = runtime('deDE', 'enUS')
    lua.execute("assert(ns.Tr('Sample text')=='Sample text', 'English choice overrides German client')")
    lua.execute("assert(ns.Locale:Choice()=='enUS')")
    lua = runtime('enUS', 'xxXX')
    lua.execute("assert(ns.Locale:Choice()=='auto' and ns.Tr('Sample text')=='Sample text')")


def test_event_text_is_saved_in_the_language_at_write_time():
    lua = runtime('deDE')
    lua.execute("ns.Locale:Register('deDE', {['Sample %s here']='Beispiel %s hier', ['Sample event']='Beispielereignis'})")
    lua.execute(r'''
        local text, tr = ns.EventText('Sample %s here', {tr='Sample event', text='Sample event'})
        assert(text=='Beispiel Beispielereignis hier', text)
        assert(tr.template=='Sample %s here')
        assert(ns.TrEvent({message=text})=='Beispiel Beispielereignis hier')
        assert(ns.TrEvent({message='Old legacy text'})=='Old legacy text')
    ''')
    lua = runtime('enUS')
    lua.execute("ns.Locale:Register('deDE', {['Sample %s here']='Beispiel %s hier', ['Sample event']='Beispielereignis'})")
    lua.execute(r'''
        local text = ns.EventText('Sample %s here', {tr='Sample event', text='Sample event'})
        assert(text=='Sample Sample event here', text)
    ''')


def test_choice_changes_need_reload():
    lua = runtime('deDE')
    lua.execute(r'''
        assert(not ns.Locale:NeedsReload())
        ns.Locale:Set('enUS')
        assert(ns.Locale:NeedsReload() and ns.Tr('Sample text')=='Beispieltext')
        assert(ForeverFieldbookAccountDB.language=='enUS')
        ns.Locale:Set('auto')
        assert(ForeverFieldbookAccountDB.language==nil and not ns.Locale:NeedsReload())
        ns.Locale:Set('frFR')
        assert(ForeverFieldbookAccountDB.language==nil and ns.Locale:Choice()=='auto')
    ''')


def test_catalog_placeholders_match_sources_and_keys_are_unique():
    problems = []
    for path in sorted(CATALOG_DIR.glob('*.lua')):
        source = path.read_text(encoding='utf-8')
        keys = [k for k in ENTRY.findall(source)]
        assert len(keys) == len(set(keys)), f'duplicate key in {path.name}: {[k for k in keys if keys.count(k) > 1][:3]}'
        lua = LuaRuntime()
        lua.execute("ns={}")
        lua.execute("ns.Locale={Register=function(self,_,t) ns.catalog=t end}")
        lua.execute(source, path.name, lua.globals().ns)
        catalog = lua.globals().ns.catalog
        for key, value in catalog.items():
            if not isinstance(value, str) or value == '':
                problems.append(f'{path.name}: empty translation for {key!r}')
                continue
            if PLACEHOLDER.findall(key) != PLACEHOLDER.findall(value):
                problems.append(f'{path.name}: placeholders differ for {key!r}')
    assert not problems, '\n'.join(problems[:20])


if __name__ == '__main__':
    test_resolution_and_fallback()
    test_choice_changes_need_reload()
    test_event_text_is_saved_in_the_language_at_write_time()
    test_catalog_placeholders_match_sources_and_keys_are_unique()
    print('PASS: language resolution, English fallback, reload state, event text, placeholders and unique catalog keys')
