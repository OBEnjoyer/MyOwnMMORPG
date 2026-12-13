# Bellwater design bible

*The crossing, the people who keep it, and the sound that travels farther than they do.*

This guide describes what to build and how to judge it. The [playable status](../CURRENT_STATUS.md) and [combat rules](../COMBAT_DESIGN.md) describe what works today. The opening artwork is a concept painting. Links to playtest screenshots show existing game builds. New ideas below are proposals until tested.

![A river worker looks across a wet landing toward the watermill. Blue cloth ties the bell rope and echoes the dyer's washing across the river.](art-direction/first-crossing.png)

*First crossing, after rain* • [Concept painting and generation notes](art-direction/first-crossing.md). This is the visual target for a future environment pass.

## Let the river explain the world

Stand beside the ferry before dawn. At the ordinary play distance a pale rope should lead the eye from the landing to the bell. Walk closer. The edge of the post has a groove at the same height as the rope. The ferryman has wrapped a scrap of blue cloth around the fray. Across the water, the clothier carries a bolt in that weave. A player who has earned Kingfisher blue might recognize it without a line of dialogue.

That is the standard for a detail worth adding. It reveals how a place works, who lives there, or what a player can do. Give important objects all three.

| Place | Read it from the road | Reward a closer look | Recognize it by ear |
| --- | --- | --- | --- |
| [The crossing](screenshots/bellwater-villagers.png) | Warm lime plaster, dark framing, a wheel against the sky | Damp wood below the high-water mark, pale replacement brackets and uneven wear on the landing | Rope tension, irregular wheel knocks, a working bell after the shared repair |
| [Bracken Rise](screenshots/bellwater-bracken.png) | Windward slopes and an opening between the trees | Lichen on the sheltered faces, an old survey mark almost hidden by a repair | Wind breaks as the path drops behind stone |
| [Lowmere](screenshots/bellwater-marsh.png) | Low horizontal reeds and narrow light on black water | Bent reeds point to a used bank. Mud darkens the bottom of a boot | Soft suction underfoot, a fish breaking the surface, then a stretch of quiet |
| [Bellglass Hollow](screenshots/bellwater-hollow.png) | A cool seam of light interrupts the rock | Broken facets repeat the geometry of the Cairnweaver shell | Three diminishing reflections introduce the creature's rhythm before combat |
| Larkcross | Tall belfry and a clear approach through the square | The repair boundary follows cart traffic. The clock can be read from the inn | A shorter, brighter bell. Shutters and traders answer it at different times |

### A common visual language

- **Materials.** Start with the [surface library](materials.md). Keep grain, joints, roof courses and stitching at human scale. Separate roughness from colour. Wear follows contact, drainage, sun and repair. One replaced board tells a clearer story than uniformly distressed wood.
- **Colour.** Reserve warm hammered brass for a usable control, dark river green for a quiet surface and pale linen for readable text. Keep [Kingfisher blue](screenshots/bellwater-kingfisher.png) recognizable in sun and shade. A town need not match its interface. Warning shapes must survive a grayscale check.
- **People.** All playable characters are human and can practice every skill. Check eyebrows, eyelids, jaw movement and hair against a close silhouette. Cloth folds begin at a seam, a joint or a belt. Have the hand meet a real grip and the foot meet the slope. Check the same pose with a coat, gloves, a cape and empty hands.
- **Light and weather.** Compare the same doorway at dawn, noon, rain and [midnight](screenshots/bellwater-sky.png). Night should preserve a route home. Keep the sky readable above warm windows. Wetness should gather in ruts first. The server sets the shared clock and weather. Local birds and boats need long quiet intervals.
- **Sound.** Give a material a recognizable voice across activities. The bright ring heard while making a fitting can return, softened, when the finished item catches a pulse. Leave space after a cue. Keep the warning legible with sound muted.

## Combat should be readable in the creature

**First playtest.** Approach the [Glimmer moth](screenshots/bellwater-glimmer.png) from an ordinary walk. Select it directly. Stay focused on the wings while choosing a short action, a committed action, a defensive response or magic. Finish the encounter without clicking a text command. An inexperienced player should be able to describe why a hit landed and what to try next.

The field guide is useful for learning and comparing foes. During combat, put small original ability symbols, bindings and recovery at the periphery. Keep a pointer route and keyboard alternatives. Ignore playfield controls when the player is typing, navigating a panel or moving the camera. Never make opening a menu a prerequisite for defending.

| Ability | Body and timing | Confirmation the player can recognize |
| --- | --- | --- |
| Quick | Shift weight, turn the shoulder, make brief contact and settle into a stance that can move again | A small broken arc and a short, dry tap |
| Power | Load the hips early, commit the torso and allow visible follow-through. Its longer recovery is a decision | A broad compressed shape, lower tone and a short material response |
| Ward | Plant both feet and bring the arms inward. Carry the pose through the incoming beat, then release | A split ring closes around a shield mark. A clean block has its own sound and no invented damage |
| Spark | Gather light between hand and focus. Release from the wrist and follow the departing light with the eyes | A fine branching edge. Let Rainchord's first two casts leave distinct marks so the third feels earned |

Maintain the server's [existing recovery and reward rules](../COMBAT_DESIGN.md) while these gestures change. Predict a small input response locally. Let the server decide contact, damage, absorption, cooldowns, eligibility, equipment bonuses, loot and XP. Keep the player's action and the target's reaction synchronized for an observer.

### Hit splashes

Design the marks as impressions left by a struck ferry token. The outer rim breaks differently for a light impact, a heavy impact and magic. The number remains the most legible element. A blocked pulse has a shield silhouette. Incoming harm has an inward edge. Avoid relying on hue alone.

1. Anchor each mark to the affected body and keep it clear of names, speech and health. Cull it behind the camera. Offset simultaneous marks into separate lanes. Clamp text to a readable screen size.
2. Start with a 70 ms opening, roughly 450 ms of stable digits and a 200 ms lift and fade. These are tuning targets. Test a low-motion variant with no camera shake or full-screen flash.
3. Use authoritative impact amounts, including the final blow. Aggregate health differences cannot distinguish a hit followed by healing, a blocked pulse or overkill. If a result is ambiguous, omit the number until a confirmed event is available. Never infer rewards.
4. Give each confirmed effect one presentation per recipient. Joining halfway through, reopening a panel and receiving a duplicate update must not replay an earlier strike or sound. Keep private loot and XP out of public effects.

### Make the next choice interesting

After the first direct-control pass, prototype **Reprise** as an optional timing decision. A precisely timed Ward leaves a short-lived note. A Quick can spend it immediately for a response. Holding it for Spark trades safety for a different payoff. Let the player ignore it and continue normally. Start as a small isolated experiment. Check timing under latency and compare both choices with current Rainchord, Dusk and Cairnweaver effects before changing balance. No story should demand this technique.

Teach each opponent through a different physical warning. The moth folds its wings. The Mireback lowers its silhouette. The Veilfin alternates a swell with a fast return. The Cairnweaver passes light along three shell ridges. A visible change in the creature should teach the timing even if the player never opens the guide.

## Give the player room to notice things

One compact tabbed panel holds bag, gear, skills and quests. Keep the round terrain map, run state and collapsible chat available without opening that panel. Preserve the selected tab, scroll position and focused item as inventories update. A new reward should not open a panel on the player's behalf. Label icons on focus and hover. Keep the field, the hands and the target visible at 1024 × 600 as well as ultrawide.

Make gathering worth watching. A cut has recovery and a small fall of debris. A fishing line settles, waits and takes tension before the rod responds. A faster skill shortens the work window without turning the villager into a sped-up recording. Keep the [server's skill-only timing](../SKILL_PROGRESSION.md) and cancellation behavior.

An optional discovery should have a clue, a person who cares, a place to investigate and a change that remains after the reward. Give players a second way to find a clue tied to rare weather or time. Keep personal discoveries separate from changes the whole village earns. Make a familiar NPC remember what the player did.

## Review a complete moment

Use the same short route after each substantial change. Record the revision, quality preset, resolution, input method, frame-time distribution, what the player noticed and what they missed.

- Walk from the landing through a busy doorway. Look up, rotate past branches, run across a bridge, then turn back. Check stature, intersections, shadows, terrain contact and camera clearance.
- Interrupt a harvest, complete another, switch gear and enter combat. Watch the hands, cloth and feet across every transition. Observe from a second client.
- Try a late Ward, a clean Ward, simultaneous damage and a finishing blow. Repeat with sound off and then with the panel collapsed. Compare both players' views and reconnect during recovery.
- Type a message while holding a movement key. Confirm that no movement or ability fires while editing. Read a friend's name at night. Check chat, quest rewards and hit splashes together.
- Complete a story, restart the server and return. Verify the place and dialogue reflect the outcome, the reward cannot repeat and a fresh character retains the original opportunity.

Publish genuine captures of the tested build. A still image can show scale and readability. Judge the timing of a gesture from motion, the clarity of an encounter from play and the permanence of a choice after a restart.
