# Bellwater • local v1 design

A single Go process owns one village. Godot 4 interpolates between positions.
The visual target is realistic 3D with detailed PBR materials,
human proportions, layered clothing,
full-body animation and active scenery. Clients submit intentions. A 250 ms server
step advances a walker one tile or a runner up to two in a straight line.
The server builds a grid of permanent obstacles after validating the
content catalog at startup. Resource regrowth and creature rest never
change that grid. Each route search reads the character’s story gates
once, using the same choices that produce `state.blocked`. The server
checks current access again for every step before moving the character.
Breadth-first search chooses the shortest path in tiles. Each visited
cell enters a bounded queue once. Its two coordinates and its parent
index each use 16 bits, limiting the bounding rectangle to 65,535
cells. A copy of the obstacle grid tracks visited tiles. A one-cell
blocked border covers all four neighbors of an edge tile. The server
allocates the returned path at its final length. See the
[route measurements](docs/performance.md#route-searches). Characters can share tiles.
Gathering routes to a free neighboring tile, consumes time, and awards
one player per ready node. A new valid destination replaces the old plan.

## Coordinates

The map fits in 56 columns and 29 rows, indexed from zero. The valley
occupies x=0–32. Larkcross occupies x=33–55, y=0–16. The Hollow
occupies x=33–42, y=19–27. Beyond the valley these two outlines
leave two whole rows between the town and the cavern. The server
and client reject destinations in the unused corners. Tile centers map to
Godot (x, 0, y). East increases x, south increases y. Spawn at (10,8) or a
nearby free tile. River column 15 has bridges at rows 8 and 23. The two
houses occupy columns 3–5 and 9–11 on rows 3–5. Resource tiles remain solid
during regrowth. Creature tiles remain solid even while resting.
`state.blocked` contains solid scenery cells in row order. `TestClientLoop`
compares the 207 permanent cells with the Godot manifest. Both cottages
occupy 18 cells in total. The ridge occupies 11 cells along x=27 from
y=0 through 6, then y=6 from x=28 through 32 except (29,6). The 31 escarpment cells
at y=17 leave a gap for a gate at x=10 and water at x=15. The Hollow
adds eight wall tiles at x=33, leaving y=23 open. Ten more cells form
pillars at x=36 (rows 21, 22, 24, 25), x=38 (rows 19, 20, 26, 27)
and x=40 (rows 22 and 24).
The [town](server/game/regions.go) adds 129 solid cells. Seven tiles
close off the back of Starwell, at x=33 on rows 0 through 6. The rest
cover seven buildings and the bell tower. Keep all of y=8 and x=44
in the town open. The tower occupies x=40–42, y=12–14. Approach it
from (41,11). The `larkcross` region needs no personal gate.
The other buildings, crates, barrels and decorative trees
sit outside the walkable grid. Check this manifest again when expanding it.

`state.map` supplies `width`, `height`, `region`, `gate`, `south_gate` and
`hollow_gate`. The village
(`bellwater`) ends at x=20. The east road runs through Bracken Rise
(`bracken`) on y=8. The north spur at x=29 reaches Starwell (`starwell`),
which occupies x=28–32, y=0–5. The gate itself is on Bracken Rise.
`gate` contains `id` (`starwell`), `quest` (`lantern`), `x`, `y` and `open`.
Only a completed fourth story opens the crossing for its owner. A closed
gate adds (29,6) to that player's `blocked` list. The server checks access
when routing each order, on both cells of a run and on load. A blocked
visitor cannot harvest through the ridge or follow another player inside.

The second gate sits at (10,17), on the village side. Its `south_gate`
object has the same fields, with `id` set to `lowmere` and `quest` set to
`soundings`. Valley rows 18–28 belong to `lowmere`. Access depends
only on completing Beneath the Ferry Wake, regardless of the Starwell
gate or current inventory. Each closed gate adds its own tile to
`blocked` in row order, for 207–210 entries. Reconnecting on either side
of a gate preserves the character's position and checks the journal again.

The third gate at (33,23) belongs to Lowmere. Its `hollow_gate` object
has `id` set to `hollow`, `quest` set to `coldlight` and `open` set
from the journal. Inside, `map.region` is `hollow`. The entrance and
70 more walkable tiles require The Cold Light Below. That story already
requires Beneath the Ferry Wake. The ridge gate remains independent.
Use a matching client and server build so their grid bounds agree.

| Kind | IDs and tile centers | Reward |
| --- | --- | --- |
| tree | t1 (7,7), t2 (4,10), t3 (12,12) | wood + woodcutting XP |
| rock | r1 (12,6), r2 (17,7), r3 (18,10) | ore + mining XP |
| tree, level 2 | t4 (18,5) | willow + 25 woodcutting XP |
| rock, level 2 | r4 (19,13) | tin + 25 mining XP |
| fish, level 2 | pool2 (15,4) | perch + 25 fishing XP |
| forage, level 2 | herbs2 (17,12) | sage + 25 foraging XP |
| tree, level 3 | t5 (24,4) | rowan + 45 woodcutting XP |
| rock, level 3 | r5 (30,2) | sunstone + 45 mining XP |
| fish, level 3 | pool3 (30,13) | dace + 45 fishing XP |
| forage, level 3 | herbs3 (23,12) | heather + 45 foraging XP |
| tree, level 4 | t6 (5,20) | yew + 70 woodcutting XP |
| rock, level 4 | r6 (26,20) | shale + 70 mining XP |
| fish, level 4 | pool4 (15,26) | eel + 70 fishing XP |
| forage, level 4 | herbs4 (6,26) | myrtle + 70 foraging XP |

## Transport

One JSON object per WebSocket text frame at `ws://127.0.0.1:8787/ws`.
Send hello directly or after a single `availability` probe. Names start
with an ASCII letter and contain up to 16
letters, digits or underscores. A name selects a local save slot.

```json
{"type":"hello","name":"Fern"}
{"type":"move","x":9,"y":8}
{"type":"run","enabled":true}
{"type":"step","dx":0,"dy":1}
{"type":"gather","id":"t1"}
{"type":"stop"}
```

Each full snapshot replaces previous state. A shortened example follows. Players
and resources are public to the village. Only the receiving character's
inventory and XP appear. Visible actions are `idle`, `walk`, `gather` and
`craft`, plus `duel` during a [sprite encounter](COMBAT_DESIGN.md). Routes
break ties east, west, south, then north.

```json
{"type":"state","v":1,"tick":1,"you":"Fern","players":[{"name":"Fern","x":10,"y":8,"action":"idle"}],"nodes":[{"id":"t1","kind":"tree","x":7,"y":7,"ready":true}],"inventory":{"wood":0,"ore":0},"xp":{"woodcutting":0,"mining":0}}
{"type":"error","code":"invalid","message":"Choose an open tile."}
```

Error codes are `hello` for join failures, `invalid` for rejected orders,
`busy` for contested work, `storage` for a failed save and `rate` when
disconnecting a client for too many commands. Clients must also handle
transport loss without receiving an error. A five-second WebSocket ping
uses a 1.5-second reply deadline to reclaim stalled slots.

The [broadcast](server/game/world.go) builds a fresh public `players`
list once per tick and attaches it to each recipient’s frame. Socket
writers treat that list as read-only. Inventory, strongbox, quest
progress, gates, friends and trade receipts still come from the
individual character. A direct login snapshot owns its own list.

## Optional motion updates

Every connection starts with full snapshots. When a full state advertises
`motion_supported: true`, a client can send `{"type":"motion","enabled":true}`.
The next update establishes a fresh full state. The server can then send
`motion` frames in place of full states on consecutive ticks. The only
fields in each frame are `type`, `v`, `you`, `base`, `tick`, `players` and
`world`. See the [encoder](server/motion.go).

1. Require version 1, the same character, `base` equal to the last applied
   tick and `tick` equal to `base + 1`. Validate the complete player list
   and sky as for a full state.
2. Replace `tick`, `players` and `world`. Keep all other state, including
   private story progress. A player missing from the new list has left.
3. If a frame cannot be applied, discard it, request full updates with
   `{"type":"motion","enabled":false}` and wait for a new full state.
   Never carry a previous connection's data across a login or reconnect.

The writer compares the encoded remainder of each snapshot on its own
connection. A change to **any** other field triggers a full state, including
the removal of an offer, receipt or event. Full updates also occur after
a gap, on a preference change and at least every 40 ticks. The preference
is connection-local and does not interrupt a route, activity or exchange.
The [Godot client](client/scripts/net/net_client.gd) opts in when a
server advertises support. After a rejected update it requests full states
once and keeps them for the rest of that connection. Reconnecting clears
the baseline and allows negotiation again. See the [measurements](docs/performance.md#server-traffic).

## Workshop extension

```json
{"type":"craft","id":"badge"}
{"type":"craft","id":"inlay"}
{"type":"equip","id":"badge"}
{"type":"unequip","id":"badge"}
```

The [catalog](server/game/content/bellwater.json) supplies the nodes and
the `workshop` field of each snapshot. It is embedded at build time and
validated for duplicate IDs, positions, costs, sources and reachability.
Crafting walks to the workshop at (10,6) and takes six steps at level one.
One wood and one ore become a badge and 20 crafting XP in a single commit.
Inlays use the same inputs and XP, and can be made repeatedly.
Canceling, walking away or disconnecting before completion costs nothing.

An owned badge is either in `inventory.badge` or worn as
`players[].equipped` with value `badge`. Empty equipment is an empty string.
The badge affects the reed encounter. Gathering ignores all equipment.
Each raw material stacks up to 9,999. Only one badge per character is allowed.

The [trade catalog](server/game/content/trades.json) extends `craft` with
nine production orders. Each `recipes` entry provides the output ID, name,
skill, station coordinates, input counts, optional reusable tool, effective
step count and XP. Send `{"type":"craft","id":"stew"}` to cook one serving.
Each success consumes the listed inputs and creates one output. The server
validates costs before routing and again at completion. Failed writes leave
all items and XP unchanged.

## Quests and training

```json
{"type":"accept","id":"frame"}
{"type":"complete","id":"frame"}
{"type":"fish","id":"pool"}
{"type":"forage","id":"herbs"}
```

The `quests` array exposes each story's ID, title, description, prerequisite
ID (`requires`), status, objectives and rewards. Each objective gives a label,
current count and required count. Status advances from `locked` to `available`,
then `active` and finally `complete`. A character's journal records successful
events only while that quest is active. Server commands cannot supply XP,
set counts or reopen a completed ID. See [progression](SKILL_PROGRESSION.md).

Each `skills` entry contains `id`, `name`, `xp`, `level`, `floor`, `next` and
`perk`. The `activities` entries describe the silverfin pool (15,10) and
river mint (6,10) with `id`, `name`, `skill`, `x`, `y` and `ready`. Both use
automatic approach to a cardinal neighbor and shared resource cooldowns.

## Shared ferry bell

`state.project` contains `id` (`ferry_bell`), `name`, coordinates `x` and `y`,
`parts`, `complete` and a `perk` description. Each part has an `id`, `name`
and `contributor`. The contributor is an empty string until installation,
then the preserved character name. All players see the same ledger.

```json
{"type":"contribute","id":"board"}
```

Send one of `board`, `rivets`, `bellwork` or `chime`. The server walks the
contributor to (14,8) and spends four steps fitting the part, shown as
`craft`. The server checks ownership, proximity and availability again
before it consumes exactly one item. The inventory and ledger commit
together. Contested deliveries use the same rotating order as harvesting.
Stop or disconnect before installation to keep the item.

From the step after the last installation, new wood, ore, fish and herb
timers run for six seconds. Existing timers and sprite rest are unchanged.
Completion applies to the entire save. No personal quest requires a free
project slot, so later characters can still finish their journals.

## Timed gathering

DEV-013 keeps the v1 commands and grid. The server attaches `name`,
`skill`, `item`, `level` (required), `xp` and `steps` to nodes and activities.
When `players[].action` is `gather`, `gather` holds `id`, `skill`, `elapsed`
and `steps`. Clear progress when absent. During `craft`, `craft_id` selects
the recipe or `contribute` animation. Raw materials and XP arrive only on
the final committed tick. Only the matching skill changes the duration.
The compatibility field `workshop.harvest_bonus_steps` is always zero.
Duration locks when the character reaches a cardinal neighbor. Duplicate
orders keep the timer. Stopping, walking away or disconnecting discards
uncommitted work. A first-tier quest objective still requires its named
resource. [Timing and tiers](SKILL_PROGRESSION.md#gathering-times).

On the commit tick, the successful worker's public player row carries
`harvest_id`, the resource ID from the finished job. A client can match
it to that player's previous `gather.id`. The row loses the field on the
next tick or when the worker leaves. A stop, lost race or failed save
produces no marker for that player. Two villagers may work the same tree,
so the stump alone cannot identify who earned the wood. Inventory and XP
remain private. [Simultaneous harvest tests](server/game/gathering_test.go)
cover the contested finish and a cancellation on the last turn.
The [paired client test](tools/tests/alder_race.gd) verifies both
players' views. On a transition to idle the avatar matches its last
target against its own `harvest_id` and consumes the confirmation.
Missing, stale or mismatched results leave the tool stowed.

## Active encounters

`state.monsters` contains the creature ID, name, tile, maximum health,
damage, pulse interval, guard window, XP, common item, rare item and
`rare_one_in` denominator. A creature reports `phase` (ready, duel or rest),
`opponent`, `hp`, `player_hp`, `player_max_hp`, `pulse_in`, `guard_steps`,
`guarding`, `recovery` and `rest_ms`. During a creature duel the player
entry includes `monster_id` and the last resolved `technique` if any.

During `duel`, optional `pulse_damage` gives the next pulse's unwarded
damage after the fighter's Defence and equipment. It has a floor of 1.
Both sides see the same value. It can exceed `player_hp`. The resolved
impact records only the HP actually lost. A warning about defeat applies
when the field is present, `pulse_damage >= player_hp` and `guarding`
is false. A successful Ward preserves unused Bracken guard protection.
The [forecast test](server/game/pulse_test.go) follows both players
through Ward, two hits and defeat.

`locked` reports whether this character can challenge the creature.
The Veilfin requires `lantern`. Its `requires` and `rhythm` fields are
specific to the encounter. The current `pulse_steps` matches `swell`
(10) or `rush` (7). At each pulse the server changes the rhythm and
resets the countdown to that interval. Reconnecting ends the fight.
Access and earned items survive it.

The Cairnweaver (`weaver`) requires `coldlight`. Its `rhythm` alternates
among `toll` (12 ticks), `echo` (7) and `aftertone` (6) in that order.
`ward_chain` counts pulses in a row that Ward blocked, up to three.
A missing field means zero. An unguarded pulse clears it. At three,
the next Quick deals six extra damage and clears the chain. The active
player and observers see the same timing and chain. A spectator's
`locked` value still comes from their own journal.

The [encounter contract](COMBAT_DESIGN.md#creatures-of-the-crossing)
accepts one pending move per player. Targets and earned skill flags remain
transient. Only the server chooses items, damage, XP and rest timers.

## Storage boundary

Quest completion clones the character's journal and updates XP on a private
copy. The hub holds the world lock until the single bbolt transaction
commits both. A failed write discards the copy. A retry sees either an
active quest with no reward or a completed quest with all rewards.

The `soundings` branch requires `survey`. Successful production of
`stew`, `skiff` and `chart` and a `mire` victory each advance one objective
after acceptance. Handing over a finished item cannot advance a story.
Saves before format 19 must have no `soundings` entry. Availability follows from
the existing survey record on the next snapshot.

Completing `soundings` makes `coldlight` available. Only actual `yew`,
`myrtle`, `eel` and `shale` harvests count after acceptance. Completion
adds 70 XP to each gathering skill. A player can store, trade or sell
the materials before claiming the award.

Completing `coldlight` makes `overtone` available. A battle remembers
whether the challenger spent a full Ward chain on Quick while the story
was active. Only a victory in that fight records `counter`. Retreat,
disconnect and defeat discard the flag. The other event, `bellwork`,
comes from finishing the workshop recipe. The claim adds 40 Attack,
40 Defence and 55 Restoration XP in one write. No new command is needed.

The server uses a versioned JSON record in a local bbolt database.
Save format 29 upgrades formats 1 through 28 in a transaction. The
journal determines southern access without a separate unlock flag.
Saves through format 19 cannot contain a position south of row 16.
Format 20 characters standing on a new tree, rock or myrtle tile move to
the nearest free neighbor. The eel site was already river. Reject an
old position there, early Lowmere items in either storage location,
premature site timers and premature `coldlight` progress.
Formats before 22 cannot contain a position east of column 32,
Cairnweaver rest time, chitin or star opal in either storage location.
Earlier completions of The Cold Light Below grant access on login.
Formats before 23 cannot contain `overtone` progress.
Formats before 24 cannot contain `chime_mantle` in the cape slot,
satchel or strongbox.
Formats before 25 cannot contain `rain_staff` in the hand slot,
satchel or strongbox.
Formats before 28 can hold rare materials. They cannot contain a
Moon pendant, Briar boots, Pearl gloves or Starfall cape in the
satchel, strongbox or worn slots. The [migration test](server/rare_gear_test.go)
trades a pre-existing material and checks stored and equipped items
across separate restarts.

Formats before 27 cannot contain `measure`. After `frame`, accepting
`measure` starts four independent counters. Crafting `board` and `rivets`
uses the ordinary production events. Visiting (15,8) or (41,11) records
`bridge` or `tower` respectively. Check the entire stride before
crediting either cell. Position and progress share a transaction.
Spawning, reconnecting, buying materials and standing still give no
credit. No new movement or claim commands are required.

Formats before 26 cannot place a character in Larkcross. The expansion
leaves the existing southern and underground coordinates intact.
Characters with a missing friend list get an empty one. The upgrade
preserves shared monster rest deadlines, timers, items, XP, journals
and ferry contributions. A character on ground now occupied by a resource,
creature or trader moves to the nearest open tile. Other invalid locations
still fail validation. Older servers cannot read the new version.
The wire format remains v1 with additive fields.
A mutex serializes joins, commands, steps and disconnects. Each step with
movement or rewards commits once before sending snapshots. Resource timers
are absolute milliseconds on the server clock. A node recovers after eight seconds by
default, including time spent offline. Disconnecting clears pending actions. A failed save
cancels plans and keeps the prior in-memory positions, cooldowns and rewards.
Unsupported versions, empty files and invalid slot values fail startup.

### Offline copies

The [local copy command](server/copy.go) exits before creating a listener.
It takes a read-only bbolt lock and checks the database, mode and village
record. Migration runs in memory only. The command reads the locked file
into a new temporary file in the destination directory, flushes it and
compares SHA-256 digests. Only then does it link the completed copy to a
new filename and remove the temporary name. The source remains independent.
The [tests](server/copy_test.go) cover a short write, a name collision,
a running server, an older version, recovery and further play.

The account pilot uses the same internal copy routine in isolated tests.
Account copies require the SHA-256 digest of the latest trusted stopped
village. The test retains it separately and rejects stale backups before
publishing a destination. The local command refuses account mode. Copies
are unencrypted and private.

The listener accepts up to 16 local sockets. Hello has a five-second deadline.
Gameplay has a 1,024-byte input limit per message, a 20-command
one-second window and eight queued outgoing messages. A slow reader is
disconnected. A village holds 256 case-insensitive character slots.
Full snapshots and synchronous local saves bound this design to a small
village. Before multiple hosts or
market operations, move ownership transfers to transactions with constraints,
idempotency keys and tested restore procedures.

## Account boundary

The [account protocol and tests](docs/account-pilot.md) cover the
`availability` probe, one world named Bellwater 1, server-bound identity,
Argon2id verifiers and atomic registration. The normal server accepts
local names only and rejects account commands. The account handler runs
only in isolated WSS tests. No runtime flag enables it.

[Single-use recovery](docs/account-pilot.md#saved-recovery-codes)
requires a disconnected character. Credential changes exclude concurrent
sign-ins while leaving simulation ticks free. Recovery digests live in
a separate optional account bucket. Existing accounts start without a
code. Validation rejects malformed entries and orphaned keys. Recovery
never joins the world or rewrites the gameplay save.

The [checkpoint drill](docs/account-pilot.md#reopening-the-checkpoint-index)
uses an exclusive index database in the test harness. A successful
restore consumes a digest before the next session starts. A clean stop
publishes the verified backup before writing its digest. A failed or
interrupted run can leave an unusable backup.

In the [process exit test](server/interruption_test.go) the parent holds
the index lock throughout. Its child runs the village on the private
working copy. When the child exits during a harvest, the parent waits
for process termination, validates that copy and checkpoints it before
resuming play. This assumes the working directory remains trusted and
the parent survives. The protocol is confined to automated tests.

The [pre-commit cases](docs/account-pilot.md#exiting-before-commit)
use the same parent and a child running the record writers directly.
After reading the changed records inside a writable transaction the
child exits without returning from `Update`. The parent reopens the
committed state and checks both retries through encrypted loopback.

The editor integration harness passes the account endpoint and temporary
public root directly to the test. Each attempt begins on a fresh verified
connection. The panel requires an explicit choice and clears secrets
after submission. On success the ordinary game client adopts the same
socket. Automatic name-based reconnection stays off. Generic screenshots,
reports and automatic commands are disabled during the pilot.
The [launch test](server/account_client_test.go) restarts the WSS server
and database between visits. The [shared visit](docs/account-pilot.md#two-signed-in-players)
starts two editor processes before waiting for either one to exit.
Each uses its own profile, verified socket and private input pipe.
The only shared progress signals come from the village. After exit the
harness scans both profiles for either generated input. Separate
return visits swap the profiles and check each server-bound identity.

## Confirmed impacts

An optional v1 `state.impacts` array holds contacts resolved during this
tick, in order. An absent list means no contacts. All viewers already
connected for the tick receive the same sequence. A new connection starts
empty. A client processes each array index once per connection and tick.
Clear effects on disconnect. Never infer an impact from a missing opponent,
an input, a stance or the difference between successive health displays.

```json
{"tick":125,"monster_id":"mire","player":"Fern","kind":"power","amount":4,"absorbed":0,"healed":0,"final":false,"x":17,"y":11}
```

The tick matches the enclosing frame. The player stands at `(x,y)` at
contact, even if defeat immediately returns them to the village. Locate
the creature through `monster_id`. Fields are present even at zero.

| Kind | Target | Values |
| --- | --- | --- |
| `quick`, `power`, `spark` | Creature | `amount` is HP lost, capped by remaining health |
| `hurt` | Player | `amount` is HP lost. `absorbed` is the reduction from protection before capping damage at remaining HP |
| `ward` | Player | `amount` is zero. `absorbed` is the blocked pulse. `healed` counts only actual health restored |

`final` marks a defeat. Each fight resolves at most one strike, then
one pulse. A finishing strike cancels the pulse. A rejected move or
retreat has no contact of its own. New contacts stay private to the
simulation until any required save succeeds. On failure the entire
batch is discarded. No events are stored in the save. An impact and
its removal each force a full snapshot before motion frames can resume.
The [five-fight test](server/game/impact_test.go) checks ten contacts
for sixteen connections, including their order, across five creatures.

### Millrace discovery

The eleventh story, `millrace`, requires `colours`. Ordered counters
`thread`, `den` and `racehob` belong to each character. Entering
(14,1) on an active story records the thread. A visit at minute
1260 or later or before minute 300 also reveals the den. Catching
a perch at `pool2` after the thread records the same discovery on the
tick that commits the fish and XP. The server rejects old saves
with premature story progress or a Racehob rest timer.

The fifth creature uses `racehob` at (15,1). A player needs the
den counter to engage, including after walking to the bank.
The field guide uses `requires` to choose a clue. It names `colours`
until that story is complete and `millrace` afterwards. The first
unfinished objective then identifies the next step of the trail.
The server cycles through `knock3`, `knock2`, `knock3` and `knock1`
with 12, 9, 12 and 6 ticks between pulses. The client reads the
knocks from `pulse_in` at three-tick intervals. Rest is shared.
The den stays open after the [once-only claim](server/millrace_test.go).

## Shared sky and movement

`state.world` carries `id`, `name`, `day`, fractional `minute` in [0,1440),
`day_seconds` (1440 real seconds), `weather` and `weather_until_tick`.
The server computes one sky per tick for all clients. Each real second
advances one game minute. The day's anchor is Unix time so a restart
preserves the phase. Clear, cloudy, mist and rain rotate in three-minute
periods. The weather deadline is in server ticks for the current process.

`step` takes one cardinal direction. Each request replaces any pending
path. Multiple requests before a tick cannot stack movement. `move`
still accepts a destination. A boolean `run.enabled` updates
`players[].running` without changing an activity or its timer. Runners
follow the same open cells as walkers and stop at corners for a tick
boundary. Reconnect restores position and resets pace to walking.

## Chat and friends

The server supports these v1 commands after joining. Delivery is confined
to connections in that village.

```json
{"type":"chat","channel":"local","text":"Meet at the bridge?"}
{"type":"chat","channel":"global","text":"The bell is ringing!"}
{"type":"friend_add","name":"Pip"}
{"type":"friend_remove","name":"Pip"}
```

The server supplies `from` and `tick` on each `chat` event. It echoes to
the sender and delivers to other active players on the same channel.
Local range is six tiles measured as the sum of horizontal and vertical
distance. World reaches the whole village. Its wire value is `global`.
The server still accepts `world` on input. It accepts up to four
lines per five seconds per character across both channels and reconnects.
Use 1–160 printable Unicode characters on a single line. Display as plain
text. Never parse it as markup. No transcript is saved. Delivery is best
effort when a connection falls behind. Game state takes priority.

`state.friends` contains only the recipient’s list of display names. A
character can add up to 50 other villagers while they are online and
remove them even while they are away. A friendship is one-way. Repeated
requests for the same state leave it unchanged. A friend update persists
without interrupting work or disclosing offline registrations.

For eight seconds after Remove, the client offers **Undo**. If the
player clicks before the removal is confirmed, the client waits for
the name to disappear before sending one `friend_add`. The server
allows the same character to restore their most recently removed
friend for ten seconds from the committed removal, including two
seconds for transit. That one name can be restored while away.
A failed write leaves the previous option intact. Removing a name
already absent cannot create or extend the option. Adding the friend
back, another successful removal, logout, restart or expiry clears
it. The server saves only the resulting list.

## Optional events

After a third completed harvest, the server rolls a one-in-four chance
on that harvest and each subsequent one. By the seventh harvest, it
offers an event even if all rolls missed. One offer can be open per
character. Interrupted work does not count. `state.event` is absent
when idle. Otherwise it contains `id`, `title`, `text` and `reward`.

Send `event_accept` or `event_dismiss` with the current `id`. A fresh
offer gets a new sequence number. A matching response consumes the
offer in the same transaction as any payout. The server picks one of
four equally likely items when it creates the offer. The saved choice
of wood, ore, fish or herbs stays private until acceptance. A full
stack leaves the offer open. Dismissal grants nothing. A gift never
counts as practice or a quest objective. The eleven permanent stories
remain separate from these repeatable opportunities.

## Nella's counter

`state.merchant` supplies `id`, `name`, `x`, `y` and `offers`. Each offer
contains `id`, `name`, `side` and `price`. Sides are from the player's
perspective. Send `{"type":"sell","id":"dust"}` to sell one glimmer
dust or `{"type":"buy","id":"reed_staff"}` to buy a Reedglass staff.
A `buy` for `rain_staff` costs 54 marks. A character may own one of
each staff. Both use the hand slot and need no recipe.
The server owns the [price list](server/game/market.go). The client
cannot choose a quantity, price, balance or destination.

The trader occupies (8,4). An order checks available inventory and
routes to an adjacent tile. A repeat of the same outstanding request
keeps the original route. At the counter, the server rechecks distance,
stock, ownership and purse capacity, then commits one exchange. A new
request after settlement is a new trade. No XP or quest credit is given.
`inventory.marks` is private and capped at 9,999.

### Market Street

The first trader remains in `state.merchant`. The optional
`state.other_merchants` array carries additional traders in the same
format. The client replaces the list when present and clears it on
disconnect. Keep the selected trader by ID through stock changes.

Tamsin serves from the north side of the counting house at (47,11).
The building already blocks that tile. The route ends at (47,10).
`{"type":"sell","id":"board"}` sells one board there. Each combination
of side and item belongs to one counter. The server resolves the trader
and price both when routing and at settlement. It rejects extra fields.
Only a completed `measure` entry adds plate, chime and bellwork to
that player's catalog. [Settlement tests](server/tamsin_test.go) check
both save modes. The server derives offers from quest completion
without storing a second unlock flag.

### Merchant receipts

A successful shop order includes `merchant_receipt` in the customer's
full v1 state on the settlement tick. For example, a sale at Tamsin's
window returns the following field.

```json
{"merchant_receipt":{"merchant":"tamsin","side":"sell","item":"board","price":3,"tick":812}}
```

The server sets the merchant ID, side (`buy` or `sell`), item, price
in marks and current tick. The receipt describes one item. Present
it once on the matching tick. Never infer a sale from a change in
marks or items alone. A canceled walk, rejected order or failed
save returns no receipt. Only the change in inventory persists.
On the next tick a full state replaces the receipt or clears it
before compact updates can resume. A reconnect starts without any
old receipt, even on the same tick. The separate player-to-player
`exchange_receipt` still identifies an accepted exchange.

## Equipped items

`equip` and `unequip` take an item `id` such as `badge` or `reed_staff`. A character
can own one of each. Moving one into `players[].gear` removes it from
inventory and vice versa. `gear.hand` holds a staff or Tidebrand and `gear.trinket`
mirrors the legacy `equipped` field. An empty slot is an empty string.
Other players see the worn items but cannot inspect the satchel.

During a Rainchord encounter `state.monsters[].rain_notes` is 1 or 2.
Absence means zero. Resolved Sparks add 1 damage and one note until
two notes are held. The next Spark adds 6 damage and clears both notes.
Other techniques preserve them. A charged circlet and Toll amulet can
add their own bonuses to the same cast. No notes survive the encounter.

## Iven's clothier window

The private `state.clothier` includes `name`, `x`, `y` and `options`.
Each option supplies `id`, `name`, `price`, `owned` and an optional
`requires` quest ID. Only the selected `players[].dye` is public.
At (12,4), an idle character can issue either command.

| Command | Result |
| --- | --- |
| `{"type":"buy_dye","id":"madder"}` | Pay five satchel marks for permanent ownership, leaving the current outfit alone |
| `{"type":"wear_dye","id":"kingfisher"}` | Wear an unlocked colour for free |

`home` restores the original colours. `saffron` costs nine marks.
The [server](server/game/clothier.go) derives `kingfisher` ownership
from the completed `colours` record. Completion and all three XP awards
share a transaction. There is no separate grant to replay. Save upgrades
preserve bank balances and gear. Old saves start in the original colours
and cannot contain later unlocks. Selecting a locked colour, repurchasing
one or drawing on stored marks fails without a debit.

Clicking the window routes the player to the service tile. The client
waits for the server before changing ownership or applying a colour.
[CharacterView](client/scripts/world/character_view.gd) updates the
underlying materials. [GearView](client/scripts/world/gear_view.gd)
then reapplies worn layers on both the local and remote avatars.
The reed coat covers the coat, collar and edging. Either cape covers
the mantle. A badge leaves both colours alone. Removing a layer reveals
the latest colour, even after a reconnect.

## Personal strongbox

Only the owner receives `state.bank`. The `x` and `y` fields mark
the service tile (6,5), `items` uses the same keys as `inventory`,
and `revision` counts successful transfers for this character.
Earlier saves start with empty storage and revision zero. Local test
names still select local saves. Account tests use a separate database.

Walk to the tile using `move`. Wait for an idle snapshot. Send the
current revision with each request and wait for a newer snapshot
before moving the next stack.

| Intent | Effect |
| --- | --- |
| `{"type":"deposit","id":"wood","count":5,"revision":0}` | Move five logs from satchel to strongbox |
| `{"type":"withdraw","id":"wood","count":1,"revision":1}` | Take one log back |
| `{"type":"deposit_all","revision":2}` | Move every stack in the satchel, including marks |

The [server](server/game/bank.go) checks both stacks and the full
quantity on a character copy. The ordinary stack limit is 9,999 per
location. Unique gear, including the badge and both staves, can exist only
once across worn gear, satchel and storage. The server commits the
two balances and revision together. A stale revision returns `stale`,
a rejected quantity or location returns `invalid`, and a failed write
returns `storage`. All three leave the balances unchanged.
Banked goods cannot fund a purchase, recipe or delivery. Transfers
earn no XP or quest progress.

## Player exchanges

The server advertises `state.exchanges_enabled` to all players.
Only the two participants see `state.exchange`. The object carries
`partner`, `phase`, `token`, `revision`, `expires_tick`, `mine` and
`theirs`. Each offer carries an item `id`, a `count` and a `confirmed`
flag. An empty offer starts with an empty ID and zero count. The
[server](server/game/exchange.go) derives the acting character from
the connection. Each invitation gets a fresh opaque token.

| Command | Required fields beyond `type` | Rule |
| --- | --- | --- |
| `exchange_invite` | `name` | Two idle characters one cardinal step apart. One invitation per sender every 40 ticks |
| `exchange_join` | `token` | Recipient accepts the invitation, without authorizing a transfer |
| `exchange_offer` | `token`, `revision`, `id`, `count` | One stack per participant from the satchel. Changing a stack increments the revision and clears both checks |
| `exchange_confirm` | `token`, `revision` | Both offers must be present. Both characters must confirm this revision |
| `exchange_cancel` | `token` | Either character can withdraw |

An invitation appears as `outgoing` or `incoming` for up to 80 ticks.
Accepting switches both to `editing` for up to 240 ticks. Marks, materials
and supplies are eligible. The two items must differ. Badges, wearable
gear and strongbox contents stay with the owner. A movement order,
gameplay action, stop, disconnect or timeout cancels the exchange.
Chat, friends and run preferences can still change.

The second confirmation triggers a final range, stock and capacity
check. The server writes both inventories in one transaction. Pending
offers never remove items. When `exchange` disappears, a matching
`state.exchange_receipt` means the transfer succeeded. The receipt
holds only the most recent successful token for that connection.
The server rejects another invitation involving either player until
the next tick, so one snapshot can show the receipt with the panel
closed. The client pauses its Confirm button for two seconds when
the partner changes a stack. The server enforces consent by revision.
Inventory balances persist across login. Offers, confirmations and
receipts do not. There is no XP or story credit for receiving an item.

## Equipment patterns

`state.gear_recipes` lists thirteen patterns separately from the nine ordinary workshop
recipes. Each [pattern](server/game/gear.go) declares `id`, `name`, `skill`,
`level`, `inputs`, `steps`, `xp`, `slot`, `effect` and workbench `x`, `y`.
Steps include the receiving player's production bonus. Send
`{"type":"craft","id":"reed_coat"}`. The server checks the level,
ingredients and unique ownership before routing and again at completion.
The input debit, new item and XP share one commit. `players[].craft_id`
identifies the pattern during work.

`gear` also reports `body`, `amulet`, `boots`, `gloves`, `cape`, `head` and
`shield`. Pre-16 saves start with the last two slots empty. Taking off a hand item is required
before wearing another. Wrong-slot values, duplicate ownership and
unknown items fail save validation. The server applies combat effects
to the challenger and publishes adjusted `guard_steps` and `player_max_hp`
to spectators during the encounter. Equipment cannot affect gathering.

The ninth pattern, `chime_mantle`, uses `gear.cape`. The challenger
must remove any other cape before wearing it. On a successful Ward order,
the server checks `pulse_in` when the technique resolves. A value of
1 or 2 arms a heal for this pulse only. The next blocked pulse restores
two health up to `player_max_hp` and clears the pending heal. The
existing `player_hp` field shows the result to both players. This
transient state disappears when a fight ends.

In `state.monsters[]`, `guard_ready` means the Bracken guard still has
its one reduction available. `charged` means an absorbed pulse has
charged the Dusk circlet. Each flag reflects the current encounter.
Both reset when the fight ends. The items themselves persist across
disconnects. Clients can treat missing flags as false.

## Future boundaries

The classless server owns skill gates, encounter timing, gear effects,
loot rolls and permanent quest access. Publish loot odds with the content
catalog. The client interpolates progress, plays original animation and
sound, and scales its graphics budget from measured frame times.

Build Windows packages from an allowlist of exported client files. Exclude
server saves, credentials and local settings. Verify the package offline.
Design and test authenticated character ownership and private transport
before separate-PC play. Keep current listeners on loopback. Do not change
firewalls, expose name-only slots or deploy a public service.
