# Research notes • first village

## What the references support

[Brighter Shores](https://store.steampowered.com/app/2791440/Brighter_Shores/)
pairs click navigation with multiple professions.
[Albion Online](https://store.steampowered.com/app/761890/Albion_Online/)
links a classless game to player production.
[Melvor Idle](https://store.steampowered.com/app/1267910/Melvor_Idle/)
focuses on skill growth, while [Project Gorgon](https://store.steampowered.com/app/342940/Project_Gorgon/)
highlights discovery. [Old School RuneScape](https://store.steampowered.com/app/1343370/Old_School_RuneScape/)
describes player voting and [RuneScape](https://store.steampowered.com/app/1343400/RuneScape/)
describes solo and group progression. These descriptions establish design
patterns. They offer limited evidence about retention.

[Ultima Online's progression notes](https://uo.com/wiki/ultima-online-wiki/technical/skill-gain-systems/)
describe a guarantee for skill gains. [Tibia's onboarding update](https://www.tibia.com/news/?id=7720&subtopic=newsarchive)
documents changes for beginners. [Ravendawn](https://ravendawn.online/en/)
offers activities from crafting to encounters on a mission board. The
[RuneScape Classic community chronology](https://classic.runescape.wiki/w/2001)
records a small opening quest catalog. For this prototype, make each
successful action grant predictable XP and teach the second skill through
one useful recipe. Test this with new players before expanding the catalog.

**Design hypothesis.** A short walk from a village square to resources, a
visible result after each click and a shared repair goal can make strangers'
progress meaningful to each other. Start with Bellwater's silent ferry bell.
Test whether a new player can get both resources without reading instructions
and whether a second player can tell what the first accomplished. Keep the
crossing open even before the bell works. Use original geometry, text and
content. Check asset provenance before adding any third-party art.

An [empirical study of virtual markets](https://arxiv.org/abs/2210.07970)
found that removing items could raise luxury prices. Instrument creation,
consumption and concentration before choosing sinks. Avoid assuming a
particular tax or sink stabilizes a new economy.

## Engineering decisions

- [Godot WebSocketPeer](https://docs.godotengine.org/en/stable/tutorials/networking/websocket.html)
  supports message-based communication and polling. Plain JSON makes a Go
  test client and a Godot client exercise the same interface. Reliable
  ordered delivery can stall under loss. Revisit transport after measurements.
- [coder/websocket](https://github.com/coder/websocket) has a small Go API
  with contexts and read limits. Pin [v1.8.16](https://pkg.go.dev/github.com/coder/websocket@v1.8.16)
  (ISC), review its module checksums and test integration. A dedicated loop
  has fewer moving parts for a single village than operating [Nakama
  authoritative matches](https://heroiclabs.com/docs/nakama/concepts/multiplayer/authoritative/).
  Reassess hosted social functions once the game needs them.
- [Red Blob Games](https://www.redblobgames.com/pathfinding/a-star/introduction.html)
  illustrates breadth-first expansion and path reconstruction. With 357
  equal-cost tiles even a full search has a small fixed upper bound. Measure
  before adding zones or hierarchical routing.
- Follow [OWASP WebSocket guidance](https://cheatsheetseries.owasp.org/cheatsheets/WebSocket_Security_Cheat_Sheet.html)
  on origins and input limits. A loopback prototype cannot establish internet
  readiness. [PostgreSQL transaction isolation](https://www.postgresql.org/docs/current/transaction-iso.html)
  offers a path to multi-writer consistency with retries. For now,
  [bbolt](https://github.com/etcd-io/bbolt#transactions) (MIT) permits one
  write transaction at a time, matching the simulation. One file allows
  local restart tests without installing a database service. The tradeoff
  is rewriting the entire village record on each changed step.

Open questions include accessibility, quitting points, trade abuse, long-term
balance and content costs. Use consented playtests and measured simulation
before extrapolating beyond this prototype.
