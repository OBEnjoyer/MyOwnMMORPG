# MyOwnMMORPG

![Bellwater baseline showing Fern and Milo in the square with wood, ore and skill XP](docs/screenshots/bellwater-baseline.png)

*Transitional low-poly baseline from the running Godot client. Fern has
just gathered wood and ore. Milo is a second connected player.*

## Bellwater's direction

We are building an original, richly detailed, realistic 3D village with
textured surfaces, naturally proportioned people, layered clothing,
expressive full-body motion and animated daily life. The first running
scene is a **transitional low-poly baseline**. The realistic art pass is
in development.

The [surface library and licenses](docs/materials.md) cover all 33
ambientCG texture maps by Lennart Demes, released under
[CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
All eleven Godot presets pass the import check. The scene above predates
their use in the environment and clothing.

The server supports 15 independently levelled skills. Practice
an activity as often as you like. Each original quest can be finished
**only once per character**, with its skill XP saved alongside completion.
See [three quests and the skill guide](SKILL_PROGRESSION.md) for the
practice loops and XP rewards. Journal and production controls are still
being integrated.

**Bellwater** is a small river settlement where the bellmakers have run
out of materials. The first goal is to walk across the village with a
friend, harvest wood and ore, and come back to a character who remembers
the trip. Later, neighbors will be able to spend those materials together
to bring the village bells back into service.

## Play locally

The Go server supports shared movement, woodcutting, mining, crafting,
a [reed sprite encounter](COMBAT_DESIGN.md) and saved progress. The baseline
client exposes movement, woodcutting and mining. Crafting and the sprite
still need client controls.

With Go 1.26 or newer, run these from the repository root.

```sh
go test ./...
go run ./server
```

With Godot 4.8 on PATH, open another terminal in the repository root.
Import the project once, then start the client.

```sh
godot --headless --path client --import
godot --path client -- --name=Fern
```

For a second player, run `godot --path client -- --name=Milo` in another
terminal. Click the ground to walk. Click a tree or ore rock to approach
and harvest it. Scroll to zoom, right-drag to orbit and press Esc to stop.
Reconnect with the same name to resume. [More controls](client/README.md)

Use the numeric address `ws://127.0.0.1:8787/ws`. The server rejects
`localhost` and browser origins. Stop it with Ctrl+C. Character names
select local save slots without passwords. Keep the server on your computer.

The server stores progress in `data/bellwater.db` and upgrades versions 1–4
saves when opened. Back up the file with the server stopped before changing
versions. To start a separate village, run
`go run ./server -port 8791 -save data/second.db`.

To include the Godot 4.8 smoke test in PowerShell, set
`$env:GODOT_BIN = (Get-Command godot).Source` and run
`go test ./server -run TestGodotPeer -count=1 -v`. This starts a temporary
server on a free loopback port and leaves your village alone.

[Roadmap](DEVELOPMENT_ROADMAP.md) · [Status and tests](CURRENT_STATUS.md) ·
[Architecture](TECHNICAL_ARCHITECTURE.md) · [Research](RESEARCH_AND_ANALYSIS.md)

Development defaults to paused. During an explicitly authorized continuous
run, the team works through successive verified checkpoints until the owner
stops work or the session is revoked. See [working agreement](AGENTS.md).

For the full two-client check, also set `$env:BELLWATER_CLIENT_TEST = '1'`
and run `go test ./server -run TestClientLoop -count=1 -v`. Optionally set
`BELLWATER_CAPTURE` to an unused absolute PNG filename to render the scene
with a graphics device and save a real frame after both harvests.
