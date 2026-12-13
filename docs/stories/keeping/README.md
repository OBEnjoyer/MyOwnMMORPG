# Where the Rain Stands

An optional discovery for any character, from their first minute in
Bellwater. No map marker, journal entry or quest giver points to it.
The journal entry appears only after the player notices something.

**Status:** design and standalone prototype. Nothing here is in the game.
[`keeping.json`](keeping.json) holds the final text and rules. The tests
in this folder check them against the server's valley map.

## The story

Wenna Hale sits on a plank bench against the west square house, just
north of the grid. She faces the empty grass corner, not the square.
Beside her on a folded blue cloth is an oatcake that nobody eats.

It is for her sister. Bryony left on the last ferry before the bell
cracked, sixty-one years ago, and promised to be back for the harvest.
As girls they sat out storms in an old byre whose slate floor filled
like a basin when it rained. The walls came down for the new houses
and the floor was turfed over. Wenna can no longer see where it was.

Before Bryony left, the two buried a wax-sealed jar under the drain-stone
in that floor. It holds a reed whistle, blue thread, cornflower seed and
a note: when the bell rings again, play the whistle from the old floor.

The player finds the floor, brings Wenna the jar and plays the call
Wenna no longer has the breath for. A wren answers from the reeds.
Wenna gets up from the bench for the first time, sets the stone back
as a seat and sows the cornflowers round the floor.

## How players find it

There are three ways to notice it, and any of them is enough.

1. **Rain, a shared condition.** When the server forecast is rain, every
   player sees the same thing: water standing in a sharp square on the
   grass at (1,1) while the rest soaks away. The buried slate stops it
   draining. Inspecting the square in rain reveals the outline at once.
2. **The parch lines, the fair alternative.** In clear, cloudy or misty
   weather the turf over the slate is a shade paler, in straight lines.
   This is the real way buried stone shows in dry grass. Inspecting it
   offers a timed Foraging search. That takes 3 seconds at level 1, so
   nobody has to wait for rain. Under the current forecast the longest
   gap between rain spells is 21 real minutes.
3. **The oatcake, a personal detail.** Anyone passing within three tiles
   hears Wenna talk to the empty space beside her ("Late again, Bry.").
   Asking about the oatcake leads to the byre, the rain and the corner.

Neither weather nor talking to Wenna is required. Every route gives
exactly the same reward. A test checks this in all four weathers.

## The scene, step by step

| # | Where | Interaction | Server check | Result |
| --- | --- | --- | --- | --- |
| # | Where | Interaction | Server check | Journal count |
| --- | --- | --- | --- | --- |
| 1 | (1,1) | Click the grass ("Pale grass"). The player walks onto it | Step ends on the tile | `noticed`; in rain also `outline` |
| 2 | (1,1) | Search the pale turf, Foraging, 12 ticks | `noticed`; not busy | `outline` |
| 3 | (1,1) | Peel back the turf, Gardening, 10 ticks | `outline` | `turf` |
| 4 | (1,1) | Lift the drain-stone, Mining, 14 ticks | `turf` | `slate` |
| 4a | (1,1) | Optional: open the jar | `slate`, not yet handed over | `opened` |
| 5 | (2,0), (1,0) or (3,0) | Talk to Wenna, give her the jar | `slate`; open conversation | `give` (and `met` on first talk) |
| 6 | (1,1) | Play the old call, Harmony, 8 ticks | `give` | `call` |
| 7 | Journal | Claim, as with every story | All six counts | `complete` and all XP in one save |

The player works kneeling on the corner tile, like a recipe station.
Steps 2 to 4 and 6 follow the gathering rule. Work is visible to others
and Esc or a step cancels it. Only the matching skill shortens it, by the
existing formula. Nothing else does. No action gives practice XP.
Talking to Wenna first also writes `noticed`: she points to the corner.

**One-time reward on completion:** 15 Foraging, 30 Gardening, 20 Mining
and 35 Harmony XP, 100 in total. That sits between the survey and the
lantern story. The reward needs no rare roll, item or other story.

**Permanent change for that character:** the corner stays uncovered. They
see a slate floor with two small handprints, cornflowers round its edge
and the drain-stone on end as a seat. In rain, water still stands on it.
Wenna's oatcake is gone from the bench. Her return lines change for good.
Other characters still see plain turf and can make the discovery themselves.

## Dialogue and barks

All lines are final and live in [`keeping.json`](keeping.json):

- `dialogue`: the first meeting, the oatcake, the byre, the two jar scenes
  (met or a stranger with the jar) and her answer to the call.
- The jar scene changes with the player's choice (sealed or opened) and
  with the shared ferry bell project. If the village has finished the
  bell, Wenna realises she heard it ring and took it for noise. If not,
  she refuses to wait for it any longer. Neither gates anything.
- `barks`: two ambient lines for strangers, then at least two return
  lines for each stage, plus a rain line. After completion there are three
  lines that rotate by game day, one for rain and one for a rung bell.
  Strangers never hear progress hints.
- `corner`: the hover label and the dry and rain descriptions at each
  stage. `results`: the text when each piece of work finishes.

## World dressing

- **Wenna**: seated on a plank bench at world (2.0, -1.3), off the grid,
  against the south wall of the SquareWest house, west of its door. She
  faces south-west to the corner. A grey wool shawl over a madder dress
  and a rush hat on the bench. Idle gestures: brushing crumbs off the
  cloth, a long look at the corner, a glance up when cloud thickens.
  Hover reads "Old woman on the bench" until she is met, then "Wenna Hale".
- **Oatcake**: on a folded blue cloth beside her, for every character
  who has not completed the story.
- **Corner (1,1), before discovery**: in clear, cloudy and mist, a 1.7 m
  square outline of paler grass, 6 cm wide. In rain, a flat square of
  standing water with ripple rings, edges sharp against wet turf.
- **After the turf**: the turf is rolled to the north edge. Grey slate lies
  flush with the ground, with a bored drain-stone in the south-east corner.
- **After the lift**: the stone is set aside. A brown jar with a thumbprint
  in the wax stands in the drain, with two handprints in the mortar.
- **Complete**: the stone stands on end as a low seat. Blue cornflowers
  grow round the floor. Rain still pools in the square.
- **The call**: one reed note bending upward at the end. A wren rises from
  the reeds near (14,9) and sings. Wenna's answer comes from the bench.

All of it is personal except Wenna, the bench and the rain or parch
effect, which everyone sees. Nothing adds a solid tile. The bench sits
north of row 0, between the house front and the grid, like the well and
stalls. Clicking the corner targets a 1 m pick area over (1,1).

## Where it sits

- The corner (1,1) and the side tiles are open ground at 08312a2 and at
  643c46d. They are 15 to 17 steps from spawn, about four seconds at a walk, and need no gate.
- It is clear of the ferry bridge step in The Long Measure (15,8), the
  Larkcross tower (41,11), Tamsin Rill's window (47,10 and 47,11), Nella,
  Iven, the strongbox, the workshop, the landing and the reed sprite. It is
  far from Larkcross, the tower story, both traders and the rare recipes.
- [`valley.txt`](../valley.txt) is the server's walkability for columns 0 to
  32, generated from `server/game` at 08312a2. Those columns are unchanged
  at 643c46d. Regenerate it if the valley changes.

## Integration path

This is a proposal for Codex. The prototype in [`state.go`](state.go)
stores exactly what the server's journal stores, so a passing fixture
means the save schema is already enough. References are to `main` at 947fa9d.

### Hooks that already exist

| Need | Existing hook on main | Use |
| --- | --- | --- |
| Per-character state | `Journal`, `Progress{Status, Counts}` in `server/game/journal.go` | Six ordered counts and two optional flags. No new save field |
| Record an event | `Character.record(event)` | Every count above. Counts only on active stories, never twice |
| Step onto a tile | `Character.visit(cell)`, called for every cell of a stride in `world.go` | Step 1. The Long Measure uses it for (15,8) and (41,11) |
| Weather | `skyAt(now, tick).Weather` | Rain check in step 1. Never from the client |
| Shared bell | `state.project.complete` from `Save.project()` | Choice of jar line only. Gates nothing |
| Timed work on a tile | recipe-style `c.Tile == r.Tile`, `plan.duration`, interruption on move | Steps 2, 3, 4 and 6 |
| Completion | `journalOrder` with `complete` | Step 7, unchanged: all counts, then status and XP in one save |
| Journal display | `Journal.snapshot()` | Stage, objective labels and progress, read by the client |
| Skills | foraging, gardening, mining, harmony, all existing | No new skill is needed |

### The smallest server change

1. **A hidden flag on `Quest`.** `snapshot()` leaves a hidden story out
   until it has a record. `journalOrder` refuses `accept` for it, because
   noticing is the only way in. Small and reusable.
2. **Ordered objectives.** `record` and `validate` require each count of
   an ordered story to follow the previous one. The six events are new
   names, so no other story can count them.
3. **`visit((1,1))`.** If the story is hidden, create the active record
   with `noticed`. If it is raining and `noticed` is done, add `outline`.
   This needs the sky at the call site, a one-argument change.
4. **Story work.** A table of four entries with id, story, required count,
   recorded count, skill, steps and tile, run by the gathering timer. It
   records the count and gives nothing else: no item, no practice XP.
5. **Wenna.** `talk{npc:"wenna"}` from (2,0), (1,0) or (3,0) records `met`
   (and `noticed` if missing). `give{npc:"wenna"}` records `give` after
   `slate`. Two narrow commands. Dialogue is chosen on the client from
   the journal counts and the shared bell.

Nothing else changes: no item, recipe, rare roll, monster, solid tile,
snapshot field or save format. The story id and its counts are new, so
older saves load with no record and the story is still hidden.

### Simplifications, in the order to drop them if time is short

- **Drop the flags.** With `integration.flags` set to false, `met` and
  `opened` are never stored. Wenna gives hints to anyone with a record
  and always uses the "Where did you get that?" jar scene. Opening the
  jar is not offered. `TestPlaysWithoutOptionalFlags` covers this mode.
- **Make the talk client-side.** Step 5 can become `give` only. The
  oatcake and byre scene then works as speech without a server record.
  Only the rain and parch routes open the journal.
- **Keep the claim.** The call does not complete the story by itself.
  The existing journal claim does, so no new completion code is needed.
  Wenna's "played" lines show when the player talks to her after the call.

### What the server must check

The story is not complete. The character stands on the listed tile. The
previous count is recorded. No other work is running. The deadline has
passed and the character has not moved. Rain comes from the server sky.
Completion adds all four rewards in the same save as the status. A failed
write leaves both the save and the live state as they were. A retry pays
once. Duplicates and replays after a restart are refused.

### What the fixture proves

[`village.go`](village.go) is a small stand-in for the hub: a durable save,
live connections and a commit that can fail. The tests cover:

- two villagers on the same tile sending every request in the same tick,
  with one reward each and a refused second claim;
- an observer whose record and corner stay untouched;
- a disconnect during the lift, which loses only the unfinished work;
- a failed write at every durable step, in rain and in dry weather, then
  a retry with exactly one payment;
- restoring a backup from before and after the claim, which rewinds the
  status and the reward together and allows exactly one new claim;
- a save from before the story, which loads hidden and still plays;
- 30,000 random requests from three villagers over 20 seeds, with failing
  writes, weather and bell changes, disconnects, restarts and restored
  backups. Every saved record is checked after every request: it is
  valid and holds the rewards exactly when complete. 27 claims succeed.

### Client, after the server lands

- **Claude Client:** the bench, Wenna, the oatcake, the corner decals per
  stage and weather, hover and click, and speech that reuses the trader panel.
- **Animation:** kneel, roll and lift on the existing work states, and a
  whistle pose.
- **Audio:** one reed note and a wren call.
- **UI:** the hidden journal entry appearing.
- **Captures for README:** the rain square, Wenna with the oatcake, the
  uncovered floor and the finished corner, in the running client.

## Checks

```
cd docs/stories/keeping
go vet . && go test -count=1 .
```

This is a separate Go module, so the game's `go test ./...` never builds it.
