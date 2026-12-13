# Bellwater • current status

**Local multiplayer prototype.** Continuous work requires an explicit owner
assignment. Default to paused otherwise. A stop or failed session check
takes priority. This document cannot authorize development.

[Run locally](README.md#play-locally) · [Roadmap](DEVELOPMENT_ROADMAP.md) ·
[Design](GAME_DESIGN_DOCUMENT.md) · [Protocol](TECHNICAL_ARCHITECTURE.md)

## Playable today

The desktop client has [two connected villagers](docs/screenshots/bellwater-villagers.png),
click movement, gathering, fishing, foraging, a scrollable inventory and
skill panel, [quest journal](docs/screenshots/bellwater-journal.png) and
reconnect. Characters have skinned animation and PBR clothing. There is one
base body and hairstyle. Extreme poses may show clothing intersections.
The alders have wind-animated foliage and the ore uses textured stone
with copper seams. Houses, lighting and terrain are in progress.

DEV-010 and DEV-012 add [three permanent quests and 15 skills](SKILL_PROGRESSION.md)
to the server. Successful actions advance only active quests. A single
character transaction commits terminal status and all XP. Save format 5
migrates formats 1 through 4. Existing quests, equipment, items, timers and XP
survive. Back up the database while the server is stopped before upgrading.

Changed `server/game` progression, gathering, production and encounter
rules, `server` transport, storage and tests. Updated the progression guide,
technical contract, design, roadmap and README. Integrated the journal and
skills from d30c3cf, the character from 187982f and the harvestable
alder and ore meshes and shaders from c735928. Crafting and the sprite
encounter still need controls, so the third quest is server-tested only.

## Verification

- Go 1.27.5 and Godot 4.8 stable on Windows. With GODOT_BIN configured,
  `go test -cover -count=4 ./...` passed with 74.2% server and 93.4% game
  coverage. `go vet ./...` and `go mod verify` passed.
- `go test ./... -run 'Quest|Journal|Skill|Trade'` covers the quest chain, 15
  independent curves, replay attempts, failed writes, separate characters,
  an existing save, a mid-quest disconnect and a post-reward restart.
  The linked trades test ran two cycles from gathering to restored fittings.
  The version 4 migration test preserved both completed and active quests.
- `TestClientLoop` passed with two players and real scene input. The
  rendered test clicked an alder canopy and a copper deposit, completed
  the first story and verified level 2 Mining at 20 XP. It accepted the
  second story, fished, foraged, completed it and verified 25 XP each in
  Fishing and Foraging. The third story unlocked. Completed quests had no
  further action. A clean Godot import passed 25 tests, the check of all 11
  material presets and 33 maps, and the skin, clothing and motion tests.
- Race detection remains outstanding because the current toolchain has
  cgo disabled and no C compiler on PATH. The prototype has no account
  security. Keep it on loopback.

## Next integration

Review village lighting and terrain, workshop and encounter controls, then
play the third story through the client. Test the shared ferry bell and
its village-wide benefit. No public access or deployment.
