# Bellwater • current status

**Local multiplayer prototype.** Continuous work requires an explicit owner
assignment. Default to paused otherwise. A stop or failed session check
takes priority. This document cannot authorize development.

[Run locally](README.md#play-locally) · [Roadmap](DEVELOPMENT_ROADMAP.md) ·
[Design](GAME_DESIGN_DOCUMENT.md) · [Protocol](TECHNICAL_ARCHITECTURE.md)

## Playable today

Bellwater is a classless human sandbox in development. The current build
is local only. The next gameplay priority is skill-only gathering speed,
visible interruptible progress and level-gated resource tiers. Active
monster encounters, larger regions, scalable quality and Windows delivery
for separate PCs remain on the [roadmap](DEVELOPMENT_ROADMAP.md).

The desktop client has [two connected villagers](docs/screenshots/bellwater-villagers.png),
click movement, gathering, fishing, foraging, a scrollable inventory and
skill panel, [quest journal](docs/screenshots/bellwater-journal.png) and
reconnect. Characters have skinned animation and PBR clothing. There is one
base body and hairstyle. Extreme poses may show clothing intersections.
The alders have wind-animated foliage and the ore uses textured stone
with copper seams. The terrain pass from e775772 adds textured ground,
moving grass, clouds, lighting and refractive water. Houses and distant
trees still use early models. GPU performance has yet to be measured.

DEV-010 and DEV-012 add [three permanent quests and 15 skills](SKILL_PROGRESSION.md)
to the game. Successful actions advance only active quests. A single
character transaction commits terminal status and all XP. Save format 6
migrates formats 1 through 5. Existing quests, equipment, items, timers and XP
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

## Verification

- Go 1.27.5 and Godot 4.8 stable on Windows. With `GODOT_BIN` and
  `BELLWATER_CLIENT_TEST=1`, `go test -cover -count=1 ./...` passed with
  75.3% server and 93.8% game
  coverage. `go vet ./...` and `go mod verify` passed.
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
  further action. A clean Godot import passed 25 tests, the check of all 11
  material presets and 33 maps, and the skin, clothing and motion tests.
- `TestClientLoop/workshop` passed headless and rendered. Fern completed
  three quests, crafted and equipped the badge, cooked stew and used
  [Guard now](docs/screenshots/bellwater-sprite.png). Final totals included
  55 Harmony XP and 40 Crafting XP. The separate rendered run with
  `BELLWATER_FULL_TRADES=1` earned XP in every skill, made a skiff, chart
  and restored fitting and [installed all four parts](docs/screenshots/bellwater-ferry.png).
  It checked one debit per part and a disabled button on completion.
- Race detection remains outstanding because the current toolchain has
  cgo disabled and no C compiler on PATH. The prototype has no account
  security. Keep it on loopback.

## Next integration

Remove the old badge speed effect and add skill-only work timing.
No public access or deployment.
