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

A tick is 250 ms. A character may own only one badge. Inlays keep the
workshop useful after the badge is finished. The current build still has
a badge speed bonus. DEV-013 removes it so only the level of the skill
being trained can reduce gathering time.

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

## A single journey per character

| Quest | Objectives after acceptance | Permanent award |
| --- | --- | --- |
| A Frame for the Bell (`frame`) | Cut one alder log and mine one ore | 10 XP each in woodcutting, mining and crafting |
| Where the Water Turns (`survey`) | Catch a silverfin and pick river mint | 15 XP each in fishing and foraging |
| An Answer in the Reeds (`echo`) | Win a duel against the reed sprite | 30 Harmony XP and 10 crafting XP |

Finish each story to unlock the next. Progress survives logout, including
partly finished objectives. Quest XP is added to practice XP in the same
save as completion. There is no second claim or reset. Repeat the activities
freely without reopening the story.

Press **J** for the journal. After the river survey, accept the third story,
then open **B** to challenge the [reed sprite](COMBAT_DESIGN.md). Guard with
**Space** or the button when it glows gold. A victory and the story award
give 55 Harmony XP together. Later wins give 25 XP each.

Run `go test ./... -run 'Quest|Journal|Skill|Trade'` to check the rules.
The [client checks](README.md#art-and-verification) include a separate
workshop run through all three stories.
