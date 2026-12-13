# MyOwnMMORPG · Bellwater

![Two connected players in Bellwater wearing textured clothing](docs/screenshots/bellwater-villagers.png)

*Fern and Milo in the village square, captured in the running Godot client.
The characters use an original animated mesh and textured clothing. The
surrounding village still uses the earlier scenery.*

The ferry bell has fallen silent. Help the village workshop test a new
frame, follow silverfin along the river and learn why a reed sprite keeps
answering the missing bell.

## Play locally

Use Go 1.26 or newer and Godot 4.8. Run these from the repository root.

```sh
go test ./...
go run ./server
```

In another terminal, import the client once and join as Fern.

```sh
godot --headless --path client --import
godot --path client -- --name=Fern
```

Run `godot --path client -- --name=Milo` in a third terminal for a second
player. Each name selects a persistent character on this computer.

1. Press **J** and accept **A Frame for the Bell**. Progress starts at acceptance.
2. Click an alder and a russet ore rock. Your character walks into range
   and gathers. Click open ground to walk, scroll to zoom, right-drag
   to orbit and press Esc to stop.
3. Open the journal and complete the quest. Check the skill levels, then
   follow the next story to the silverfin pool and river mint.

![The journal after finishing A Frame for the Bell, with skill levels and rewards](docs/screenshots/bellwater-journal.png)

*The first story is complete. Where the Water Turns is now available.
The server saves completion and all quest XP in one transaction.*

Activities can be repeated. **Every quest is once per character.** The
server supports [three stories and 15 independently levelled skills](SKILL_PROGRESSION.md).
The client currently supports gathering, fishing, foraging and the journal.
The workshop and [reed sprite encounter](COMBAT_DESIGN.md) have server tests
and still need client controls. The third story depends on that encounter.

## Saves and limits

Use `ws://127.0.0.1:8787/ws`. The server rejects `localhost` and browser
origins. Names are local slots without passwords. Keep the prototype on
loopback. Stop the server with Ctrl+C. Back up `data/bellwater.db` while
the server is stopped before changing versions. Older formats 1–4 upgrade
on open. To run a separate village use `go run ./server -port 8791 -save data/second.db`.

## Art and verification

The [villager](client/assets/characters/README.md) has a 16-joint skeleton
and animated walking, idle and work poses. It currently has one body and
hairstyle with color variations. Clothing can intersect at extreme angles.
The [material library](docs/materials.md) includes 33 ambientCG texture maps
by Lennart Demes under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
The goal is a richly detailed, realistic world with expressive people and
animated surroundings. [Historical low-poly baseline](docs/screenshots/bellwater-baseline.png).

To run the client and integration checks from PowerShell with Godot on PATH,
use the following after import.

```powershell
godot --headless --path client --script res://assets/materials/check.gd
godot --headless --path client --script res://assets/characters/check.gd
godot --headless --path client --script res://tests/run_tests.gd
$env:GODOT_BIN = (Get-Command godot).Source
$env:BELLWATER_CLIENT_TEST = '1'
go test ./server -run 'TestGodotPeer|TestClientLoop' -count=1 -v
```

For real frames, set `BELLWATER_CAPTURE` to a new absolute PNG filename
before running the Go tests. The scene test saves the connected players
there and the journal beside it with a `-journal.png` suffix. It runs on
a temporary village and leaves your own save untouched.

[Status](CURRENT_STATUS.md) · [Roadmap](DEVELOPMENT_ROADMAP.md) ·
[Design](GAME_DESIGN_DOCUMENT.md) · [Architecture](TECHNICAL_ARCHITECTURE.md)
· [Research](RESEARCH_AND_ANALYSIS.md)

Development defaults to paused. An explicitly authorized continuous run
continues across checkpoints until an owner stop or a revoked session.
See [the working agreement](AGENTS.md).
