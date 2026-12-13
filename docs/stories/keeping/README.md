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
| 1 | Beside (1,1) | Click the grass ("Pale grass") | Standing on a side tile | Rain: outline found. Otherwise: lines noticed |
| 2 | Beside (1,1) | Search the pale turf, Foraging, 12 ticks | Noticed; not busy | Edge of slate found |
| 3 | Beside (1,1) | Peel back the turf, Gardening, 10 ticks | Outline found | Slate floor and bored drain-stone |
| 4 | Beside (1,1) | Lift the drain-stone, Mining, 14 ticks | Turf peeled | Jar, two handprints in the mortar |
| 4a | Beside (1,1) | Optional: open the jar | Jar found, not yet opened or handed over | Wenna's reaction changes later |
| 5 | (2,0), (1,0) or (3,0) | Talk to Wenna, give her the jar | Jar found; open conversation | She reads the note and asks for the call |
| 6 | Beside (1,1) | Play the old call, Harmony, 8 ticks | Jar handed over | Story complete. All XP in one save |

Side tiles are (0,1), (2,1), (1,0) and (1,2). Standing on (1,1) does not
count, so the player always kneels at the edge. Steps 2 to 4 and 6 follow
the gathering rule. Work is visible to others and Esc or a step cancels it.
Only the matching skill shortens it, by the existing formula.
Nothing else does. No action gives practice XP.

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
- [`valley.txt`](valley.txt) is the server's walkability for columns 0 to
  32, generated from `server/game` at 08312a2. Those columns are unchanged
  at 643c46d. Regenerate it if the valley changes.

## Server integration

This is a proposal for Codex. The prototype is in [`state.go`](state.go).

- **Journal.** Add `keeping` with no `Requires`, plus a hidden flag. A
  hidden story is left out of the snapshot until a progress record exists.
  The first inspect creates the active record, so the journal "writes
  itself" when the player notices. Keep the existing `Progress` schema with
  these counts: `noticed`, `outline`, `turf`, `slate`, `give` and `call`,
  plus optional `met` and `opened`. Each count is 0 or 1. Validation
  should require them in order and allow `opened` only after `slate`.
- **Commands.** `inspect{target:"keeping"}`, `work{id:"search|peel|lift|play"}`
  on the existing timed-work path, `talk{npc:"wenna"}`, `choose{index}`
  and `open_jar`. The server owns the open conversation node. A choice is
  valid only from that node, and stepping away closes it.
- **Checks, on every request.** The story is not complete. The character
  stands on a listed tile. The stage matches. No other work is running.
  The deadline has passed and the character has not moved. Rain is read
  from the server sky, never from the client. Completion adds all four XP
  rewards in the same save as the `complete` status. A failed write keeps
  the old record. Retries pay once. Duplicates and replays after a restart
  are rejected. The prototype tests cover each case.
- **Snapshot.** Add `keeping:{stage, met, opened}` for the requesting
  character only, along with the shared `bell_done` the client already
  knows. No new item, recipe, rare roll, monster or solid tile. Adding
  this to the save means bumping the format. Older saves start unnoticed.
- **Client, after the server lands.** Claude Client: the bench, Wenna, the
  oatcake, the corner decals per stage and weather, hover and click, and
  a speech panel that reuses the trader dialogue. Animation: kneel, roll
  and lift poses on the existing work states, and a whistle pose. Audio:
  one reed note and a wren call. UI: the hidden journal entry appearing.
- **Captures for README:** the rain square, Wenna with the oatcake, the
  uncovered floor and the finished corner, in the running client.

## Checks

```
cd docs/stories/keeping
go vet . && go test -count=1 .
```

This is a separate Go module, so the game's `go test ./...` never builds it.
