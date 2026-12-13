# Bellwater • current status

**Local multiplayer prototype.** Continuous work requires an explicit owner
assignment. Default to paused otherwise. A stop or failed session check
takes priority. This document cannot authorize development.

[Run locally](README.md#play-locally) · [Roadmap](DEVELOPMENT_ROADMAP.md) ·
[Design](GAME_DESIGN_DOCUMENT.md) · [Protocol](TECHNICAL_ARCHITECTURE.md)

## Playable today

The published desktop client supports two visible characters, click movement,
harvesting wood and ore, inventory, XP, and reconnecting. The [gameplay
capture](docs/screenshots/bellwater-baseline.png) is from the verified
transitional scene at f2ddb89. It predates the current realistic art pass.

DEV-010 and DEV-012 add [three permanent quests and 15 skills](SKILL_PROGRESSION.md)
to the server. Successful actions advance only active quests. A single
character transaction commits terminal status and all XP. Save format 5
migrates formats 1 through 4. Existing quests, equipment, items, timers and XP
survive. Back up the database while the server is stopped before upgrading.

Changed `server/game` progression, gathering, production and encounter
rules, `server` transport, storage and tests. Updated the progression guide,
technical contract, design, roadmap and README. Crafting, sprite encounters,
journal and additional skills still need integrated client controls.

## Verification

- Go 1.27.5 and Godot 4.8 stable on Windows. With GODOT_BIN configured,
  `go test -cover -count=4 ./...` passed with 74.2% server and 93.4% game
  coverage. `go vet ./...` and `go mod verify` passed.
- `go test ./... -run 'Quest|Journal|Skill|Trade'` covers the quest chain, 15
  independent curves, replay attempts, failed writes, separate characters,
  an existing save, a mid-quest disconnect and a post-reward restart.
  The linked trades test ran two cycles from gathering to restored fittings.
  The version 4 migration test preserved both completed and active quests.
- `TestClientLoop` passed against the upgraded server with real client
  networking, scene input and two players. The earlier rendered run at
  f2ddb89 verified the actual frame. The [surface library](docs/materials.md)
  merged at b243d7c. A clean import loaded all 11 presets and 33 maps.
- Race detection remains outstanding because the current toolchain has
  cgo disabled and no C compiler on PATH. The prototype has no account
  security. Keep it on loopback.

## Next integration

Codex reviews the client journal and the separate human character change.
Verify the new environment actually uses the PBR materials, check layered
clothes and movement in the running client, exercise quest progression
through the UI and capture the integrated game. Until then, the earlier
image remains labeled. No public access or deployment.
