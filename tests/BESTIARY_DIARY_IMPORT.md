# WoW Forever Diary creatures

Options → Data → **WoW Forever Diary** (or `/fieldbook diary`, with `confirm` to write)
adds the logged-in character's creatures to the Bestiary that is active (account-wide when the
Bestiary's account tracking is on, otherwise the character's).

- Creatures come from the diary's kill records (`mobs`, keyed by creature ID) and sightings
  (`sighted`). The name comes from the sighting or from the account-wide creature list
  (`WFDiaryDB.creatures`, the same ID). A creature needs a name and a level; without them it is skipped.
- Kill records the diary keys only by name (no creature ID) are not imported and are reported with their kill count.
- Entry: name, level (min and max), zone, rank (from the diary's class: Elite, Rare, Rare Elite,
  World Boss), category from the diary's family, kills.
- Points: the Bestiary's credit for the creature stores `importedKills`. `GetKillReward` counts
  kills minus imported kills, so imported kills earn no points and no milestone stars. Recorded
  kills after the import score as usual. Backups keep the field in the credit record.
- The Bestiary's point ledger must exist (open the Bestiary once and `/reload`). Without it the
  import refuses: a missing ledger would make the next load derive points for the new entries.
- Existing and deleted creatures are left alone. Each storage imports once
  (`store.diaryImport.bestiary`). A failed import restores the Bestiary exactly.
- Abilities, behaviour, loot and damage are not imported (the diary does not record them).

Tests: `python -B -X utf8 tests/test_diary_bestiary_import.py`. Live check, not yet performed:
enable WoW Forever Diary, open the Bestiary, import, `/reload`, and confirm the kill totals show
while the points in the Bestiary do not change. Also check a backup export and restore.
