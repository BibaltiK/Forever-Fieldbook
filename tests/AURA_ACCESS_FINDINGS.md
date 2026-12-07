# Forever target-aura access findings

## Gordunni Mage-Lord and Bloodlust (7 December 2026)

### What survived the fight

The level 45 Gordunni Mage-Lord in Feralas is NPC **5239**. On Forever build **1.60.1.71309**, the saved character logs contained **26 cast rows** for that NPC. Every one had a restricted spell name and ID. There were zero buff rows for 5239 and zero saved spell rows containing ID 6742. Its unlocked account Bestiary entry listed Fireball and Flamestrike. A manual assignment of 6742 belonged to Grel'borg the Miser. There was no `WoWCombatLog*.txt` in the Forever Logs folder. Bloodlust 6742 fits the report, but the surviving records cannot identify which spell the Mage-Lord used on this pull. [Bloodlust spell record](https://www.wowhead.com/forever/spell=6742/bloodlust)

### Why MSBT appears

Blizzard's own saved `Blizzard_CombatLog_Filters.currentFilter` selected profile 3, **MSBT combat**. Its source flags included the player and pet, its settings hid buffs, and its event list omitted successful casts, aura applications and aura refreshes. Fieldbook listens to Blizzard's filtered `COMBAT_LOG_MESSAGE`. It has no dependency on MSBT. That profile filters the live sentences. The Bestiary's saved cast and aura observations come from separate unit events and APIs. An instant can lack both a cast bar and a delivered success event. The saved data does not show which events WoW delivered for Bloodlust. [Blizzard's native filters](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_CombatLog/Mainline/Blizzard_CombatLog.lua) · [Combat message payload](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/CombatLogSecureDocumentation.lua)

### Capture the next application in game

1. Outside combat, use `/fieldbook log all` to select **Fieldbook All**. This profile enables every event and unit group in Blizzard's filter controls, including enemy casts and beneficial auras. It affects Blizzard's tab and the Bestiary feed. Switch back with Blizzard's filter buttons. `/fieldbook log` shows which profile is active, whether messages are arriving, and what the last target aura update exposed. [Blizzard's filter processor](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_CombatLogProcessor/Blizzard_CombatLogProcessor.lua)
2. Use `/fieldbook watchbuff Bloodlust` and keep the Mage-Lord targeted. Use the spell name in your client language. While armed, the addon checks on target aura updates and retries once a second. The named lookup can return a public aura even if a broader query fails. WoW can also withhold the named result. A readable returned ID is printed in chat and saved as **Buff on Gordunni Mage-Lord**. A hidden caster stays unknown. `/fieldbook watchbuff` shows status and `/fieldbook watchbuff off` cancels. [Named aura lookup](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua) · [Aura access conditions](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecretPredicatesDocumentation.lua)
3. In **Bestiary → Combat Log → Live feed**, hover a readable spell link for its ID or left-click it to keep it in **Saved spells**. A sentence can contain two spells, for example a dispel and the aura it removed. Click the spell you want. The resulting **Linked spell** keeps the original time and target context. Only an independent observation can establish a caster or buff recipient. The native sentence itself is opaque to addons. [Blizzard's spell and extra-spell formatting](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_CombatLogProcessor/Blizzard_CombatLogProcessor.lua)

The watch also prints a labelled **AFB** observation in Blizzard's Combat Log tab. The ordinary event handlers still capture readable casts, aura additions and named or unidentified buffs. A changed instance can yield an aura when enumeration misses it. If an observed target buff has a restricted ID, the saved row can be enriched when that same instance becomes readable. Offline tests exercise these paths, including a named lookup returning two different IDs for Bloodlust. Replaying the saved MSBT profile through Blizzard's cached Forever filter code verified selection of all 52 event types and seven unit groups, for both sources and recipients. Verification of the actual Mage-Lord ID needs a fresh live observation. [Aura tests](test_spell_id_window.py) · [Saved-spell and reload tests](test_bestiary_combat_log.py) · [Blizzard source snapshot](https://github.com/Gethe/wow-ui-source/tree/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_CombatLog)

### Standard file logging

Leave **Advanced Combat Logging** off. Type `/combatlog` before the fight and check that the game says logging started. Type it again after the fight to stop. This writes WoW's event records independently of the visible chat filter. Fieldbook's `/fieldbook log` reports both settings. From the `_forever_` directory, this PowerShell command searches the standard logs for the spell and the NPC together. Substitute the localized spell name if needed. [Blizzard's slash command](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua) · [File logging status](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua)

```powershell
Select-String -Path .\Logs\WoWCombatLog*.txt -SimpleMatch 'Bloodlust' |
    Where-Object { $_.Line -match '-5239-' }
```

On a `SPELL_AURA_APPLIED` or `SPELL_AURA_REFRESH` row, check the **destination** GUID for NPC 5239 and read the number immediately before the aura name. Identical source and destination GUIDs establish self-application. On `SPELL_CAST_SUCCESS`, check the **source** GUID. A dispel can also identify the removed buff in its second spell ID/name pair. Aura removal alone establishes that the creature had the aura. File logging has to be active when the event occurs. [Forever combat-file reader](https://github.com/bufurd/forever-combat-reader/blob/main/server.js)

### What the damage meter can recover

After combat, Fieldbook reads retained sessions through `C_DamageMeter.GetAvailableCombatSessions`, `GetCombatSessionFromID` and `GetCombatSessionSourceFromID`. A session can identify the Mage-Lord and group damage, healing and absorbed amounts by spell ID. Incoming damage and avoidable damage need an identifiable attacker from that same encounter. The enemy damage-taken roster identifies victims. A hit against the Mage-Lord gives no evidence that he cast that attack. [Damage-meter API and record fields](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/DamageMeterDocumentation.lua)

The meter has no category for gaining or refreshing a haste aura. Melee swings, an interrupt count or a dispel total cannot establish which Bloodlust variant the creature had or who applied it. The reader imports attributable damage, healing and absorbs, deduplicates overlapping categories, and leaves the other totals in Blizzard's meter. `/fieldbook encounters` reports the last scan and `/fieldbook scan` retries outside combat. [Blizzard's meter categories](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/DamageMeterConstantsDocumentation.lua) · [Meter attribution tests](test_encounters.py)

## September 2026 target-aura tests

Observed in game on 2026-09-24: both GetAuraSlots and GetAuraDataByIndex
throw "Auras cannot be accessed when secret while tainted by 'AzerothFieldbook'".
No aura table or spell ID reaches the display. This differs from cast APIs
returning a secret ID that FontString:SetText accepts.

Inspected Blizzard-generated documentation for Forever build 69977, pinned to
[c6e8998](https://github.com/Gethe/wow-ui-source/tree/c6e89983189e4f626f549204a23c2d2bea93080a):

- [SecretPredicatesDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecretPredicatesDocumentation.lua):
  RequiresUnitAuraAccess is a precondition with FailureMode Error.
- [UnitAuraDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua):
  slot, index, instance-ID, buff-index and bulk aura queries share this precondition.
  UNIT_AURA is marked SecretWhenAurasRestricted; its payload is not an assured
  unrestricted substitute for a rejected query.
- [TooltipInfoDocumentation.lua](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_APIDocumentationGenerated/TooltipInfoDocumentation.lua):
  GetUnitAura and GetUnitBuff also require unit-aura access. Seeing an ID in
  Blizzard's tooltip does not establish that addon tooltip-data queries can obtain it.

Conclusion: the observed failure is an API access denial, not a FontString
formatting failure. No supported combat-time retrieval route was established
by this investigation. Do not infer the buff ID from the cast ID, or describe
the indexed fallback as a confirmed combat fix.

PLAYER_REGEN_ENABLED now rescans the current target and player so still-active
auras can be observed when access returns, without retargeting. Expired auras
cannot be reconstructed by this rescan. Player/player-controlled targets remain
excluded; the historical NPC row may remain until its ordinary expiry.

After /reload, /fieldbook debug opens a selectable snapshot of all its existing
chat output. Select all and press Ctrl+C; long reports scroll. Running the
command again replaces the snapshot. No hidden spell values are exported.
Verify text selection, Ctrl+C, multiline scroll and combat-end recovery in game;
Lua mocks cannot reproduce the client's security or rendering engine.

## Hovered tooltip experiment

AuraTooltipSnapshot.lua post-hooks the existing GameTooltip aura setters. It
does not invoke an aura getter, open a hidden tooltip, inspect tooltip text,
or infer a spell ID. Accessible rendered left/right text is relayed directly
to independent FontStrings in a scrollable snapshot beside the ID window.
Layout uses fixed-size text cells; this is a text snapshot rather than a
pixel-identical copy. Spell-ID visibility depends on the original tooltip.

Only target-NPC buffs and player debuffs qualify. Generic aura setters require
a public helpful/harmful filter, either supplied or exposed by the tooltip
owner. Ambiguous/forbidden tooltips are skipped. The snapshot is ephemeral,
shares the ID window's visibility/opacity/indefinite settings, and expires
120 seconds after the latest capture. Right-click dismisses it. A subsequent
tooltip refresh can create a new snapshot. Displayed durations are historical.

Live test: /reload, hover a buff on an NPC during combat, then move away.
Check that the retained tooltip includes the correct name and Spell ID; repeat
with a player debuff and verify friendly/hostile player buffs are excluded.
If it fails, /fieldbook debug now includes "Hovered aura snapshot" with the
access/relay result. SetText acceptance alone does not prove visible rendering.

### Target hover result: private tooltip, inaccessible to addons

The live report showed no GameTooltip aura callback after hovering an enemy
buff in combat. Further source tracing establishes why:

- [Blizzard_AuraButton.lua](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraButton.lua)
  uses AuraContainerUtil.GetDefaultTooltip() and ShowAuraTooltip for these buttons.
- [Blizzard_AuraContainerUtil.lua](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraContainerUtil.lua)
  returns AuraButtonTooltip, not GameTooltip.
- Both the [Mainline tooltip definition](https://github.com/Gethe/wow-ui-source/blob/c6e89983189e4f626f549204a23c2d2bea93080a/Interface/AddOns/Blizzard_AuraContainer/Mainline/Blizzard_AuraButtonTooltip.xml)
  and its Classic counterpart explicitly set forbidden="true" and
  hideFromGlobalEnv="true". The addon cannot hook or read that tooltip.
- The exported AuraContainerInbound tooltip functions style the tooltip; they
  do not expose its text or provide a snapshot/retention interface.

The hover-copy experiment therefore does not support this native target-aura
path. No further combat reload/retest is required to establish that limitation.
The experimental relay remains limited to accessible GameTooltip paths. Its
diagnostic now names that scope and reports installed hooks and callback counts.

### Player debuff capture confirmed; compact layout and toggle

The user subsequently confirmed an in-combat player Poison tooltip snapshot
(Spell ID 744). This verifies the accessible GameTooltip player-debuff path,
not the private target-aura path described above.

Public text now uses its wrapped height with small inter-line gaps. Secret text
uses a fixed 32-pixel allowance without measuring it. The window shrinks to fit
and only shows its scrollbar when needed. The ? menu's **Retain hovered aura
tooltips** checkbox defaults on and independently controls snapshot capture and
visibility, including when the ID window is hidden. Opacity and indefinite
retention still follow the existing shared settings.
