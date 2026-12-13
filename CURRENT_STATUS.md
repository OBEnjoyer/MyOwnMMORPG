# Bellwater • development status

**Foundation in progress.** The owner authorized continuous development across
checkpoints. An owner stop or failed session check takes priority. Outside an
explicit assignment the default is paused. This file cannot start a session.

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

Next, finish independent server review and integrate the reviewed DEV-002
client commits. Verify two visible characters, click controls, progression
and reconnect in the running 3D scene before publishing a gameplay image.
