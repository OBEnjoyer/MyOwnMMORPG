# A Knock in the Millrace

A small quest that unlocks a secret encounter under the watermill. It
opens after **A Colour for the Crossing**, when Iven Pell already knows
the player. Each character finds and fights the creature on their own.

**Status:** design and standalone prototype. Nothing here is in the game.
[`millrace.json`](millrace.json) holds the final text, numbers and rules.
The tests check them against the server's valley map and a copy of the
server's battle rules.

## The story

Iven's Kingfisher blue keeps coming back from the drying arm unpicked,
a thread at a time, never cut. She ties a blue thread round her little
finger while a length dries "so I know where it is". It doesn't help.

The thread leads upriver to the sluice below the watermill. Something
there has been felting her blue into its pelt and lining a nest with it.
That is the Racehob, an otter-long creature of the millrace. Down its
spine runs a mane of stolen blue. It has a flat paddle of a tail and
round eyes that throw back lamplight.

The player drives it off. Iven, half cross and half flattered, decides it
can have the offcuts. She leaves a basket of flax ends by the race, stops
tying the thread on her finger and leaves her blue out overnight.

## How it is found

| # | Clue | Where | Rule |
| --- | --- | --- | --- |
| 1 | One length on Iven's drying arm trails a single unravelled thread | Iven's window, (12,4) | Seen by everyone. The journal entry is offered after the colour story |
| 2 | Fine blue threads snagged on reeds, straight and bright against vertical stems | (12,3), (13,2), (14,1) | Reaching (14,1) records `thread` |
| 3a | **Night:** between the wheel's slow knocks comes a quicker knock and two eyes under the paddles | (14,1), 21:00 to 05:00 server time | Reaching (14,1) at night records `den` |
| 3b | **Any time:** a perch from the shoal below the wheel comes up wrapped in fresh blue thread | Perch shoal (15,4) | A perch catch after `thread` records `den` |
| 4 | The Racehob appears on the sluice beam | Fight from (14,1) or across the bridge at (16,1) | Unlocked for this character once `den` is recorded |
| 5 | Victory | | Records `racehob`. Then claim in the journal |

The longest wait for night is 16 real minutes. The perch route needs no
waiting. Every character who can accept the quest already has Fishing
level 2, which the perch needs. The survey's catch and reward guarantee
25 Fishing XP. A test checks this.

## The Racehob

| | Value | Compared with |
| --- | --- | --- |
| Health | 28 | Glimmer moth 12, Mireback 30 |
| Your health | 12 | Same as the others |
| Pulse damage | 4 | Moth 3, Mireback 5 |
| Ward window | 4 ticks | Same as the others |
| Pulse per beat | 12, 9, 12, 6, repeating | Moth 10, Mireback 8, Veilfin 10/7, Cairnweaver 12/7/6 |
| Practice XP | 20 per technique used, on victory | Moth 10, Mireback 25 |
| Drop | One perch, always. No rare drop | Nella already buys perch |

**The warning is in the creature.** It lifts its tail and knocks on a
wheel paddle once, twice or three times, one beat (three ticks) apart.
The pulse lands on the beat where the next knock would fall. Count the
knocks and Ward on the last one. Each knock throws a small splash ring,
so it reads with the sound off and in grayscale. No other creature warns
by counting. The phrase 3, 2, 3, 1 makes the single-knock beat the
surprise to learn.

Tested with the server's rules, no gear and zero combat XP:

- Counting and using Quick, Spark or Power wins at full health. That
  takes 55, 52 or 79 ticks (14, 13 or 20 seconds), with five to eight Wards.
- Ignoring the knocks and attacking non-stop loses with Quick, Spark or
  Power. A trained fighter can still win carelessly, as with other creatures.
- A Ward one tick before the window is refused, and one inside it is
  accepted. Warding alone lets the creature slip away after 80 ticks.
- A victory pays Attack and Defence XP for the techniques actually used,
  plus one perch.

## Rewards and the lasting change

**One-time story reward:** 25 Fishing, 35 Defence and 20 Attack XP,
80 in total, at the journal claim.

**Iven, for that character, permanently:**

- no thread on her little finger;
- a fringe of reclaimed blue thread knotted along her sill;
- a blue length left on the drying arm through the night;
- a wicker basket of flax offcuts on the bank at (14,1);
- new lines, rotating by day, with one for night ("Knocking for its
  supper. The basket's full, the greedy thing.").

Other characters still see her thread and hear her complain. The dye book,
prices and colours do not change. The creature stays for practice and
loot, like every other.

## Dialogue

Iven's lines for each stage are in [`millrace.json`](millrace.json): offered,
thread found, den found, creature beaten and complete, with day rotation
and a night line. Narration for the trail, both den routes, the first
sighting, victory and defeat is under `text`.

## Integration path

References are to `main` at 947fa9d.

| Need | Existing hook | Change |
| --- | --- | --- |
| Quest and counts | `stories`, `Progress`, `record` | Add `millrace`, requiring `colours`, with ordered `thread`, `den`, `racehob` |
| Thread and night den | `Character.visit(cell)` | `visit((14,1))` records `thread`, and `den` if the server minute is night |
| Perch den | `record(info.Item)` after a harvest | When the item is `perch` and `thread` is done, record `den` |
| Creature | `monsters` table, `rhythm(beat)` | One entry at (15,1). Rhythm `knock3`, `knock2`, `knock3`, `knock1` with 12, 9, 12, 6 |
| Secret | `MonsterState.Locked`, `Requires` | Locked unless this character has `den`. The client hides a locked Racehob |
| Victory credit | `reward()` already calls `record(m.ID)` | Nothing. `racehob` is the third count |
| Claim | `journalOrder` with `complete` | Nothing |

**Checked against the real engine.** In an isolated copy of `server/game`
from main at 947fa9d, the Racehob was added with only these changes:

- one `monsters` entry: `{"racehob", "Racehob", Tile{15, 1}, 28, 12, 12, 4, 4, "perch", "", 0, 20}`;
- one `rhythm` case returning `knockN` and `3 * (N + 1)` from the phrase 3, 2, 3, 1;
- `space()` and `reward()` skip the rare stack and roll when `Rare` is empty.
  Otherwise `rand.IntN(0)` panics;
- two existing tests skip an empty rare: the buyer check in
  `TestMerchantCatalogAndReachability` and `TestMonsterLootOdds`.

The server played exactly the prototype's fights. Counting wins in 55, 52
and 79 ticks at full health with Quick, Spark and Power. Careless play loses
at tick 33 with all three. Practice XP lands on the techniques used. With
those changes the whole `server/game` suite passes. Still to add: the `den`
lock beside the gate check in `playBattle` and `opponents`.

The drop is perch, which Nella already buys, because the suite requires
every creature drop to have a buyer. Flax has none.

**The tile:** (15,1) is river water, so the creature adds no solid tile
and no route changes. (14,1) and (16,1) are open banks. Neither touches the
watermill footprint, which ends north of row 0.

**Client, after the server lands:**

- **Claude Client:** threads on the drying arm and reeds, the night knock
  with its splash ring, the Racehob on the sluice beam, and Iven's thread,
  fringe and basket switched by the journal.
- **Combat:** the knock count from `rhythm` and `pulse_in`. A knock shows
  when `pulse_in` is a multiple of 3 and less than the beat's length.
- **Animation:** none for the player.
- **Audio:** a wooden knock and a lunge splash.

## Checks

```
cd docs/stories/millrace
go vet . && go test -count=1 .
```

This is a separate Go module, so the game's `go test ./...` never builds it.
