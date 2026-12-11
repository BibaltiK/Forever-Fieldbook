"""Resolve addon Lua files by their unique base name or manifest path.

The addon loads through a single TOC manifest that may list Lua files in
subdirectories. Tests keep referring to files by base name so the physical
layout can grow module folders without rewriting every call site.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TOC = ROOT / 'Forever-Fieldbook.toc'


def manifest():
    """Return the TOC's Lua entries as addon-relative POSIX paths."""
    entries = []
    for line in TOC.read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        entries.append(line.replace('\\', '/'))
    return entries


def _index():
    names, paths = {}, {}
    for entry in manifest():
        path = ROOT / entry
        name = path.name
        if name in names:
            raise RuntimeError(f'duplicate Lua file name in {TOC.name}: {name}')
        names[name] = path
        paths[entry] = path
    return names, paths


_BY_NAME, _BY_PATH = _index()

PATHS = _BY_NAME


def lua_path(name):
    """Return the absolute path of a manifest Lua file.

    ``name`` may be a bare file name (``BestiaryJournal.lua``) or a TOC path
    with either separator (``Shared\\Core\\Util.lua``).
    """
    key = str(name).replace('\\', '/')
    if key in _BY_PATH:
        return _BY_PATH[key]
    if key in _BY_NAME:
        return _BY_NAME[key]
    raise FileNotFoundError(f'{name} is not listed in {TOC.name}') from None


def read_lua(name, encoding='utf-8'):
    return lua_path(name).read_text(encoding=encoding)


SHARED_CORE = ('Locale.lua', 'Util.lua', 'Identity.lua', 'Modules.lua')


def load_shared_core(lua, addon='ForeverFieldbook'):
    """Load the shared foundation every journal may reference."""
    for name in SHARED_CORE:
        lua.execute(read_lua(name), addon, lua.globals().ns)
    return lua


def execute_lua(lua, name, addon='ForeverFieldbook'):
    lua.execute(read_lua(name), addon, lua.globals().ns)
    return lua
