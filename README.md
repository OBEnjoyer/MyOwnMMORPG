# MyOwnMMORPG

**Bellwater** is a small river settlement where the bellmakers have run
out of materials. The first goal is to walk across the village with a
friend, harvest wood and ore, and come back to a character who remembers
the trip. Later, neighbors will be able to spend those materials together
to bring the village bells back into service.

## Try the local server

The Go server supports shared movement, woodcutting, mining, crafting,
a [reed sprite encounter](COMBAT_DESIGN.md) and saved progress. Two
headless Godot clients have tested movement and gathering together.
The graphical client is still in development.

With Go 1.26 or newer, run these from the repository root.

```sh
go test ./...
go run ./server
```

Use the numeric address `ws://127.0.0.1:8787/ws`. The server rejects
`localhost` and browser origins. Stop it with Ctrl+C. Character names
select local save slots without passwords. Keep the server on your computer.

The server stores progress in `data/bellwater.db` and upgrades version 1 and 2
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

<details>
<summary>Earlier workspace preview, before development</summary>

![Archived setup view of the two Orca panes](docs/screenshots/orca-workspace.png)

</details>
