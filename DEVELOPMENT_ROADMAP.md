# Bellwater roadmap

One village, one shared resource cycle, and a reason to return. Each row
defines the evidence needed to advance. The first slice is local only.
The [world playtest checklist](docs/world-experience.md) covers the
broader experience across milestones.

| Task | Priority | Depends on | Scope, owner and verification gate | State and evidence |
| --- | --- | --- | --- | --- |
| DEV-013 | P0 | 010, 012 | Skill-only gathering with visible progress, distinct animations and level-gated higher XP resources. Test cancellation, timing with different gear, migration and reconnect. | Verified complete • [timed gathering](docs/screenshots/bellwater-fishing.png), all four unlocks and save upgrade tested |
| DEV-014 | P1 | 013 | Classless active PvE with original monsters, Attack, Strength, Defence, Magic and Harmony, gear effects and server-rolled loot. Test rare probabilities and once-only rewards. | In progress • [two playable encounters](README.md#creatures-of-the-crossing) verified through Godot. Wider gear effects pending |
| DEV-015 | P1 | 014 | Craft equipment upgrades, change clothes, introduce NPC shops and magic staves. Connect biomes and cities with quest-gated dungeons and secrets. | Planned |
| DEV-016 | P1 | 011 | Original high-resolution UI, sprites and audio. Scalable quality settings, measured frame time and memory across representative scenes. | Four presets, antialiased icons, skill tooltips and a [village benchmark](docs/performance.md). Crowds, memory and lower-end hardware pending |
| DEV-017 | P1 | 013 for local, 007 for remote | Package a Windows client without private data. Verify clean-machine launch and a private, authenticated two-PC path before any remote play. | Local [Windows ZIP](docs/windows.md) built and inspected. Separate-PC testing pending |
| DEV-010 | P0 | 001 | Persistent quest journal, levels and new training. Complete multiple original quests once per character. Test migration, duplicate attempts, rollback, independent slots and restart. | Verified complete • all three stories completed through the client, [journal](docs/screenshots/bellwater-journal.png) and persistence verified |
| DEV-011 | P0 | 002 baseline | Realistic 3D art. Integrate licensed detailed PBR textures, natural human proportions, layered clothing, expressive full-body animation and moving scenery. Inspect genuine renders at each visible milestone. | In progress • [villagers](docs/screenshots/bellwater-villagers.png), clothing, alders, ore, terrain, water, cottages and bridge verified. [Forest](docs/screenshots/bellwater-glimmer.png) instanced and rendered. Building fade tested. Check occlusion in larger areas |
| DEV-012 | P1 | 010 | Expand to at least 15 independently levelled skills with repeatable practice, quest XP, useful unlocks and verified persistence. | Verified complete • [15 tracks](SKILL_PROGRESSION.md) trained through the full Godot production chain |
| DEV-001 | P0 | Kickoff | Codex • Go world, saves and transport. Two sockets must see each other, walk around obstacles, contest a node and retain progress after restart. | Verified complete • 4629c81 and [review follow-up](CURRENT_STATUS.md) |
| DEV-002 | P0 | v1 contract | Claude • 3D client, input, camera and HUD. Verify two names, movement, gathering feedback and reconnect with a real server. | Verified complete • transitional baseline 976ca34 |
| DEV-003 | P0 | 001, 002 | Codex • integration. Review both sides, run two clients, check saved XP, inspect a gameplay capture and reproduce from the README. | Verified complete • [captured game](docs/screenshots/bellwater-baseline.png) and TestClientLoop |
| DEV-004 | P1 | 001 for server, 003 for UI | Production and equipment. Turn wood and ore into a wearable bellmaker's badge. Test insufficient inputs, repeated intent, equip and reload. | Verified complete • [workshop](docs/screenshots/bellwater-workshop.png) craft and equip tested through Godot |
| DEV-005 | P1 | 004 server, then UI | Village encounter. Telegraph the sprite's pulse, resolve engagement and recovery on the server, and test range, simultaneous claims and reconnect. | Verified complete • [server rules](COMBAT_DESIGN.md) and [timed guard](docs/screenshots/bellwater-sprite.png) tested |
| DEV-006 | P1 | 004 | Settlement project. Accept contributions toward a ferry bell. Verify two contributors, one permanent unlock, no second debit and continued basic access. | Verified complete • [four deliveries](docs/screenshots/bellwater-ferry.png) in Godot, contested deliveries and restart tested on server |
| DEV-007 | P0 | 003 | Server-bound accounts, manual login or registration every launch, Bellwater 1 selector, encrypted transport, salted memory-hard hashes. Test fresh and returning users, exclusive logins, migration, recovery and isolation from local mode. | [Isolated WSS pilot](docs/account-pilot.md) tested. Account UI, recovery and cross-PC verification pending |
| DEV-018 | P1 | 013 | Original instrumental title theme, compact UI and optional guide to quests, skills, encounters and selling loot. | [Title and music](docs/screenshots/bellwater-title.png) and five-page guide tested. Guide layout, title shutdown and trader page pending |
| DEV-019 | P1 | 011 | Synchronize time, weather, sunrise, sunset and night sky. Add birds, leaping fish, boats and a look-up camera. Verify two clients agree. | Shared sky verified with two clients. Birds, fish and punt integrated. Dark nights and look-up camera need work |
| DEV-020 | P1 | 011 | Click, WASD, arrows, round HD minimap and run toggle. Share collision data, test routes around solid props, keep bridges and roads clear, refine movement and gear poses. | In progress • [Controls](README.md#getting-around), running and bridge verified. Prop clearance and server scenery agree in this village. Retest on expansion |
| DEV-021 | P1 | 007 | Collapsible local and global chat, fading speech and persistent friends with green markers. Test privacy, add and remove, and reconnect. | [Local and World chat](docs/screenshots/bellwater-chat.png), speech expiry, [private friend lists](docs/screenshots/bellwater-friends.png), removal and reconnect tested |
| DEV-022 | P1 | 014 | Loot traders and dismissible random events. Verify item totals, randomized rewards and duplicate handling. | [Optional event server](TECHNICAL_ARCHITECTURE.md#optional-events) tested. Trader and event controls pending |
| DEV-008 | P1 | 005, 006, 007 | Multiplayer slice. Add a bank, consent-based exchanges and an original village quest. Replay disconnects and cancellations, audit item totals, playtest onboarding. | Not started |
| DEV-009 | P2 | 008 | Economy and scale. Simulate prices and sinks, measure server costs under load, then evaluate a marketplace and a second area. | Deferred pending evidence of demand and stable transfers |

Expand content after the village works end to end. Alpha needs backup and
restore drills, accessibility checks, load and abuse tests and human feedback.
Beta, public deployment and spending require separate decisions. No release
date or population target is implied.
