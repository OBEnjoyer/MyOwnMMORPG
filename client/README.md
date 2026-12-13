# Bellwater client (Godot 4)

Low-poly 3D client for the Bellwater village prototype. Every mesh is built in
code from flat-shaded primitives (no imported art), so the project has no
third-party assets. The server is authoritative. The client renders state and
sends intents only.

## Run

```powershell
# from the repository root, with the server listening on 127.0.0.1:8787
godot --path client                                   # joins as Fern
godot --path client -- --name=Oak                     # a second villager
godot --path client -- --url=ws://127.0.0.1:8791/ws   # another server port
```

Use `127.0.0.1`, not `localhost`. The server only accepts that host.

| Input | Action |
| --- | --- |
| Left click on ground / minimap | Walk there (path preview dots show the expected route) |
| Left click on a tree or ore rock | Walk next to it and gather once |
| Esc | Stop |
| Right/middle drag, Q/E, arrow keys | Rotate and tilt the camera |
| Mouse wheel, + / - | Zoom |
| Home | Reset camera |
| Ctrl + / Ctrl - | Interface scale |

## Test

```powershell
godot --headless --path client --import                       # first run only
godot --headless --path client --script res://tests/run_tests.gd
```

The suite covers protocol parsing and sanitising, grid rules and path
previews, state diffing, CLI options and the reconnecting WebSocket client. It
also boots the main scene against a local WebSocket test fixture that has no
game rules.

## QA options

`--auto=gather:t1,wait:3,move:9:9,stop` runs a short script of real intents
after the first state. `--report=out.json` writes the final client state on
quit. `--screenshot=frame.png --screenshot-delay=6` saves one rendered frame and
quits. `--quit-after=N` exits after N seconds.

## Layout

- `scripts/net/`: protocol v1 and the WebSocket client
- `scripts/grid.gd`, `scripts/world_state.gd`: contract grid and snapshot diffing
- `scripts/world/`: procedural art (palette, props, terrain, nodes, characters, overlays)
- `scripts/ui/`: HUD, minimap and vector glyphs
- `shaders/`: flat vertex-colour material with foliage sway, stylised water
