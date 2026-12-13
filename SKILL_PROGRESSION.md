# Bellwater • skills and stories

Each character has separate XP totals for each skill. Level 1 starts at
zero. Level `L` begins at `20 × (L − 1)²` XP. The first thresholds are 20,
80 and 180. The provisional cap is level 60. The next threshold is zero
at the cap. Only the first skill benefits are implemented so far.

| Skill | Repeatable practice | XP | Level 2 benefit |
| --- | --- | ---: | --- |
| Woodcutting | Gather alder logs | 10 | Cut one tick faster |
| Mining | Gather russet ore | 10 | Mine one tick faster |
| Fishing | Catch silverfin at the river pool | 10 | Catch one tick faster |
| Foraging | Collect river mint | 10 | Gather one tick faster |
| Crafting | Make an inlay from wood and ore | 20 | Finish one tick faster |
| Harmony | Win a reed sprite duel | 25 | Guard one tick earlier |
| Cooking | Simmer one fish with river mint | 15 | Cook one tick faster |
| Gardening | Tend flax beds using river mint | 15 | Tend one tick faster |
| Weaving | Turn flax into sailcloth | 20 | Weave one tick faster |
| Carpentry | Plane an alder log into a board | 15 | Plane one tick faster |
| Smithing | Turn ore into copper rivets | 15 | Forge one tick faster |
| Engraving | Engrave a brass inlay with the ferry crest | 20 | Engrave one tick faster |
| Boatbuilding | Assemble a skiff with a board, sailcloth and rivets | 30 | Assemble one tick faster |
| Navigation | Carry stew to the eastern landing with a skiff to draw a chart | 20 | Chart one tick faster |
| Restoration | Match the engraved plate to a chart to restore a bell fitting | 25 | Restore one tick faster |

## Gathering times

| Skill | Starting resource at level 1 | New resource at level 2 | Location |
| --- | --- | --- | --- |
| Woodcutting | Alder, 3 s | Willow, 3.75 s | (18,5) |
| Mining | Russet ore, 3.5 s | Tin, 4.25 s | (19,13) |
| Fishing | Silverfin, 4 s | Perch, 4.75 s | (15,4) |
| Foraging | River mint, 2.5 s | Sage, 3.25 s | (17,12) |

Starting resources give 10 XP. Level 2 resources give 25 XP.
Bracken Rise adds four level 3 resources at 80 XP in the relevant
skill. Each gives 45 XP. The times below include the first reduction.

| Skill | Level 3 resource | Location | Duration | Sale price in marks |
| --- | --- | --- | --- | --- |
| Woodcutting | Rowan | (24,4) | 4.25 s | 4 |
| Mining | Sunstone | (30,2), inside Starwell | 4.75 s | 6 |
| Fishing | Dace | (30,13) | 4.75 s | 4 |
| Foraging | Hill heather | (23,12) | 3.75 s | 4 |

After Beneath the Ferry Wake, Lowmere offers four more resources.
Each requires 180 XP in its own skill and gives 70 XP. Harvesting
takes the following time at level 4.

| Skill | Level 4 resource | Location | Duration | Sale price in marks |
| --- | --- | --- | --- | --- |
| Woodcutting | Bog yew | (5,20) | 4.75 s | 8 |
| Mining | Blue shale | (26,20) | 5.25 s | 8 |
| Fishing | Lantern eel | (15,26) | 5.25 s | 8 |
| Foraging | Bog myrtle | (6,26) | 4.25 s | 8 |

Each activity takes one tick less at matching skill levels 2, 6, 10
and every four levels thereafter, down to half its base duration. A
tick is 250 ms. The level 2 column already includes the first reduction.
Only the matching skill affects speed. Neither a badge nor the ferry
changes it. The ferry affects when a depleted site becomes available.
Nella buys all four. Sunstone also requires the fourth story.

## Active encounter skills

Four combat tracks bring the grid to 19. Attack, Strength and
Magic improve quick, power and spark respectively. Defence reduces pulse
damage. At levels 2, 4 and every second level thereafter, the matching
bonus increases by one up to +3 quick, +4 power, +4 spark or 2 protection.
Use each technique successfully to train its skill on a victory.
[Creature rewards and recovery](COMBAT_DESIGN.md#creatures-of-the-crossing)
are separate from the reed sprite’s Harmony practice. A victory over
the Cairnweaver gives 65 XP in each technique’s skill once per fight.
Using Quick five times and blocking three pulses, for example, earns
65 Attack and 65 Defence XP at victory.

## Workshop route

A character may own only one badge. Inlays keep the workshop useful after
the badge is finished.

Press **B** to see **Village activities**. The button for each recipe
shows how many of each input you have and how many you need. Select a
recipe to walk to its work site. Use the badge button to equip or remove
it. Press **Esc** to cancel unfinished work without consuming inputs.

The [trade catalog](server/game/content/trades.json) gives station tiles and
inputs. A skiff stays in the inventory when charting. Each trip consumes
one stew. For a first bell fitting, gather two logs, two ore, two herbs
and a fish. Make a board, rivets, an inlay, a stew and flax. Weave the
flax, engrave the inlay and fit out a skiff. Take the skiff and stew to
the eastern landing, then return with the chart and engraved plate.

For the shared project, make a second board and set of rivets after
building the skiff. Open **B → Ferry bell** to deliver those, the restored
fitting and the reed chime. Any villager can fill an open slot. Once
fitted, a part stays in the ledger across logins and restarts.

## Earning ferry marks

After **A Frame for the Bell**, keep the first log and ore for a badge
or sell them for one mark each. Willow and tin each sell for two. Three
willow, two tin, the log and the ore cover the full 12-mark staff price.
Selling, buying and changing equipment leave every skill unchanged.
Reedglass adds 2 damage to every Spark. Sell 27 willow or three
Bellglass chitin for the 54 marks needed to buy Rainchord instead.
Its first two Sparks add 1 damage each and its third adds 6. The cycle
repeats until the fight ends. Neither staff changes gathering speed.

A completed harvest can also open an [optional event](TECHNICAL_ARCHITECTURE.md#optional-events).
Accepting awards an item, never XP or story credit. You can dismiss it
and continue gathering without a penalty.

## Equipment patterns

Press **G** or open **Gear → Gear crafting**. Each pattern leads to the
same workbench. The menu shows what you still need. Each character
can own one copy of a piece. Click the finished item in the satchel
to wear it and click its Gear slot to take it off.

| Item | Skill and level | Ingredients | XP | Monster encounter effect |
| --- | --- | --- | ---: | --- |
| Reed coat | Weaving 2 | Sailcloth and flax | 25 | Reduce unguarded pulse damage by 1 |
| Tidebrand | Smithing 2 | Two copper rivets, willow and tin | 30 | Add 2 Power damage |
| Toll amulet | Engraving 2 | Ferry crest plate and glimmer dust | 25 | Add 1 Spark damage |
| Fen boots | Crafting 2 | Sailcloth and mire peat | 25 | Start with 2 extra HP |
| Kiln gloves | Crafting 2 | Sailcloth and copper rivets | 25 | Add 1 Quick damage |
| Wake cape | Weaving 3 | Two sailcloth, sage and glimmer dust | 35 | Allow Ward one tick earlier |
| Dusk circlet | Engraving 3 | Ferry crest plate, Veil scale and sunstone | 45 | A successful Ward adds 2 damage to the next Spark |
| Bracken guard | Carpentry 3 | Two rowan logs, hill heather and copper rivets | 45 | Reduce the first unguarded pulse by up to 2 |
| Chime mantle | Weaving 4 | Bellglass chitin, a restored bell fitting and two sailcloth | 60 | Ward with 1 or 2 ticks left to regain up to 2 HP at the pulse |
| Moon pendant | Engraving 2 | Moon glass and a Ferry crest plate | 35 | Add 2 Spark damage |
| Briar boots | Carpentry 2 | Heartwood and sailcloth | 40 | Start with 4 extra HP |
| Pearl gloves | Crafting 3 | Night pearl, sailcloth and copper rivets | 50 | Add 1 Quick and 2 Power damage |
| Starfall cape | Weaving 4 | Star opal, Bellglass chitin and two sailcloth | 65 | Reduce each unguarded pulse by 1, to a minimum of 1 damage |

The final four patterns use [rare materials](README.md#rare-materials-at-the-workbench).
Each takes one rare drop. You can store a piece in the strongbox.
It still counts toward the one-copy limit while in storage.

For the first coat, forage river mint twice and tend the flax beds
twice. Weave one sailcloth. Its 20 XP unlocks the pattern. Use the
remaining flax and sailcloth for a coat to reach 45 Weaving XP.

For the ridge patterns, save the scale from the Veilfin and mine
sunstone behind the gate. Four plates earn 80 Engraving XP and six
boards earn 90 Carpentry XP. Each reaches level 3 from scratch.
You only need one of the plates for the circlet. Keep a second rowan
log and the heather from the fifth story for the guard.

The Chime mantle needs 180 Weaving XP. Nine lengths of sailcloth
reach that mark from zero. Keep two and save the chitin from a
Cairnweaver win. The fitting from **The Ferryman’s Chord** stays in
your satchel after the claim. At the workbench, the mantle takes
13 ticks (3.25 seconds) at level 4. It shares a slot with the Wake cape.

Both staves share the hand slot with Tidebrand. Clear the slot before
equipping another item. Combat bonuses apply only while worn. Neither
changing clothes nor earning equipment opens a completed quest.

## A single journey per character

| Quest | Objectives after acceptance | Permanent award |
| --- | --- | --- |
| A Frame for the Bell (`frame`) | Cut one alder log and mine one ore | 10 XP each in woodcutting, mining and crafting |
| Where the Water Turns (`survey`) | Catch a silverfin and pick river mint | 15 XP each in fishing and foraging |
| An Answer in the Reeds (`echo`) | Win a duel against the reed sprite | 30 Harmony XP and 10 crafting XP |
| A Lantern for the Ridge (`lantern`) | Cut rowan, weave sailcloth and defeat a Glimmer moth | 35 Woodcutting, 25 Weaving and 30 Mining XP plus personal access to Starwell |
| A Thread of Night (`thread`) | Catch dace, gather hill heather and defeat the Veilfin | 45 Fishing, 45 Foraging and 30 Magic XP |
| A Colour for the Crossing (`colours`) | Pick river sage, tend the flax beds twice and weave sailcloth | 15 Foraging, 20 Gardening and 25 Weaving XP plus Kingfisher blue |
| Beneath the Ferry Wake (`soundings`) | Cook stew, build a skiff, chart the eastern shoals and defeat Mireback | 20 Cooking, 35 Boatbuilding and 40 Navigation XP plus personal access to Lowmere |
| The Cold Light Below (`coldlight`) | Cut bog yew, pick bog myrtle, catch a lantern eel and mine blue shale | 70 XP each in Woodcutting, Foraging, Fishing and Mining plus personal access to Bellglass Hollow |
| The Ferryman’s Chord (`overtone`) | Win after spending a three-Ward counter against the Cairnweaver and restore a bell fitting | 40 Attack, 40 Defence and 55 Restoration XP |
| The Long Measure (`measure`) | Plane a board, forge rivets, step on the village bridge and visit the Larkcross tower steps | 25 Carpentry, 25 Smithing and 20 Navigation XP |
| A Knock in the Millrace (`millrace`) | Find the thread after Iven’s colour story, discover the den at night or by catching a perch, then defeat the Racehob | 25 Fishing, 35 Defence and 20 Attack XP |

The first five stories follow one another. Completing the frame also
opens [The Long Measure](README.md#the-long-measure). That survey adds three
offers at [Tamsin’s window](README.md#tamsins-window). Selling what you
made leaves your XP and workshop credit intact. Finishing the river survey
opens [the clothier's side story](README.md#a-colour-for-the-crossing)
and [the skiff journey](README.md#beneath-the-ferry-wake).
Finishing that journey unlocks [The Cold Light Below](README.md#the-cold-light-below).
Claim it to begin [The Ferryman’s Chord](README.md#the-ferrymans-chord).
You can pursue several stories at once. Each successful activity counts
toward every active objective that calls for it. Buying or trading the
item earns no progress. Progress survives logout, including
partly finished objectives. Quest XP is added to practice XP in the same
save as completion. There is no second claim or reset. Repeat the activities
freely without reopening the story. Wearing or buying a dye at (12,4)
grants no XP. You can always wear an unlocked colour again for free.

Press **J** for the journal. After the river survey, accept the third story,
then open **B** to challenge the [reed sprite](COMBAT_DESIGN.md). Guard with
**Space** or the button when it glows gold. A victory and the story award
give 55 Harmony XP together. Later wins give 25 XP each.

Run `go test ./... -run 'Quest|Journal|Skill|Trade|Lantern|Starwell|Bracken|Veilfin|Lowmere|Soundings|ColdLight|Marsh|Hollow|Cairnweaver|Overtone|Measure|EveryStory'` to check the rules.
The [client checks](README.md#art-and-verification) include a separate
workshop run through the first three stories. The ridge test starts
from earned objectives and uses the journal to open the gate.
