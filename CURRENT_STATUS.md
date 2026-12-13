# Bellwater • development status

**Foundation in progress.** The owner authorized continuous development across
checkpoints. An owner stop or failed session check takes priority. Outside an
explicit assignment the default is paused. This file cannot start a session.

## Current priorities

DEV-010 and DEV-011 take priority. The owner replaced the low-poly direction
with richly textured realistic 3D, natural human proportions, layered
clothing, expressive full-body animation and lively surroundings. Preserve
the playable checkpoint at f2ddb89 as a visual reference. The [materials
library](docs/materials.md) from dfd2f15 passed a clean Godot 4.8 import,
`res://assets/materials/check.gd` (11 presets and 33 maps) and all 20
client tests. No realistic render has been verified yet.

The server and client are adding a journal with permanent once-per-character
quests, atomic quest XP, new repeatable activities and individual skill levels.
Test old saves, duplicate requests, separate characters, storage failure,
reconnect and restart. The [design](GAME_DESIGN_DOCUMENT.md) records the
target. Public access and credentials stay out of scope.

## Kickoff from e839de6

- Codex owns DEV-001 on main. Claude owns DEV-002 under `client/` on a separate
  branch. Only Codex publishes integrated checkpoints.
- The checkout was clean and matched origin/main. Git 2.56.1, Go 1.27.5 and
  Godot 4.8 stable responded locally. PostgreSQL, Docker, Blender and a C
  compiler were absent from PATH. None is required for the first loop.
- Updated the working agreement and README. Added the [roadmap](DEVELOPMENT_ROADMAP.md),
  [research notes](RESEARCH_AND_ANALYSIS.md), [technical plan](TECHNICAL_ARCHITECTURE.md)
  and [threat model](SECURITY_THREAT_MODEL.md).
- The setup image predates this work.

## DEV-001 • local server

Added the Go module, ignore rules, `server/game` simulation, WebSocket hub,
bbolt persistence and tests under `server/`. Run `go run ./server` from
the root. See [README](README.md) for the optional Godot check.

- Go build, `go mod verify` and `go vet ./...` passed. With GODOT_BIN set,
  `go test -cover -count=3 ./...` passed. Coverage was 70.2% in server and
  92.4% in game. The four-second decoder fuzz run passed 5,941 executions.
- Two Godot peers saw each other, gathered different materials and received
  10 XP each. Go socket tests verified movement across the bridge, duplicate
  login rejection, private rewards, disconnect, relog and database restart.
  Simulation tests covered competing claims and rollback on write failure.
- Race testing is outstanding. The installed Go environment has cgo disabled
  and no C compiler on PATH. No external exposure, accounts or trade.

## Independent review and workshop server

Claude independently ran vet and both Go packages at 4629c81. Review
identified a stalled socket that could hold a character name. Added a
heartbeat and tests for eviction, a healthy connection and the command
budget. Aligned route tie-breaking and documented the address and errors.

Codex verified 18/18 client tests from a clean export of the protocol layer.
Two instances of its real networking and model code crossed the bridge,
observed shared regrowth timers, earned private XP and rejoined the running
server. That layer alone lacks the main scene. It stays on the client branch
until the graphical client is ready.

DEV-004 adds the [village catalog](server/game/content/bellwater.json),
crafting and equipment in `server/game`, wire commands, save migration and
regression tests. With GODOT_BIN set, `go test -cover -count=5 ./...`
passed on Windows at 74.8% server and 93.4% game coverage. Vet and build
passed. Tests cover cancellation, duplicate commands, storage faults,
equipping, the speed bonus and database restart. The badge has no UI yet.

## DEV-005 • reed sprite server

With the workshop server verified at 66f11da, added catalog-driven encounter
rules, challenge and guard commands, exclusive engagement, safe return,
rewards and a persistent rest timer. [Combat notes](COMBAT_DESIGN.md)
include the protocol and exact tests. The graphical encounter is pending.
With GODOT_BIN set, `go test -cover -count=3 ./...` passed with 74.8% server
and 93.2% game coverage. Server build and vet passed too.

## DEV-002 and DEV-003 • graphical baseline

Integrated Claude's `client/` commits 8b58102 and 976ca34 after review.
The headless suite passed. With GODOT_BIN, BELLWATER_CLIENT_TEST and
BELLWATER_CAPTURE set as in the [README](README.md), the full
`go test ./server -run TestClientLoop -count=1 -v` passed. The harness in
`server/client_test.go` and `tools/tests/` imported a clean project, checked
two live network clients and drove the scene with Godot mouse events.
The first test attempt targeted an offscreen rock. Zooming out through
normal input made the route visible. Inspected the [actual frame](docs/screenshots/bellwater-baseline.png)
with two villagers, both items and both XP gains. The baseline has no
crafting, quest or encounter controls.

Next, complete the once-only quest transaction tests and integrate journal,
skills and reviewed visual changes with fresh captures.
