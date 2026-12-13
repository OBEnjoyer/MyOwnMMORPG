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

A tick is 250 ms. The bellmaker's badge grants another tick of gathering
speed. A character may own only one badge. Inlays keep the workshop useful
after the badge is finished.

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

These are server rules. The journal, additional activity controls and
encounter interface are being integrated. Run
`go test ./... -run 'Quest|Journal|Skill'` to check the progression rules.
