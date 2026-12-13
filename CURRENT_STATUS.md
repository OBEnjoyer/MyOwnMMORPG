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
- No gameplay tests or build yet. The setup image predates this work.

Next, exercise the v1 join, movement and harvest contract with two real
WebSocket connections and reopen the saved world. Review and run the client
against that server before publishing the first gameplay screenshot.
