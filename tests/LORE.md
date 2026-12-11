# Lorekeeper's Chronicle — 0.16.0

Lore remembers what you found out and what you still do not understand. Atlas
continues to own its existing geography. No bundled lore text, canonical answers,
quest walkthrough, automatic relationship inference or rewards are added.

## Implemented interaction

Open a supported readable, wait for its text, leave the source, then select the
writing in Lorekeeper's Chronicle. The Entry reader displays saved pages, gaps,
capture labels, passages, personal notes and received reports. It works without
the source and saves each work's reading position. Entry is the default view.
The Location toggle highlights while showing the map; switch it off to return
to Entry. It uses a separate `CreateAtlasMap` instance at the exact Atlas anchor
`(632, -205)`.

The shared Options page contains three character settings in
`ForeverFieldbookDB`, initialized only when missing:

| Option | Default | Behaviour |
| --- | --- | --- |
| Automatically archive readable lore | ON | Quiet capture during supported interactions, independently of which section is open. OFF prevents new automatic capture and cancels traversal. Stored sources, editing and explicit capture/transcription remain available. |
| Only archive pages I open | ON | Restricts automatic capture to pages presented by normal reader navigation. No automatic page requests. OFF enables bounded whole-book navigation where capabilities permit; turning it back ON cancels further navigation. |
| Automatically record mail I open | OFF | Copies letters with readable text when opened in the default mail window. The Copy button beside Reply works independently of both book settings. |

Whole-book capture can turn the original reader's pages. Keep the interaction
open until it completes. A discreet reader footer shows progress; the Lore page
shows actionable capture status. Player navigation or scroll input wins. Source
closure, changed context, restrictions, translation delays, timeout or capacity
limits preserve already captured text and leave an honest partial/interrupted
status. No background operation reopens the interaction or switches the Fieldbook.

Capture / retry explicitly saves the current ready text, including ambiguous
correspondence the automatic path excludes. With automatic capture OFF it saves
only that displayed page. With automatic capture ON and the restriction OFF it
may retry whole-book capture for an eligible source. Manual transcription remains
available even when item-text APIs are absent. Manual source passages are labelled
as transcribed; observations and interpretations remain distinct.

Captured pages are not marked “read.” Page labels distinguish normal display
from automatic retrieval; no dwell-time inference is made. A source's claim
does not become established truth because it was preserved.

## Mail

**Copy** saves the subject as the writing’s title and original source title,
the sender as its source name and page sender, and the body as one complete
source page. The source kind is `mail` and the subtype is `Mail`. The envelope
in the catalogue identifies the entry. An exact body already present in a
writing’s source pages, source transcriptions, or received sources greys the
Copy envelope. A repeat click displays an error. Reading the same letter again
with automatic recording enabled is silent.

The mailbox integration follows the stock reader’s selected inbox index on
display and refresh. The index is temporary and never used as a saved identity.
[Forever mail reader](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua)
and [mail window layout](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_MailFrame/MailFrame.xml).

For live verification, open a letter with attachments and use Copy. Check the
tooltip, the saved sender and body, the envelope in the list, and repeat-click
feedback before and after a reload. Enable automatic recording and switch
between two letters with the same subject and different bodies.

## World and item lore tooltip status

`LoreTooltips.lua` appends **[FFB] Chronicle: Unread** to a live world-object
`GameTooltip` or item-link tooltip when the source has no matching stored text.
Known gaps instead show **[FFB] Chronicle: Missing pages (1, 3, 5)**, ordered
by page number. The prefix and
section label use FFB cyan (`80d0ff`); the hint uses native tooltip gold
(`1, 0.82, 0.14`). A colour reset keeps the status colour off the prefix.
The existing master `showTooltips` preference controls the line immediately.
Its recognition metadata contains only readable game-object/item IDs and English
source titles, referenced from the installed Spoken Readables owner index,
plus the existing Draconic for Dummies object. Spoken is not a dependency.
Of the 269 indexed items, 265 contain text. Faded Photograph (11108), Snapshot
of Gammerita (9330), Of Love and Family (14679) and Crude Map (21037) have no
written pages. Their IDs are excluded from the first tooltip in every locale.
The corpus regression checks the complete page list for each item. A libram with
several illustrated pages and one written page still qualifies.
An item's name alone, or a generic readable flag, is not sufficient. Unlisted
custom items remain unlabelled until reliable eligibility metadata is available.
Known IDs recognize localized tooltips; English title fallback works without
an exposed ID. Archived custom source titles are also recognized. Unlisted,
unarchived custom sources without a known ID/title have no status line.

Lookup uses the active character/account journal and immutable source titles,
so entry renames, deletion and reload are respected. A matching writing must
contain saved pages or a source passage; notes and empty placeholders do not
count. Received source pages count under the report's own title, including
when attached to a differently titled entry. Complete sources have no hint.
Partial sources enumerate gaps from the known beginning (normally page 1) to
the known last page or highest captured page; unknown trailing pages are never
invented. A partial source without any known numbered gaps also adds no hint.
“Unread” is shorthand for not stored; no personal reading or understanding is
inferred. Matching report snapshots are checked separately: pages from distinct
versions are never combined by tooltip lookup. This
title-level hint is not a new capture identity and never merges same-titled writings.
Explicit differing GameObject identities and differing local capture locales
do not match. A tooltip with a known ID and a shared catalogue title requires
that particular item or object ID. An anonymous archive of *Crystallized Note*,
for example, leaves both items’ Unread hints available. The tooltip's lookup
index rebuilds only when the journal revision changes.

With automatic archiving enabled, a recognized item on the primary tooltip adds
one title to the active journal under its item ID and locale. The entry remains
**Unread** through repeated hovers and reload. Its first captured page fills the
same record, keeps its reference and annotations, and triggers the recording
notice and Annals discovery. The display toggle controls the hint independently.
Standalone chat-link previews and world-object hovers are read-only.
A known writing that initially supplies a single empty or image-only page stays
unread while the reader retries for its text. Empty pages within longer books
keep their place.

Only live world objects and positively identified readable items qualify:
creatures, ordinary items, player correspondence, missing/restricted identities
and unrelated resources/containers are excluded. Hidden
Lore, blocked initialization and incomplete/read-only archive views suppress
the line. Native rebuilds and repeated callbacks do not duplicate it. The
Object and Item TooltipDataProcessor callbacks use the native tooltip data.
World tooltips are checked against a fresh cursor snapshot. Guarded
SetWorldCursor / OnTooltipSetItem hooks are fallbacks where the required
tooltip-data APIs are available. Status text wraps through the native tooltip.

`python -B -X utf8 tests/test_lore_tooltips.py` covers Unread and missing-page hints,
capture/rename/delete/reload, reports, partial/manual source text, localized and
custom sources, GameObject GUIDs, duplicate callbacks, scope isolation,
restricted/missing data, paused/read-only archives, cyan/gold styling, the
master tooltip switch, readable item IDs, item-link tooltips, player-letter
exclusions and the fallback hook.
Native acceptance remains pending: after `/reload`, hover a new known world
book, archive it, then hover again; repeat after deletion and another reload.
Check a localized source, Draconic for Dummies, an incomplete book, a chest,
herb, NPC, eligible readable bag item, ordinary bag item and a linked readable.
Capture nonconsecutive pages, confirm their ordered gap list, then fill the gaps.
Hover The Pariah's Instructions before opening it and verify one unread entry
with no pages. Open it, check that the entry fills, then reload. Check that
Faded Photograph has no Chronicle hint or entry on first hover and after opening.

On 2026-11-16, 150 focused tooltip, merge, capture/model, reader, report,
translation, account, Annals, backup and integration checks passed. The 14
preservation checks also passed against the actual work/archive/location
limits. All 98 runtime Lua files compiled under Lua 5.1; manifest checks and
`git diff --check` passed. The Annals remapped-link audit also passed.

On 2026-11-17, the required `python -B -X utf8 tests/run_tests.py` runner
completed with **132 test files, 0 failed**, including navigation/widget reuse,
capacity preservation and lifecycle stress checks. All 98 runtime Lua files,
manifest, bindings and version consistency passed. Full validation exposed and
fixed ambiguous durable-reference lookup: distinct record owners are refused,
while aliases of one canonical entry remain valid. A focused regression now
covers both cases. The standalone protected-action test uses the shared Lua 5.1
harness so the normal runner finds the locally installed pinned dependency.
Native hover/merge acceptance remains pending.

## Optional Spoken narration

`LoreSpoken.lua` detects the loaded `Spoken` API (compatible with version 1) and
`SpokenReadables` capabilities without a required dependency. Preserved writing
pages match the Readables corpus or same-locale pack indexes using Spoken's
normal and legacy HTML checksums, with its unique-checksum fallback. Title-only
matches, live ItemText state, missing pages, personal notes, passages and player
translations are excluded. No missing archive text is filled from Spoken.

The title's Play/Stop control follows the selected page; the overview uses the
first matching preserved page. It hides for unavailable recordings, discovery
locks, disabled parts and Location view. Before playback it rechecks the
Readables tab, the book's discovery (`IsBookFound(book)`, or Spoken's
Unlock Unfound Readables setting) and `HasAudio(page)`. Spoken's Compendium
index is not consulted, because it omits books that exist only in a language
pack; the discovery lock still applies to them. It then calls
`PlayFrom(page, true, true)` so archive playback is deliberate browsing and does
not mark the book found/read. Spoken's whole-book option can narrate later pages,
including pages absent from the archive. Stop removes only that book's narration.

Focused synthetic checks: `python -B -X utf8 tests/test_lore_spoken.py` and
`python -B -X utf8 tests/test_lore_ui.py`. Native acceptance remains pending:
test absent/disabled Spoken and Readables, missing voice packs, a found voiced
book away from its source, page changes, Play/Stop and external queue completion,
long titles, discovery locks, and unchanged found/read history after `/reload`.

On 2026-11-16, all 8 Spoken tests, 18 Lore UI tests and 2 focused Fieldbook
integration tests passed; all 97 runtime Lua files compiled under Lua 5.1 and
manifest/version checks passed. A local smoke check also matched 451 nonempty
pages from the installed Spoken corpus whose captions retain the indexed source
checksum, using Spoken's actual checksum implementation. These are synthetic
checks, not observed native playback. The broader navigation stress run was
stopped; the full suite was not run for this change.

## Player translations

Translations use the existing copy/paste sharing workflow with other players:

1. Export the original source with **Share → Export report**.
2. The helper imports it, selects a received source page in the reader and uses
   **Sources / manage → Add translation of selected text**.
3. Enter the original and translation languages, then type readable text or use
   **Use captured text…** to explicitly choose a different locally captured page
   with the same title. This only offers candidates; it never merges by title or
   claims the selected page is a correct translation. A helper who understands
   the source can encounter it in-game first to capture its readable version.
4. Save, then export **Local sources**, leaving **Passages / translations** on.
5. The requester selects their original entry, imports the reply, checks
   **Attach to selected entry**, previews it and accepts.

The reader offers translation and original-snapshot rows. Language labels,
translator credit and page number travel with the exact original raw text;
forwarding preserves them. The helper's current character supplies the local
credit. Imported names, languages and accuracy remain player claims. Translation
does not replace source pages, establish understanding, grant encounter credit,
or automatically decode WoW's language substitution. Multiple contributions stay
separate, including identical translations for different originals or authors.
Translations are shareable passages; private original passages cannot be used by
the translation form. Existing notes/interpretations remain excluded by default.

Lore report content schema 2 adds bounded translation metadata. The `AFBLR1:`
length-prefix envelope is unchanged. Schema 1 reports normalize to schema 2;
legacy reports cannot contain translation fields. Installed-addon version checks
remain mandatory on incoming reports. Storage and report byte caps include the
original snapshot, with refusal rather than truncation. No automatic delivery is
introduced. `test_lore_translations.py` covers round trips, forwarding, reload,
legacy schema, invalid metadata, capacity, privacy, drafts, captured-text choice
and both reader versions. Live check: two players on this build exchange an
Ameth'Aran page, attach the reply, switch original/translation and reload.

## Client capability investigation and boundaries

The installed addon workspace does not contain an extracted Forever item-text
implementation. Reference-only investigation used the Classic client UI's
[ItemTextFrame.lua](https://raw.githubusercontent.com/Gethe/wow-ui-source/classic/Interface/AddOns/Blizzard_UIPanels_Game/Classic/ItemTextFrame.lua)
and generated
[ItemTextDocumentation.lua](https://raw.githubusercontent.com/Gethe/wow-ui-source/classic/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemTextDocumentation.lua).
These establish the reference design, **not Forever compatibility**.

The production adapter feature-tests public globals and guards calls/results:

- `ITEM_TEXT_BEGIN`, `ITEM_TEXT_READY`, `ITEM_TEXT_TRANSLATION`,
  `ITEM_TEXT_CLOSED`, and world-leaving invalidation.
- `ItemTextGetItem`, `ItemTextGetText`, `ItemTextGetPage`,
  `ItemTextGetMaterial`, `ItemTextGetCreator`, `ItemTextHasNextPage`.
- Whole-book mode additionally needs `ItemTextPrevPage`, `ItemTextNextPage`,
  `hooksecurefunc` and `C_Timer.After`. Secure post-hooks observe takeover;
  existing handlers are never replaced. No hidden-page fetch API was established.

With the stock reader, two consistent samples after READY stabilize the text
and final-page signal. A new session binds its source metadata at READY because
BEGIN can still expose the previous book. If Fieldbook misses BEGIN, it can
recover after the native event handlers show the stock reader.

Dialogue UI unregisters the stock reader's book events and can fetch another
page on the next frame. The Chronicle copies eligible text during READY, even
when the interact key opened the book and Fieldbook missed BEGIN. After a close,
recovery in a hidden reader requires a fresh click or a live item or object
opener. A new BEGIN also starts a visit. A late READY during world departure
cannot restart capture. [Dialogue UI 1.0.7-d book reader](https://github.com/Peterodox/YUI-Dialogue/blob/v1.0.7-d/Code/Book/BookUI.lua)

The default saves the opening page. Whole-book mode also saves each additional
page Dialogue UI fetches and labels it automatically retrieved. A loading page
numbered zero can settle to page one. When the client supplies no usable page
number, the Chronicle preserves the opening text as unnumbered. A verified
click on a catalogued English world-object name can identify the source even
if the tooltip disappears and the reader heading differs.

When switching books, a click on the next book can precede two close events for
the previous book. The next opening retains that click. An outstanding page
from the previous book cannot claim it. If the primary tooltip stays visible,
Fieldbook asks WoW to refresh it when the Chronicle hint changes.

On 2026-12-09, the released Dialogue UI 1.0.7-d event listener and page cache
ran alongside Fieldbook in the Lua 5.1 test harness. Fieldbook 0.52.0 missed
the second book following the duplicate close in all four combinations of
addon event order and capture mode. The corrected tracker preserved the
appropriate pages in all four. Dialogue UI issued all page turns. Returning
events to the stock reader also preserved manually opened pages in a fresh
archive. The harness supplied WoW events and getters and skipped visual layout.
Regression coverage in
`test_lore_replacement_reader.py` also checks the stored text, tooltip and
archive after reload.

Traversal first moves backward to page 1, then forward one ready page at a
time. A known beginning, stable terminal indication, and every required captured
page establish completeness. The native adapter accepts successful Classic
truthy/nil next-page results as well as booleans; an unavailable or failed
accessor remains unknown. Classic's page zero is normalized only for a terminal
single-page source; unsupported pagination remains partial. Earlier missing
pages are not inferred from a page count. The original page and scroll are
restored only for the same active interaction and absent player takeover.

Stabilization is delayed by 0.05 then 0.12 seconds; normal navigation waits at
least 0.15 seconds. Each requested page has a six-second timeout, extended for
an announced translation up to 30 seconds. At most 768 navigation requests and
180 seconds are allowed per traversal. There is one active traversal and no
per-frame lore scan. Delayed callbacks carry their session/generation identity.

With the stock reader, every ready page is considered for capture. Forever’s
BEGIN and READY events carry no item or object ID. [Forever item-text event definitions](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemTextDocumentation.lua)

When the player right-clicks a recognized source, the tracker retains the
source kind, localized name and available ID. It checks the item under the
mouse or the world cursor. A bag slot's current ID takes precedence over an
outdated tooltip. A bag addon's hyperlink button can supply the visible item
when that button owns the primary tooltip. A native bag-use callback can also
confirm the visible item, including when the reader opens synchronously during
the use. A primary item tooltip can list an unread item before any click.
A standalone chat-link preview cannot identify a later reader.

The next ItemText, gossip or quest opening can claim the click within ten
seconds. Once claimed, it belongs to that reader through delayed text and
page turns. The click also identifies a single page with a changed or missing
heading. Another mouse-down replaces an unclaimed click. Mail, changing worlds
and disabling Lore clear it. A conflicting native opener takes precedence.
If a clicked world object has only a name, the Chronicle retains that name
and the displayed heading without assigning a numeric ID.
If the player closes the stock reader before a second sample, the first READY
event still supplies the displayed text. Its last-page boundary stays open
until the reader confirms it on a subsequent visit.

A reader Item GUID can supply the ID directly or through its inventory
location. A GUID seen only at BEGIN and a recently used bag slot can corroborate
one another when they identify the same item, even if the displayed heading
differs. Without a recognized click, either candidate on its own must match
the ready heading to the item name or, for a known, quest or slot-confirmed readable item, its short native
description. The latter match accepts the quoted or unquoted subtitle. New
identified item captures use the inventory name for the entry and retain the
reader heading as the source title. Both remain searchable after a personal
rename. [Forever item information fields](https://raw.githubusercontent.com/Gethe/wow-ui-source/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua)

A right-click can identify a slot through the bag button, a child of that
button, or the clicked owner’s visible native bag tooltip. The slot must be
flagged readable or contain a predefined readable
item ID. A readable slot’s localized name can corroborate the heading before
the item cache fills. Bag candidates expire after ten seconds.
Cold item data gets up to twelve quarter-second retries. A matching world-object
ID and name at the cursor or interact key can identify an uncatalogued plaque.
The Object tooltip callback supplies its own snapshot even if the live cursor
has moved. A world right-click refreshes the candidate after a long hover.
When the creator API is absent and the opener is unknown, an English
catalogue heading plus a native Next page or page number above one can identify
a carried book or a world book. A heading unique across both catalogues can
reuse an item ID already recorded in the same locale when the reader supplies
this pagination evidence or a public empty creator. Other heading-only captures
keep the source ID unknown. The fallback requires no competing opener and
respects mailbox exclusions. A bag hook arriving after a replacement
reader saved the first page can still identify a source switch on later pages.
A replacement reader can hide the stock frame during passive capture. Automatic
navigation requires visible stock controls.

A public empty creator result permits ordinary reading without a known source ID.
When the creator API is absent, a verified item can qualify independently of the
catalogue. A named author or a restricted or failed author check still requires
positive game-writing evidence, such as a quest item or a known game writing.
The generic ItemText reader skips automatic capture at the mailbox and for a carried Plain Letter.
The separate mail option applies to the open mailbox letter. The Chronicle
status gives the reason when it skips a page. Explicit capture remains available.

**Gurubashi regression and catalogue coverage.** Item 3899 was already in the
item catalogue. The old fallback consulted only world-object headings, so an
otherwise eligible bag tooltip could keep showing Unread after opening the
11-page book. The regression in `test_lore_items.py` opens the volume without
an opener, verifies the missing-page hint after page one, then verifies every
page and the completed archive after reload. It also exercises single-page
slot/GUID capture and multi-page heading capture for every bundled source.
With `Spoken_Readables/Data/Books.lua` installed alongside Fieldbook, the
same test file checks each upstream owner ID, tests whether any page contains
writing, and replays the pages through the reader fixture. Changes to the
upstream catalogue or an item's text classification are checked against the
bundled metadata. On December 6, 2026 this comparison covered 269 item IDs,
106 world-object IDs and 1,174 page deliveries. Fieldbook also recognizes
the *Draconic for Dummies* world object. These are offline checks and the
runtime works without Spoken.

`test_lore_clicked_sources.py` renders the hint for each catalogued item and
object, right-clicks it, removes the opener and delivers one page under a
different heading in a non-English locale. It verifies the raw text, personal
viewing, precise source identity and cleared hint. Additional cases cover
name-only world objects, delayed dialogue and hidden replacement readers.

In Forever, reload and open *Legends of the Gurubashi, Volume 3* from the bags.
With both capture options enabled, open page one and close the reader after
the recording notice. The item should report page two missing. After opening
all eleven pages, verify one complete writing and a clear tooltip after reload.

For the Darkshire report, reopen **The Birth of the Lich King** in the Town Hall
at 72.0, 46.7 with automatic archiving enabled. With only opened pages enabled,
close after page one and check that the tooltip lists page two as missing.
Read through page ten, close, and verify one complete writing after a reload.

For live acceptance, reload and open **Manual of Engineering Disciplines** (10789)
from the bags with automatic archiving enabled. Check the first page, advance a
page, close and reopen. Verify one writing, the displayed text under the correct
page numbers and a tooltip reflecting the saved pages. Check an uncatalogued
plaque and a saved personal letter in the same session.

Quest writings save `subtype = "Quest item"` through the existing entry/report
field, and item captures save `identity = "item:<id>"`. The overview and page
metadata show the source type; local pages also show the item ID. Reports retain
the source type without adding protocol fields or asserting a local encounter.
Closing/leaving clears pending item context. Late bag post-hooks can enrich a
synchronous READY before stabilization; confirmed identities are then rechecked.
`test_lore_items.py` covers these paths using synthetic text, including the
Translated Letter from The Embalmer item ID (3248). The user's screenshot and
reader description confirm the quest label and normal parchment reader, but the exact native creator result
was not observed. Live acceptance: `/reload`, reopen that letter and another quest
writing, confirm saved text/type/ID, close and reread, then reload and check the
archive and tooltip. Check that the book option alone skips player letters and inbox mail. The reader
must stay open until the text settles.

On 2026-11-17, 132 focused capture, tooltip, reader, report, merge, translation,
account and background-integration tests passed, and all 98 runtime Lua files,
manifest, bindings and version checks passed. The previous tracking adapter
reproduced the ambiguous-correspondence refusal for the same synthetic quest-item
fixture. Native client inspection timed out, so this is not a live confirmation
of the letter's creator signal or capture. The broader section-navigation stress
run was stopped; the full suite was not run for this correction.

Regression coverage includes stale BEGIN metadata followed by a different world
book, READY without BEGIN, reader visibility after event dispatch, cancellation
before recovery, and a false no-creator result. The Westfall report of
“Aegwynn and the Dragon Hunt” still needs a live reread to verify the client path;
the deterministic fixture uses synthetic page text, not a bundled book database.

World ItemText readers can supply a GameObject GUID through the interaction's
`npc` unit. The Chronicle then stores `gameobject:<id>` alongside the displayed
page. When that unit has no GUID, a catalogued world-cursor object sampled at
BEGIN can supply its ID if the reader title matches, there is no item opener,
and the reader has no named author. Hovering alone never archives text.
Other unidentified sources retain the generic creator check. Live acceptance
for Archbishop Alonsus Faol (177199) is to reopen the plaque, check the saved
inscription and hover again to verify the Unread hint clears. Repeat with the
interact key and the mouse. BEGIN samples the soft-interact object and world
cursor. If the click dismissed the tooltip, its last recognized object is
available for up to two seconds. These candidates require a matching reader
title. A title-only object tooltip can corroborate the title without assigning
an ID. A known item's direct interaction GUID can also identify a reader with a
different heading or uncached item info. Tooltip lookups include exact source
identity and locale when the archived heading differs.
Compatible numbered captures with the same source title, locale, kind and
optional identity can extend one writing across separate visits, including
disjoint partial reads. Overlapping pages must have identical raw source text,
and known page boundaries must agree. Conflicting versions remain separate;
ambiguous disjoint pages never choose between conflicting existing versions.
Unnumbered, manual and received text is not promoted into local captured pages.
Repeated events in one session remain idempotent. Read-here is always the
interaction location, including for a carried item; found-here is never
inferred from opening it.

Version 0.16.3 keeps same-source adjacent page BEGIN events in one session and
handles READY delivered before a post-call navigation hook. Earlier builds kept
separate saved captures because durable aliases were unavailable. The current
implementation consolidates compatible historical captures at load and after
capture. Each merge stages a detached union and validates every collection and
the 4 MiB/32 MiB limits before publishing. Failure leaves both records intact
and never turns a successfully captured page into a failed capture.

The selected record survives when present; otherwise the oldest record survives
with deterministic ID ordering for equal dates. Differing annotations become
private annotation passages; original pages, passages, locations, reports, tags,
read flags and reading positions survive. The additive schema-1 `aliases` table
retains retired IDs, durable references, export keys and extension metadata.
Alias bytes count toward archive capacity. Get/open/update/delete paths resolve
aliases, IDs remain reserved after deletion, and links never retarget a newly
recaptured book. Annals resolves both durable and historical timestamp links.
Distinct records claiming the same durable reference are treated as ambiguous
and unavailable; multiple aliases pointing to one canonical record remain valid.
Account imports remap alias destinations and retain their original export keys;
whole-Fieldbook backups preserve the complete alias table. Report wire format
and version gates are unchanged. Reloading a consolidated archive is idempotent
and emits no new capture announcements. Delete an entry using
**Sources / manage → Delete entry…**, then confirm. Deletion sets no blacklist;
opening the source again can archive it normally. Reopen pages missing from old
captures: text never received cannot be reconstructed. Live verification remains
required: reread The Guardians of Tirisfal, open every page, reopen it, reload,
delete it, then capture it again and confirm one ordered archive remains.

## People, landmarks and investigations

Record current Person uses the actual supported NPC interaction, or a supported
creature target outside an interaction. A target-only position is an observation
position, not proof the NPC is standing there. Save Passage is deliberate:
`GOSSIP_SHOW` / gossip updates use `C_GossipInfo.GetText` or `GetGossipText`;
`QUEST_GREETING`, `QUEST_DETAIL`, `QUEST_PROGRESS`, and `QUEST_COMPLETE` use the corresponding
displayed quest text functions. Capture validates the actual `npc` context,
never an unrelated target. Missing identity is labelled Unidentified speaker.
Closing the dialogue invalidates the snapshot. No branches or quest actions are
selected. Vendor services and combat evidence stay in their original journals.

Objects and items identified as the source of those quest panels also support
automatic writing capture and Capture Current. The archive records the displayed
panel only. If the text or source is late, sampling continues briefly until the
dialogue closes, changes, or yields the writing. Ordinary NPC quest and gossip
text remains available through Save Passage.

Record Landmark offers current position as an observation starting point. The
location editor can distinguish observation, landmark, reading, encounter,
deliberately established finding, reported and merely mentioned places.
Landmark map placement is deliberate and reviewed before saving. Text-only
places do not create markers or Atlas discoveries.
When no map is recorded or deliberately selected, Location shows a darkened
copy of the player's current map with the shared Atlas dimensions, anchor and
border. This fallback saves no location. Verify this empty state in the client
alongside recorded locations and deliberate map selection.

Mysteries hold a question, description, theory, private notes, next step and
Open / Investigating / Resolved by me status. They can reopen. Related searches
known records through narrow read-only adapters. References keep their labels
when the source disappears; removing a link or mystery never removes evidence.
Bestiary, Atlas, Almanac, Ledger and Treasure use supported open/select paths;
Gathering lacks a direct arbitrary-entry opener, so its reference shows the
known label for manual navigation rather than changing that section's API.

## Persistence, provenance and limits

Schema 1 uses `ForeverFieldbookLoreDB` in character mode or
`ForeverFieldbookAccountDB.sections.lore` with Account-wide tracking enabled.
Other sections' resets/backups remain independent. Existing entries import once
per character with collision-safe IDs and alias destinations. Compatible captured
writings may then consolidate in the selected store; original export keys,
reader positions and Atlas reference ownership survive. The original character
store remains intact. See [ACCOUNT_TRACKING.md](ACCOUNT_TRACKING.md).
Missing fields initialize additively. Unsupported saves use a detached read-only view; malformed entries
remain in the saved store and are omitted with a notice. Lore option values
survive Bestiary reset. No migrations repurpose another journal.

Raw source text is immutable evidence. A display/search projection strips
unsupported HTML, images, action hyperlinks and colour commands, retaining
paragraphs, punctuation and Unicode. No content is evaluated, and the reader
does not invoke link actions. The original received text remains stored.
Personal annotations and received report snapshots are separate. Origin
(captured, manual, received) and nature (source, observation, account,
interpretation) are independent. Reported automatic-capture claims are not
treated as verified local capture.

Limits refuse additional material with explicit errors; old books are not
pruned: 2,000 entries, 256 pages and 256 passages per work, 128 KiB per source
page/passage, 4 MiB per entry, 32 MiB archive content, 100 local locations,
100 relationships, 32 tags and 32 distinct received evidence revisions per entry. No source
is silently shortened to fit. Search projections are cached per changed entry.

Location capacity alone does not veto a valid captured page. At a new 101st
reading location the page is archived, locations 1–100 remain unchanged, and
the existing capture status says: "Page archived. This reading location was not
saved because the entry has reached the 100-location limit." The declined location
is also excluded from session evidence and byte accounting. A duplicate page
remains archived and gets the same location warning; a new page at an already
known location needs no location warning. All independent page, entry and archive
limits still fail normally. Optional consolidation notices can accompany this
success without weakening preservation. `test_lore_preservation.py` covers these
boundaries and the player-visible tracking status.

## Sharing path

Reports uses the existing section-report copy/paste, same-version envelope,
literal codec, preview and acceptance conventions. The current Bestiary wire
schema and points policy have no generic section dispatch; **Lore addon-message
delivery and Knowledge pricing are unavailable**. No control claims it sent a
report, and nothing is charged or awarded.

Export one entry, select local sources or a received report to forward, and
choose pages, passages, locations and optional references. Private notes,
descriptions, theory, next step, tags, personal status and private passages need
explicit inclusion. Preview shows exactly the selected text; references contain
labels, not connected records or foreign local IDs. A report never expands into
an entire linked investigation. Copy the prepared envelope and send it yourself.

Import a pasted envelope, optionally record who supplied it, Preview, then
Accept. The envelope's sender is a claim; copy/paste cannot authenticate an
actual sender. The recipient's entered sender is stored separately. Imported
pages stay in reported snapshots with source/method claims and receipt time;
they never set personally-viewed/encountered flags. Imports may attach to an
explicitly selected same-kind entry without replacing notes or local source
text. Unchanged re-exports deduplicate by original source/work identity and the
complete selected evidence, ignoring envelope sender, export time, receipt data
and installed-addon version. Page batches, text, references, locations,
passages, annotations and provenance (including evidence timestamps) remain part
of the revision. Identical text from independent original identities stays
distinct. Forwarding and exporting shared account Lore retain the original
identity while recording the current transmitter.

The initial snapshot and its receipt remain intact. An unchanged import updates
one `latestReceipt` (claimed sender, export time, import time and optional
recipient-entered sender), visible alongside the original receipt in report
details and reported source pages. Intermediate deliveries are not retained;
metadata cannot grow with the number of deliveries. Receipts are local metadata,
not new wire fields. AFBLR1 and the same-installed-version transfer gate remain
unchanged.

Historical redundant snapshots are neither deleted nor consolidated on startup.
They retain their list positions, contents and original receipts; equivalent
snapshots count once toward the 32-revision capacity. A pre-fix store could have
at most 32 snapshots, hence at most 31 redundant copies. The physical validation
ceiling is consequently 63 (32 revisions plus 31 preserved historical copies),
while new imports only append genuinely distinct revisions. Existing 4 MiB work
and 32 MiB archive byte limits still apply, including historical duplicates and
receipts. A byte-full historical store can still refuse additional evidence or
receipt metadata; nothing is pruned to make room. No new report IDs or persisted
deduplication index are allocated on reload.

Historical report versions remain
readable after an addon update; new transfers require the same installed version.

Envelopes have a 1 MiB limit with bounded strings, lists, depth and node count;
unknown fields, invalid enums/coordinates/types, extra data and unsupported
versions fail before mutation. There is no code evaluation or decompression.
Oversized works require deliberately selected page batches, never truncation.
Acceptance stages a validated replacement before committing it, and no currency
transaction occurs.

## Validation record

Implementation ownership:

| Files | Purpose |
| --- | --- |
| `LoreJournal.lua` | Archive schema, compatible writing merges, durable aliases, source variants, notes, queries, limits and provenance. |
| `LoreTracking.lua` | Guarded item-text lifecycle/traversal and deliberate NPC/quest passage capture. |
| `LoreTooltips.lua` | Catalogue recognized items on hover and show unread or missing-page hints for eligible items and world lore. |
| `LoreSettings.lua`, `LoreIntegration.lua` | Character option defaults, background startup and read-only references to known other-section records. |
| `LoreBook.lua`, `LoreEditors.lua`, `LoreMap.lua`, `LoreReferences.lua` | Catalogue, stored reader, four-kind editing, relationships and independent Atlas-style location view. |
| `LoreReports.lua`, `LoreReportUI.lua` | Selected-source reports, exact previews, bounded literal validation and atomic import. |
| `ForeverFieldbook.lua`, `Forever-Fieldbook.toc`, `FieldbookSections.lua` | Additive loading, SavedVariables, initialization and replacement of the existing Lore placeholder. |
| `BestiaryPages.lua`, `BestiaryJournal.lua` | Add the required shared Options group and preserve only the two new Lore preferences through Bestiary reset. Existing Bestiary behaviour/data are otherwise unchanged. |
| `tests/test_lore_*.py`, `tests/test_fieldbook_tabs.py` | Focused model/capture/report/widget checks plus real section order, Options and integration regressions. |
| `AGENTS.md`, `README.md`, `CHANGELOG.md`, architecture/navigation/verification notes and this guide | Version 0.16.0, current feature boundaries and honest verification status. |

The pre-existing 0.15.40 edits in `LedgerMap.lua` and `tests/LEDGER.md` were
preserved. They are not part of the Lore implementation. No commit, push, tag,
publication or release was performed.

Automated tests use Lua 5.1 through pinned lupa 2.8. `test_lore_journal.py`,
`test_lore_tracking.py`, `test_lore_reports.py`, `test_lore_ui.py`, and the extended
`test_fieldbook_tabs.py` cover model, lifecycle, privacy, reports and widget
control flow. The required command remains `python -B -X utf8 tests/run_tests.py`.
On 2026-09-28, the final required runner completed at version 0.16.0:
**56 test files, 0 failed**. The four focused Lore files contain **68 tests**
(17 model, 26 capture, 10 reports, 15 UI). The section integration file also
passed its 14 tests. All **77 Lua files** compiled under Lua 5.1; TOC contents,
bindings and release-version consistency passed. `git diff --check` passed.
The bundled Python 3.12 interpreter ran the unchanged runner/arguments because
Python was absent from PATH; the pinned lupa 2.8 dependency was installed in
the existing test-harness dependency location outside the addon repository.

Static review establishes API guarding, module loading, section isolation and
matching map geometry. **No in-game Lore behaviour has been observed in this
implementation session.** Mocked ready events, source attribution and traversal
do not prove that Forever exposes the reference semantics. Existing unrelated
operator confirmations remain recorded in VERIFICATION.md.

## Outstanding in-game acceptance

At Stoutlager Inn, hover an **Unread** world book and note its title. With
Dialogue UI’s book reader enabled, open it, close it and hover it again.
The opening text should be in the Chronicle. A one-page book should lose the
hint. A multi-page book with **Only archive pages I open** enabled should show
the next known missing page. Turn that option off, reopen the same book, then
check the final page and tooltip after `/reload`. Repeat with the stock reader
on the same character and archive setting. The reported book title, client
event sequence and outcome at the inn still need live confirmation.

1. Open a single-page world readable with both options ON. Verify one captured
   page, original title, truthful location and saved text after leaving and
   `/reload`. Check the terminal/page-zero semantics in this client.
2. Open a multi-page book with Only archive pages I open ON. Wait without
   clicking: no other pages may turn or appear. Open subsequent pages normally;
   confirm ordered capture, no duplicates, and no claim that you read them.
3. Disable the restriction and open a multi-page book, including from its
   middle. Do not click through pages. Verify preceding and following pages,
   discreet progress, completion only with the full sequence and original-page
   restoration. If declined, record the visible partial/unavailable reason.
4. Close the reader mid-capture; open a different book during capture; reopen
   an incomplete source. Confirm retained pages, no cross-source contamination
   and conservative identity/variant behaviour.
5. Use native page buttons and scroll controls during traversal. Confirm input
   stops addon navigation and restoration. Disable capture or re-enable the
   restriction during a pending page; no later automatic requests may occur.
6. Exercise delayed/translated text and genuinely empty pages. Ensure no good
   text disappears and unknown pagination never produces a complete claim.
7. Compare a carried readable with a fixed source. Open the carried item at an
   inn: location must say Read here, not origin/found here. Test player-created
   readable correspondence and mail exclusions where the client provides them.
8. Speak to a lore NPC, target a different NPC and Save Passage. Check speaker,
   title and quotation attribution. Try the three quest-text surfaces without
   accepting/completing anything through the addon. Close dialogue and verify
   stale passage capture is refused. Try a context with missing identity.
9. Transcribe a source manually; include long text, Unicode, paragraph markup
   and links. Read, search and reload; verify raw preservation, safe display,
   wrapping, source labels and annotations remaining separate.
10. Record a landmark; deliberately place it away from the player's observation
    position. Confirm meanings and exact map alignment with Traveller's Atlas.
11. Create a mystery, link writing/person/landmark evidence and an existing
    other-section record, set a theory/next step, resolve and reopen. Delete a
    linked source and then the mystery: surviving evidence must remain intact.
12. Export selected pages with notes excluded, inspect the exact preview,
    copy/paste to another same-version character and accept. Check reported
    source versus recorded sender, no personal credit/points and unchanged
    recipient notes. Repeat for explicit private opt-in, selected batches,
    forwarding, malformed and oversized reports, cancel and duplicate import.
13. Switch sections and close/reopen while editing, searching, filtering,
    scrolling or receiving background captures. Check selection, list/page/map
    position and unsaved buffers; no Lore controls may overlay other sections.
14. Check all controls and auxiliary panels at 50%, 100%, 150% addon scale and
    the normal game UI scale/window sizes. Compare fonts, borders, button/hover
    feedback and map placement against the established pages.
15. Recheck other pages, their saved data/filters, shared Options, Bestiary
    reset, background capture while Lore is never opened, and unsupported API
    fallback. In-game visual acceptance remains separate from automated passes.

### Recording announcements (v0.16.6)

New lore entries emit one chat message and one persistent entry in the existing
character Event log. The message names the title and kind, without source text
or private annotations. Capture emits only after a new writing has its pages;
manual entries and new imported entries also notify. Failed saves, reloads,
annotation edits, duplicate rereads, extra pages and reports attached to existing
entries do not announce a new item. Lore exposes the shared Event log button,
which refreshes when open and closes on section changes. Chat is independent
of Bestiary announcement preferences; logging also works without a chat frame.

Live check: capture a readable item with Lore closed, check chat, then open Lore
and its Event log. Reopen the same item and turn pages; verify no duplicate
announcement. Save a manual landmark and confirm both messages.

The 0.20.1 follow-up adds the Bestiary's cyan `[A]` suffix (`80d0ff`) to locally
captured entry titles in the catalogue, selected-entry heading and chat/log notice.
It derives from the saved entry's `origin = captured`, so existing archives gain
the badge without a migration or replayed announcements. Renaming and annotations
retain it. Native text capture initiated through Capture / retry has the same
capture origin; manual transcription, deliberate People/landmarks/mysteries and
received records remain untagged. A report's claimed capture method never grants
the local badge. Page-level displayed/automatically retrieved evidence remains
separate, and no badge formatting is stored in titles or source text.

Live check: compare an automatically captured writing, an explicitly retried
native capture, a manual transcription and a received writing. Only the local
captures should show cyan `[A]`. Rename one and /reload; check that its tag remains
without another chat notice. Check long titles and supported text/UI scales.
`test_lore_ui.py` covers the badge and reload behavior; the real-initializer test
in `test_fieldbook_tabs.py` covers native-reader event delivery while Lore is closed,
chat/log wording, private-text exclusion, duplicate suppression and manual retry.

Object gossip readers: native GameObject GUIDs with a displayed source name are
archived as writings on gossip events. Draconic for Dummies also supports a
missing-GUID title fallback. NPC gossip remains deliberate. Capture preserves
only displayed text. Draconic for Dummies has confirmed single-page boundaries;
other readers retain unknown boundaries. It neither translates nor
traverses dialogue options. Test in Forever by reopening the book, checking one
writing and one initial chat/event-log notice, then disabling automatic capture
and using Capture / retry current text. Native API behavior still needs live QA.

### O2/O6 diagnostics and review previews (pending native acceptance)

The catalogue now shows `Archive: used / 32 MiB` beneath Capture / retry.
Hover for exact byte usage, entry slots out of 2,000, the 4 MiB per-entry limit
and a notice at 90% or when a limit is reached. MiB is rounded down so a nearly
full archive is not displayed as full. Bytes use the existing capture/import
accounting, including reports and annotations; they are not serialized file size.
Invalid saved entries remain preserved: byte totals are explicitly incomplete.
Unsupported/read-only saves show usage unavailable rather than a false empty
archive. Computation runs on visible catalogue refresh or hover, never a periodic
update, and adds no cache or chat messages. O3 location-cap capture is unchanged.

Lore import previews now distinguish a new reported entry, an additional evidence
revision, and already-archived evidence whose latest receipt would update. Source
variants are preserved as separate revisions, not labelled as rejected conflicts.
The real importer validates the proposed Create/ReplaceEntry in dry-run mode:
no IDs, callbacks, receipt writes or real journal changes occur during preview.
Acceptance still checks current state again; intervening captures can change the
outcome. Source claims, recorded courier, private-field choices and local material
precedence retain their existing semantics.

Add these to the later combined O3/O4/O8 acceptance batch:

- [ ] Check the capacity line and tooltip at supported resolutions, addon/UI
  scales and text sizes, with short/long titles and capture-status messages.
  Add/remove text and entries, close/reopen, switch scope and reload; confirm
  fresh usage and truthful incomplete/read-only states without chat noise.
- [ ] Review new, repeated, attached and revised same-version reports. Confirm
  the summary remains readable above source details, long page text scrolls,
  recorded sender remains visible, and blocked imports disable Accept.
- [ ] With Lore and Bestiary open in turn, confirm the shared scope text near
  the top right and Lore capacity at lower left do not compete or overlap.

## Lorever import

Options → Data → **Lorever import** (or `/fieldbook lorever`) plans an import of
Lorever's `LoreverDB` and writes nothing. **Import Lorever** (or
`/fieldbook lorever confirm`) writes it. Run `/reload` afterwards.
The import goes into the storage the Chronicle uses (`ns.SelectSectionStorage("lore")`):
the account-wide archive when Lorekeeper's Chronicle is account-wide, otherwise
this character's `ForeverFieldbookLoreDB`. `Forever-Fieldbook.toc` declares
`SavedVariablesOptional: LoreverDB`, so the archive is readable with Lorever
disabled after one login with it enabled.

Rules, all covered by `tests/test_lore_lorever_import.py`:

- Discoveries come only from Lorever characters whose name equals the importing
  character's (`Name-` and `Name-Realm`). Other characters' keys are ignored.
- Texts and found places are account-level in Lorever and go to the importing
  character. Topics are skipped. Favourites, notes, Adventure Journal, flight
  points, sightings, reports, rank and settings are not imported.
- Entries come from the catalogue `Modules/Lore/LoreverCatalogue.lua`
  (figure → person, region → landmark, book → writing). The catalogue holds
  identifiers, kinds, English titles and categories only. Regenerate it with
  `lua tests/build_lorever_catalogue.lua "<Lorever folder>" > Modules/Lore/LoreverCatalogue.lua`.
  Localized names from Lorever's own `localNames` are used for display.
- A title resolves to a catalogue entry only when exactly one non-topic entry
  carries it (English title or any localized name). Ambiguous titles are not merged.
- Each entry keeps `parts` (Lorever's discovered keys with their times) and
  `importedFrom` (`lorever:<id>` or `lorever:text:<title>`). A repeat run matches
  on `importedFrom`, then on a unique title and kind, and adds only what is missing.
- Pages keep numeric order. Two Lorever titles for one writing (for example
  English and German) are merged: identical copies are counted as duplicates,
  differing text keeps the first in title order and is counted as a conflict.
- Found places become `found-here` locations with origin `imported`, method
  `observed`; coordinates are converted from percent (×100) and only kept when
  a map ID is present.
- Writes go to the active Chronicle storage, account-wide or character-specific,
  as chosen in Options → Data. Changes apply after `/reload`.
- Any failure restores a full deep copy of the archive. The dry run plans on a
  copy, so it cannot write.

Lorever data is never written. The import uses origin `imported` and does not
change the schema number, so the existing backup and account-store checks are
unaffected. Fieldbook builds older than this version keep such entries as
invalid, preserved records.

Live check, not yet performed: enable Lorever once, log in on the target character,
run `/fieldbook lorever`, check the counts, run `/fieldbook lorever confirm`, `/reload`,
then open the Chronicle and check a known figure, a writing with pages, a found
place and a mail entry. Repeat `/fieldbook lorever confirm` and confirm no duplicates.
