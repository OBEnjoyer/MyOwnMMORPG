# Bellwater roadmap

One village, one shared resource cycle, and a reason to return. Each row
defines the evidence needed to advance. The first slice is local only.

| Task | Priority | Depends on | Scope, owner and verification gate | State and evidence |
| --- | --- | --- | --- | --- |
| DEV-001 | P0 | Kickoff | Codex • Go world, saves and transport. Two sockets must see each other, walk around obstacles, contest a node and retain progress after restart. | Verified complete • 4629c81 and [review follow-up](CURRENT_STATUS.md) |
| DEV-002 | P0 | v1 contract | Claude • 3D client, input, camera and HUD. Verify two names, movement, gathering feedback and reconnect with a real server. | In progress • 18 protocol tests passed, scene pending |
| DEV-003 | P0 | 001, 002 | Codex • integration. Review both sides, run two clients, check saved XP, inspect a gameplay capture and reproduce from the README. | In progress • network layer verified, graphical checks pending |
| DEV-004 | P1 | 001 for server, 003 for UI | Production and equipment. Turn wood and ore into a wearable bellmaker's badge. Test insufficient inputs, repeated intent, equip and reload. | In progress • server tests passed, UI pending |
| DEV-005 | P1 | 004 server, then UI | Village encounter. Telegraph the sprite's pulse, resolve engagement and recovery on the server, and test range, simultaneous claims and reconnect. | In progress • [server rules tested](COMBAT_DESIGN.md), visual feedback pending |
| DEV-006 | P1 | 004 | Settlement project. Accept contributions toward a ferry bell. Verify two contributors, one permanent unlock, no second debit and continued basic access. | Not started |
| DEV-007 | P0 | 003 | Identity and database. Prove migrations, recovery, exclusive logins and transactional inventory transfers before external access or trade. | Not started |
| DEV-008 | P1 | 005, 006, 007 | Multiplayer slice. Add a bank, consent-based exchanges and an original village quest. Replay disconnects and cancellations, audit item totals, playtest onboarding. | Not started |
| DEV-009 | P2 | 008 | Economy and scale. Simulate prices and sinks, measure server costs under load, then evaluate a marketplace and a second area. | Deferred pending evidence of demand and stable transfers |

Expand content after the village works end to end. Alpha needs backup and
restore drills, accessibility checks, load and abuse tests and human feedback.
Beta, public deployment and spending require separate decisions. No release
date or population target is implied.
