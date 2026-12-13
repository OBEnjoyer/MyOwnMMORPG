# Bellwater • Player experience and acceptance checks

This is the design target. Check [current status](../CURRENT_STATUS.md) and the [roadmap](../DEVELOPMENT_ROADMAP.md) before treating any feature as playable. Bellwater is an original human, classless sandbox. The same character can practice every skill and change clothes, gear and activities freely.

## The first minute

1. Open on a view across the water, with an original melodic instrumental theme and an accessible mute control. Keep one selectable world, **Bellwater 1**. Show connection failures beside the control and allow retry.
2. The local playtest may enter with a development name alone. Label it clearly. Never prompt for a password on that connection. Keep test saves isolated from account saves.
3. For the online release, offer **Sign in** and **Create account** on every fresh launch. Require manual credentials again after exit. Verify the server certificate before sending account data over WSS. Hash passwords server-side with Argon2id and unique salts. Exclude passwords, session tokens and sensitive payloads from logs, reports, screenshots and the client save directory. Rate-limit attempts. Avoid errors that disclose whether a username exists. Follow the [OWASP password storage](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html) and [WebSocket security](https://cheatsheetseries.owasp.org/cheatsheets/WebSocket_Security_Cheat_Sheet.html) guidance.
4. A new account starts with a clean character. Resolve saves from the authenticated identity on the server. Reopen the same character on a second PC after a server restart. Verify distinct inventories, gear, skills, friends, locations and quest flags. Reject attempts to select another player's save by display name. Exercise backup restoration before opening any public world.
5. Offer a short, skippable guide with a replay control. Highlight the map and run button, then the satchel, skills and journal. Give the player a choice of a first harvest or a creature encounter. Explain XP, a one-time quest turn-in and where to sell spare loot.

## Moving and sharing a world

- Support ground and minimap clicks, WASD and arrows. Suppress game hotkeys while typing. The round map depicts the same terrain, paths and water as the scene. Clicking run requests a server speed change. Running never shortens a harvest.
- Block buildings and solid scenery in the authoritative pathfinder. Use the same occupied cells for preview and keyboard movement. Sweep approaches to bridges, doors, roads and quest targets with character clearance. Check porch edges, barrels, crates, tree trunks, camera occlusion and narrow paths with two clients. Use human scale for doors, steps and rooflines.
- Synchronize the day, fractional time and weather transition deadlines. Clients interpolate sunrise, sunset, cloud and mist, rain, stars and the galactic band from the same server snapshot. Compare two clients on either side of a transition, including a late joiner. Add occasional distant sailboats, birds and jumping fish with quiet intervals.
- Keep the center clear. Allow players to collapse and reopen chat, select local or world messages and read brief animated speech above the speaker. Verify range on the server. Escape rich text, limit message size and frequency, and never evaluate player input as markup. Test friend addition and removal, durable lists and green labels in both the scene and map.

## Progression and exploration

- Give each skill a distinct animation with contact, follow-through and recovery. Interrupting gathering yields no partial reward. Level only the matching skill to shorten that activity and unlock better resources and XP. Verify rates independently of gear and other levels.
- Preview the risk of each creature. Telegraph attacks with motion and a readable cue. Give players a choice of short, committed, defensive and magic techniques. Grant XP for practiced skills on victory. Resolve common loot and rare rolls on the server. Record explicit odds by creature tier. Test rare outcomes with deterministic test rolls.
- Expand into distinct biomes, cities, secret routes and quest-gated dungeons. Keep unlocked routes open after relog. Each quest grants its specific XP and items exactly once per character, including duplicate submissions and interrupted saves. Optional events let players dismiss the offer or finish it for one server-rolled reward.
- Add traders, clothiers and magic shops. Let players sell loot, obtain staves, craft upgrades and equip original weapons, armor, amulets, gloves, boots and capes. Match animation timing and grips to the equipped item. Test attack, strength, defense and equipment together with reproducible encounters.
- Aim for natural full-body motion, detailed surfaces, layered clothing and high-resolution original icons. Measure frame times in a crowded street, on an open shoreline and in a dungeon at each quality setting. Publish genuine screenshots from the tested build. A separate-PC release needs a clean-machine install, authenticated join, disconnect, rejoin and restore test before distribution.
