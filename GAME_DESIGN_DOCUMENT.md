# Bellwater

An original, classless human sandbox MMORPG. Everyone starts human and
can train every discipline. There are no special classes. Black Desert
Online informs the fidelity target for natural anatomy, materials and
animation. Old School RuneScape informs independent skills and practical
interface organization. Design all layouts, high-resolution sprites and
icons, characters, lore, sounds and models for this world.

The [design bible](docs/design-bible.md) connects visual detail to play.
At the ferry, a strip of cloth on a worn rope can point toward the
dyer's work. In a fight, wing movement should tell the player when to
react. The [ferry concept](docs/art-direction/first-crossing.md)
illustrates this direction. It is separate from the game assets and
the runtime evidence in the [README](README.md).

At dawn the river carries a sound the village has almost forgotten. The
ferry bell has fallen silent, but a reed sprite still answers its call.
Learn a trade, meet the people who depend on the crossing, and decide how
to help restore it. The bridge remains open to every visitor.

Use the [world playtest checklist](docs/world-experience.md) to evaluate
the first minute, travel, weather, social features and lasting progress.

## Visual direction

Build an original, richly detailed, realistic 3D world. Use the [licensed
material library](docs/materials.md) at consistent world scale. Inspect
grain, roughness, seams, wet banks and shallow water from the play camera.
Use natural human proportions, layered garments and expressive full-body
motion with planted feet, weight shifts, reaches and believable recovery.
Trees, river plants, water, villagers and working machinery should move
with purpose. Maintain legible silhouettes and clear interaction feedback.
Publish only real captures of the running build. Track licenses and sources.

## Persistent progression

The first priority is interruptible work. Show the resource, current
action, requirement, progress and XP. Give cutting, mining, fishing,
foraging and production distinct full-body motions. Each gather takes
time. Its duration depends only on the activity and matching skill level.
Gear, other skills and village perks cannot speed it up. A higher tier
requires the matching level and returns a different material and more XP.

Practice earns XP in the skill used. Each skill has its own level, effects
and saved XP. Specific quests award named skill XP once. The first six
tracks are woodcutting, mining, crafting, harmony, fishing and foraging.
Nine connected trades lead from materials to a survey skiff and restored
bell fittings. Every server track has a repeatable activity and a level
benefit. Village activities show the costs and XP of each work order.

Every quest belongs to one character. Locked entries explain their
prerequisite. Available entries can be accepted once. Active entries show
objective progress. Completion is permanent and includes the reward in
the same server transaction. There are no repeatable quests or separate
reward claims. Preserve completed IDs through migrations and reconnects.

The [first stories](SKILL_PROGRESSION.md) cover gathering supplies for the
workshop, surveying the riverbank and earning the sprite's trust.
The fourth story takes the east road to Bracken Rise. A lantern of
rowan, sailcloth and moth light reveals a way through the ridge.
Starwell opens permanently for the character who finished the story.
The gate leaves the village, ferry and main road open to everyone.
The fifth story, A Thread of Night, brings the hill pond and heather
meadow into the same journey as the Veilfin over the Starwell mosaic.
Its changing rhythm rewards attention and leaves time for a Ward.

The river survey also opens **A Colour for the Crossing**. Iven Pell
is weaving new coats for the ferrymakers. Gather river sage, tend two
beds of flax and weave sailcloth to learn Kingfisher blue. The character
keeps that colour for life. Other colours cost ferry marks once.
Choose a colour at [Iven’s window](README.md#a-colour-for-the-crossing).
The coat and mantle underneath equipped clothing take the new colour.
Other villagers see what you wear. Changing colours has no effect on
gathering, combat or skill levels.

Another survey branch, [Beneath the Ferry Wake](README.md#beneath-the-ferry-wake),
leads from the cookpot and the skiff yard to Mireback. A warm sounding
line hints at water entering the river from below. The player keeps the
skiff and can chart the shoals again for Navigation practice. The story
reward opens [Lowmere](README.md#the-pass-to-lowmere) permanently. Two
characters can stand together in front of the southern pass and see
different gates. A character who has finished the story can walk down
to the second bridge even if the skiff is in storage. The road splits
west toward the marsh and east toward the hills. Sailing remains planned.

In [The Cold Light Below](README.md#the-cold-light-below), lantern eels
disappear beneath blue shale. Follow their trail across both banks.
Each of the four harvests needs level 4 in its own skill. With the story
award, a player starting at the threshold can reach level 5 in all four
skills. Only a successful harvest while the story is active counts.
Claiming the reward opens [Bellglass Hollow](README.md#bellglass-hollow).
A previous completion also grants admission. The Cairnweaver's warning
speeds up twice, then returns to a long toll. Players who follow the
rhythm with three successful Wards can counter with Quick. Victories
remain repeatable for skill practice and loot. Buying chitin or a Star
opal from another villager grants no admission or story credit.

In [The Ferryman’s Chord](README.md#the-ferrymans-chord), the ferry
keeper asks how to tune a bell to the notes below the marsh. The player
wins with a charged Quick and restores a fitting. They keep their work
and earn Attack, Defence and Restoration XP once. These two tasks can
be done in either order.

A quest can teach an activity without restricting future practice. Create original settings,
characters, dialogue and rules. Document all licensed inputs. Other games
inform broad progression principles only.

## A bell for the whole village

At the west end of the bridge, neighbors can fit an alder board, copper
rivets, a restored bell fitting and a reed chime. A single character can
bring everything or neighbors can split the work. Each slot records who
made the delivery. The bell shortens the wait for new resources from
eight to six seconds for every character. It never restricts the crossing,
and the personal stories remain available to players who arrive later.

## Beyond the first crossing

The [Glimmer moth and Mireback](COMBAT_DESIGN.md#creatures-of-the-crossing)
use readable cues and timed responses.
Train Attack, Strength, Defence and Magic alongside existing Harmony.
The badge reduces damage. Nella Vey trades gathered items and monster
loot for ferry marks. Her Reedglass staff costs 12 marks and strengthens
every Spark. The 54-mark Rainchord builds to a stronger third cast.
Players can earn either by selling gathered goods or creature drops.
Every monster has an original silhouette,
behavior, common rewards and explicit server-rolled rare odds. Weak
creatures have extremely low chances. Stronger ones offer better odds.
At the workbench, make a Tidebrand, Reed coat, Toll amulet, Fen boots,
Kiln gloves and Wake cape. Their effects combine across slots. Starwell
adds a reason to return after the lantern story. Pair a Veil scale and
sunstone with a Ferry crest plate to make a Dusk circlet, or bind two
rowan logs with hill heather and rivets for a Bracken guard.
In Bellglass Hollow, keep the Cairnweaver’s chitin for the Chime
mantle. It rewards waiting until the last half second to Ward.
Choose the Wake cape for a longer window or the mantle for a chance
to recover health. Nine patterns use gathered materials, crafted
goods or guaranteed drops. Four [optional pieces](README.md#rare-materials-at-the-workbench)
give players a reason to keep rare finds. All story paths stay open
without these drops. The Starfall cape offers a third choice in the
same slot, reducing the damage from each missed pulse.
The cottage west of Nella keeps a personal strongbox. A villager can
leave ferry marks, supplies and spare gear there between trips. The
strongbox never draws from a worn slot. A banked item still belongs
to the same character and counts toward one-copy limits.

Two neighbouring villagers can agree on a direct exchange. Each
offers one stack from a satchel. Both can inspect the exact items
and quantities and back out before settlement. Every revision
requires both villagers to confirm again. Equipment stays personal.
An exchange gives neither quest credit nor practice XP.

Give other towns distinct wares and magic staves.

Larkcross extends the road through Bracken Rise. A first-day traveller
can walk from the village square to the bell tower without completing
a story. The tower faces the east road. The two main streets stay open
to runners. The ridge wall still protects the northern secret and
the road offers no shortcut to the Hollow.

[The Long Measure](README.md#the-long-measure) starts after the bell
frame. Linn needs a board and rivets for a survey of the road between
the bridge and the tower. The traveller keeps both pieces. The survey
rewards three skills once and leaves the river stories available.

[Tamsin Rill](README.md#tamsins-window) buys finished goods in the
Larkcross counting house. Her first three offers give new makers a
reason to walk east. Completing the survey opens three more orders
for that character. The player can keep a fitting for the ferry or
sell it for marks. Sales can repeat and grant no skill or story credit.

Connect biomes and cities with roads, NPC shops and places to change
clothes. Permanent quest completions can open dungeons and secret areas.
Keep early training available regardless of other players’ progress.
Measure frame times and memory before expanding the landscape, and offer
scalable visual settings for less powerful PCs.

## Optional discoveries

[Where the Rain Stands](docs/stories/keeping/README.md) starts with a
change in the grass near the well. A visitor can also find it in dry
weather. That story is still a prototype.

[A Knock in the Millrace](README.md#a-knock-in-the-millrace) follows
Iven’s colour story in the playable journal. A loose thread leads to
the sluice. Night visitors can discover the den on arrival. Other
players can catch a perch after finding the thread. The Racehob’s
paddle sets the pace for the fight. On completion the blue cloth is
mended and a basket remains on the bank for that character.

## Scope

### Opening the game

The local title pairs the village with *The Crossing at Dawn*, an original
instrumental theme. In the planned account build, offer **Create account** and **Log in**
each launch, with a one-entry selector for **Bellwater 1**. Never remember
passwords or sign anyone in automatically. New accounts start at the green
with an empty journal. A returning player keeps every earned item, level,
quest and unlock on the server. Offer a short, skippable guide to the
interface, quests, gathering XP, encounter XP and selling loot.

### Finding your way

Walk by clicking, using WASD or pressing the arrow keys. Switch to a run
with the button beside the round terrain minimap.
Keep paths clear even when the camera passes behind a lamp or a roof.
Buildings should stand well above human height. Include porch steps,
crates, barrels and other solid scenery in shared collision data. Walk
every road and bridge in tests. Fix clipping and misaligned props at
their source. Train natural starts, turns, stops and changes of pace in
the animation system. Give each piece of fantasy gear its own handling.

### A shared horizon

All players should see the same weather and time. Follow the sun through
dawn and sunset. Let the camera look up into star fields and distant
galaxies at night. Let birds cross the sky, fish breach and boats pass
in the distance at irregular intervals. Expand the playable landscape
beyond the village with connected, navigable regions.

### Company on the road

Local chat follows nearby characters. Global chat reaches the world.
Both collapse out of the way. Overhead speech fades smoothly. Let players
add and remove friends, with green names in the scene and on the minimap.
Occasional optional events offer randomized server rewards and an obvious
dismiss action. Declining one must never block progress. Loot traders
give repeated excursions a purpose.

### Current limits

Keep the prototype local. Names identify save slots on a trusted computer.
Identity security must precede any external access or sensitive account data.
