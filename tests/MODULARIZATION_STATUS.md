# Modularization status and next steps

Status for resuming work in a new session. Architecture details live in
`tests/ARCHITECTURE.md`; this file lists what is done and what remains.

## Done (committed on `main`, not pushed, no version change)

- Rename to Azeroth Fieldbook Rework (earlier commit `bdeee7c`).
- `Shared/` holds infrastructure: `Core/` (Util, Identity, Secrets, Modules registry),
  `UI/`, `Sharing/`, `Backups/`, `Account/`.
- Every journal lives in `Modules/<Name>/` with a manifest `Modules/<Name>/<Name>.lua`
  that calls `ns.RegisterModule` (order, initOrder, section, savedVariables).
  Gathering, Atlas, Angling, Ledger, Treasure, Lore, Annals, Bestiary.
- Tab order comes from the manifests (`order`), not a hardcoded table.
- Bestiary is split into `Modules/Bestiary/`:
  - `BestiaryStartup.lua`: startup sequence; state in `ns.BestiaryState`.
  - `BestiaryTargets.lua`, `BestiaryObserver.lua`, `BestiaryTooltips.lua`,
    `BestiaryJournalSetup.lua`, `BestiaryEvents.lua`.
- `AzerothFieldbook.lua` keeps only the entry points: frame registration,
  `ADDON_LOADED`, `/fieldbook`, keybinding functions.
- Legacy global fallbacks (`GetItemInfo`, `GetItemInfoInstant`, `GetSpellInfo`,
  `GetContainerItemID`) removed; only `C_*` APIs remain.
- Tests resolve Lua files through `tests/lua_files.py` (`lua_path`), so moves do not
  need test rewrites.
- Full suite: all test files pass except `test_fieldbook_tabs.py` (skipped, see below).

## Open steps

1. **Bestiary init through the registry.** `Modules/Bestiary/Bestiary.lua` currently
   only publishes the journal handle. The startup is driven by `BestiaryStartup.lua`
   and is not a manifest `initialize`. Move it so the manifest owns startup.
2. **`test_fieldbook_tabs.py` hangs** (about 99 % CPU for minutes, also seen before the
   restructuring). Tab order is only covered by other tests. Find the hang, then
   re-enable it in the runner.
3. **Remaining root files** that are not yet modules or shared: `FieldbookShell.lua`,
   `FieldbookSections.lua`, `FieldbookSettings.lua`, `MinimapButton.lua`,
   `WorldMapJournalButtons.lua`, `DebugReport.lua`, `AzerothFieldbook.lua`. Decide
   whether the shell moves to `Shared/UI/` or a `Modules/Shell/`.
4. **AP7 decoupling that is still open:**
   - `FieldbookShell.lua` special cases: `self.sections.bestiary` checks for shared
     pages, `annals` reload action, `sharedEventLog` for lore.
   - Options provider: `BestiaryPages.lua` still builds all Options tabs; modules
     should contribute their own groups.
   - `AccountSections.lua` adapters: per-journal merge/validate code should move into
     each module.
   - `Shared/Backups/FieldbookBackups.lua` root list: keep the order (it defines the
     backup format). Consider deriving it from manifests only with a format test.
5. **`Bindings.xml`** conflicts with the AGENTS.md rule "no XML files". Decide whether
   to replace keybinding registration with Lua (`SetBindingClick`-style) or keep it as
   an explicit exception. Changing it alters user keybindings, so verify first.
6. **Versioning (recommendation only, nothing applied):** the restructuring is internal
   and behaviour is unchanged, but the accumulated scope since 0.52.2 includes new
   architecture and removed legacy fallbacks (bag item identity now requires
   `C_Container`). Consider `0.53.0-beta.1` or a patch, decided by the operator.
   Do not change `## Version:` without authorization.
7. **Release notes:** the `Unreleased` changelog entries cover the rename and the
   restructuring. Before any push, the batch summary must be made self-contained per
   AGENTS.md (changelog coverage since the previous public push, commit `4679eac`,
   release `0.52.2`).
8. **Environment notes:**
   - Git on this machine reports file mode changes (100644 → 100755) for most files.
     Commits use `git -c core.fileMode=false` so that mode noise is not committed;
     decide whether to set `core.fileMode=false` locally.
   - `.wow-api/` is a separate Git repository (WoW API annotations) and is ignored
     in `.gitignore`.

## Commands

- Validator and manifest: `python -B -X utf8 tests/run_tests.py` (slow; includes the
  hanging tabs test, so run per-file for the others).
- Single file: `/tmp/opencode/venv/bin/python -B -X utf8 tests/<name>.py` from the repo root.
- Test dependency: `python -m pip install -r tests/requirements.txt`.
