# Localization

Forever Fieldbook shows its own text in English or German. The language follows
the game client by default; Options > General > Language can select English or
Deutsch explicitly. English is the fallback for every text without a translation.

## Mechanism

- `Locales/Locale.lua` provides `ns.Tr(key, ...)`. The English source text is
  the key, so a missing translation shows the English text as written in code.
- German catalogs live in `Locales/deDE/Text*.lua` and register entries with
  `ns.Locale:Register("deDE", {...})`. Each catalog is listed in the TOC before
  any module loads.
- The language is resolved once per login (`Locale:Loaded()`). Changing the
  choice writes `ForeverFieldbookAccountDB.language` and shows "Apply / reload".
- Format strings must keep the same placeholders, count and order in German.
  `tests/test_localization.py` checks this and checks for duplicate keys.
- Event log entries are stored in the language active when written. The
  function `ns.EventText(template, ...)` returns the formatted sentence; values
  `{tr="key", text="English"}` are translated, with `n` for plural forms.
- Stored data, saved identifiers, sharing protocol tokens and text matched
  against client messages stay in English and are never wrapped.

## Test harnesses

Test runtimes that load addon files directly must load `Locale.lua` first,
otherwise `ns.Tr` is nil. The shared loader `tests/lua_files.py` already does
this; ad-hoc runtimes must add the line themselves.

## Open items (TODO)

- **Search, remaining journals**: Treasure, Ledger and Angler's Almanac search
  only the saved text. Add the displayed German labels where they are shown.
- **Angler's Almanac event log**: rows are written in the active language through
  `Log(...)`. Check that deduplication of cumulative rows still works when the
  language changes between writes.
- **Sharing transfer sentences**: `recordTransfer` receives messages already
  translated by the callers (`Tr(...)` in `Shared/Sharing/Sharing.lua`). Convert
  these to `{tr=..., text=...}` if the stored log should stay consistent across
  languages.
- **Event log discovery messages**: category and location inside the
  discovery sentence stay English (`announceBestiary` in `AzerothFieldbook.lua`).
- **German review**: all German texts are unreviewed by a native speaker and
  have not been checked in-game, especially the long help pages in
  `TextAnnals.lua`, `TextAtlas.lua` and `TextTreasure.lua`.
- **Cross-catalog keys**: duplicate English keys were aligned once. Any new
  catalog entry must reuse the agreed German term (see the glossary in the
  project notes); the last-loaded catalog wins otherwise.
- **Pre-existing test failures**: `test_fieldbook_tabs.py` has two failing tests
  (`test_mouseover_binding_prefers_ledger_then_falls_back_to_bestiary`,
  `test_order_default_reuse_selection_and_tooltips`). They also fail on the
  commit before localization work.
- **Release**: the version is unchanged (`1.60.1-0.1.0`, unreleased). A minor
  version with a Beta channel is the recommended next step; no tag has been
  created.
