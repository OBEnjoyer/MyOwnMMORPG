# Bellwater • current status

**Local multiplayer prototype.** Continuous work requires an explicit owner
assignment. Default to paused otherwise. A stop or failed session check
takes priority. This document cannot authorize development.

[Run locally](README.md#play-locally) · [Roadmap](DEVELOPMENT_ROADMAP.md) ·
[Design](GAME_DESIGN_DOCUMENT.md) · [Protocol](TECHNICAL_ARCHITECTURE.md)

## Playable today

Bellwater is a classless human sandbox in development. The current build
is local only. Gathering uses skill-only timing, visible interruptible
progress and level-gated resource tiers. Larger regions,
scalable quality and Windows delivery
for separate PCs remain on the [roadmap](DEVELOPMENT_ROADMAP.md).
The [Windows package](docs/windows.md) is for a local playtest on one PC.
The unsigned ZIP has no public release. The packaging handoff reports a
two-client extraction and restart test at 7b682cd. That package predates
the server's run control. Public accounts, social controls, traders and
random events remain planned. Keep test saves isolated.
The current build has no credential entry or public listener.

DEV-007 adds an [isolated account pilot](docs/account-pilot.md). The
playtest reports local mode and Bellwater 1. Only the WSS test harness
allows registration or sign-in. It uses separate saves and generated inputs.

The desktop client has [two connected villagers](docs/screenshots/bellwater-villagers.png),
click movement, gathering, fishing, foraging, a scrollable inventory and
skill panel, [quest journal](docs/screenshots/bellwater-journal.png) and
reconnect. Characters have skinned animation and PBR clothing. There is one
base body and hairstyle. Extreme poses may show clothing intersections.
The alders have wind-animated foliage and the ore uses textured stone
with copper seams. The terrain pass from e775772 adds textured ground,
moving grass, clouds, lighting and refractive water. The buildings pass
from 3e5cdd8 adds timber framing, slate roofs, lamps, bridge railings,
fences and village landmarks. The forest now uses animated leaf cards,
bark textures and instanced broadleaf trees, conifers and shrubs.
GPU performance has yet to be measured.

DEV-010 and DEV-012 add [three permanent quests and 15 skills](SKILL_PROGRESSION.md)
to the game. Successful actions advance only active quests. A single
character transaction commits terminal status and all XP. Save format 10
migrates formats 1 through 9. Existing quests, equipment, items, timers and XP
survive. Back up the database while the server is stopped before upgrading.

Press **B** for [Village activities](docs/screenshots/bellwater-workshop.png).
The workshop, badge controls, nine trade recipes and timed reed sprite
encounter are playable. Press **Space** while the sprite glows gold.
Use **J** for all three stories. The client integration from 82656dc
also combines simultaneous XP and item notifications.

DEV-006 adds the [shared ferry bell](TECHNICAL_ARCHITECTURE.md#shared-ferry-bell)
to the village. Use **B → Ferry bell** to see who fitted each part.
Completing the project shortens new resource waits to six seconds across
the village. Existing timers run to their original deadlines.

DEV-013 adds [timed work](docs/screenshots/bellwater-chopping.png),
[willow](docs/screenshots/bellwater-willow.png), tin, perch and sage.
Progress and the target are visible to other villagers. Only the matching
skill changes gathering duration. The new round minimap sits above separate
inventory and skills panels. At 1600×900 all 19 skill cells are visible
with the starter inventory. Larger inventories have independent scrolling.
The Gear tab shows the equipped badge.

DEV-014 adds [Glimmer moth and Mireback](COMBAT_DESIGN.md#creatures-of-the-crossing)
encounters. Press **M** or click either creature. Quick, Power, Ward and Spark
train Attack, Strength, Defence and Magic on victory.

DEV-018 opens on a [local name selector](docs/screenshots/bellwater-title.png)
with an original 36-second instrumental loop and mute button. Press **H**
to replay the skippable guide. Its panel occupies too much vertical space.
Quitting directly from the title can leave the audio resource in use at
shutdown. Entering the village before exit passed without that warning.

DEV-019 and DEV-020 add a server clock, weather, scenery checks, keyboard
travel and running. The renderer passed preview tests for sky transitions.
Live clock and weather display are pending. Walk with WASD or arrows,
click the map or ground and switch pace with the button beside the map.

DEV-021 adds [chat and friends](TECHNICAL_ARCHITECTURE.md#chat-and-friends)
to the server. The client controls, overhead speech and friend markers
await integration. The server keeps friend choices private across logins
and stores no chat history.

## Verification

- Go 1.27.5 and Godot 4.8 stable on Windows. `go test -cover -count=3 ./...`
  passed with 81.7% server and 92.0% game coverage. `go vet ./...` and
  `go mod verify` passed.
- Ten runs of the travel tests covered identical two-socket snapshots,
  a weather transition at midnight, restart, bridge traffic, blocked
  steps and unchanged gathering times. A [live scene test](tools/tests/arrival_loop.gd)
  joined through the title, skipped the guide, ran across the bridge
  and tried to leave the bridge over water. The exported world manifest
  matched all 18 solid building cells on the server.
- A real [Godot run](client/tests/monster_loop.gd) beat the
  [Glimmer moth](docs/screenshots/bellwater-glimmer.png) and
  [Mireback](docs/screenshots/bellwater-mire.png), checked the panel bounds,
  used all four skills and earned both common drops.
- `go test ./... -run Monster -count=10` passed, including timing,
  balance, simultaneous claims, all possible drop rolls, a failed
  victory write and two real sockets with a version 7 upgrade and restart.
- The [gathering test](client/tests/gathering_loop.gd) interrupted a cut
  before any reward. The first quest reduced alder time from 12 ticks to
  11 and left [fishing](docs/screenshots/bellwater-fishing.png) at 16.
  The willow gave 25 XP. Server tests checked all four gates, gear and
  ferry independence, interruption, failed saves, migration and restart.
- `go test ./... -run 'Quest|Journal|Skill|Trade'` covers the quest chain, 15
  independent curves, replay attempts, failed writes, separate characters,
  an existing save, a mid-quest disconnect and a post-reward restart.
  The linked trades test ran two cycles from gathering to restored fittings.
  The version 4 migration test preserved both completed and active quests.
- `go test ./... -run Project -count=5` passed. Two sockets migrated a
  version 5 village, installed four parts and saw the same completed bell
  after restart. Simulation tests cover simultaneous offers for one slot,
  stop, disconnect, failed final writes, retry and a newcomer’s benefit.
- `TestClientLoop` passed with two players and real scene input. The
  rendered test clicked an alder canopy and a copper deposit, completed
  the first story and verified level 2 Mining at 20 XP. It accepted the
  second story, fished, foraged, completed it and verified 25 XP each in
  Fishing and Foraging. The third story unlocked. Completed quests had no
  further action. A clean Godot import passed 27 tests, the check of all 11
  material presets and 33 maps, and the skin, clothing and motion tests.
- `TestClientLoop/workshop` passed headless and rendered. Fern completed
  three quests, crafted and equipped the badge, cooked stew and used
  [Guard now](docs/screenshots/bellwater-sprite.png). Final totals included
  55 Harmony XP and 40 Crafting XP. The separate rendered run with
  `BELLWATER_FULL_TRADES=1` earned XP in the original 15 skills, made a skiff, chart
  and restored fitting and [installed all four parts](docs/screenshots/bellwater-ferry.png).
  It checked one debit per part and a disabled button on completion.
- `go test ./server -run Account -count=10` checked real WSS joins, save
  isolation, unique salts, rollback, duplicate attempts and restored XP,
  inventory, position and permanent quest flags.
- Five runs of the social tests checked the six-tile boundary, one-way
  friend lists, offline removals, a version 9 migration, failed writes,
  disconnects, throttling, queue pressure and no saved chat transcript.
- Race detection remains outstanding because the current toolchain has
  cgo disabled and no C compiler on PATH. Keep the prototype on loopback.

## Next integration

Verify live weather, the clock, camera clearance and social controls.
Add optional events and loot trading. Account UI and recovery are pending.
No public access or deployment.
