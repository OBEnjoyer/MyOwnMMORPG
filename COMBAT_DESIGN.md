# The reed sprite

In Bellwater, a sprite imitates the old ferry bell.
It invites one visitor at a time to hold a tune against its pulses.
The server handles timing and outcomes. Press **B** to issue a challenge.
The sprite [glows gold](docs/screenshots/bellwater-sprite.png) during its
guard window. Click **Guard now** or press **Space** once per pulse.

## Rules

The sprite hovers over open ground at (13,10). A challenge walks the player
to a cardinal neighbor. The first player to engage claims the encounter.
Walking away, stopping or disconnecting releases it without a reward.

| Event | Server outcome |
| --- | --- |
| Start | Sprite has 8 HP, player has 6 HP |
| Every 4 ticks | Player strikes for 1, or 2 with a bellmaker's badge |
| Every 8 ticks | Sprite pulses for 2 unless guarded. A decisive player strike resolves first |
| Final 4 ticks before a pulse, 5 at Harmony level 2 | Guard becomes available for that pulse only |
| Player wins | One chime, 25 Harmony XP and a shared 12-second rest |
| Sprite wins | Return to the square at (10,8) with all belongings |

Without the badge, one timed guard is sufficient to win in eight seconds.
With the badge, an uninterrupted encounter takes four seconds. A defeat
resets the encounter. This tests an alternate route to a first win while
giving crafting a use. The [catalog](server/game/content/bellwater.json)
holds the values. The creature stays in place for this encounter.

## Network and persistence

Send `{"type":"challenge","id":"reed"}` and `{"type":"guard"}`. A snapshot's
`encounter` includes the sprite definition and `phase` (ready, duel or rest),
`opponent`, `hp`, `player_hp`, `pulse_in` in ticks, `guarding` and `rest_ms`.
The active player's action is `duel`. The winner sees `inventory.chime`
and `xp.harmony`. A save transaction records the chime, XP and rest timer.
Mid-duel health is transient. A restart cancels an unfinished encounter.

Run `go test ./... -run 'Sprite|Guard|Encounter'`. The suite covers invalid
timing, range, gear, two claimants, spectator input, defeat, disconnection,
save failure, a forged damage field, victory and reloading a resting sprite.

## Creatures of the crossing

The first playfield combat pass focuses on the Glimmer moth. Read the
wing flare, choose a technique and watch the response at the target.
The [playfield controls](README.md#creatures-of-the-crossing) let a player
keep the pointer on the opponent. The illustrated keys show recovery.
Only [confirmed impacts](TECHNICAL_ARCHITECTURE.md#confirmed-impacts)
can show damage, a successful block, a heal or the finishing blow.

The [warning](client/scripts/combat/tell_overlay.gd) reads `pulse_in`
and `guard_steps` from the creature. It appears two ticks before the
Ward window. The countdown follows the server and honours the Wake
cape. A shield appears when the server confirms the guard. After the
pulse, the timing strip distinguishes a clean block, healing and a
miss. The local character can still be recovering when a pulse lands.

When the move is visible in the same snapshot, damage numbers wait
for contact. Quick takes 0.15 seconds, Power 0.40 and Spark 0.34.
Two impacts on the same tick keep their original order. Sound signals
still fire on receipt. The previous turn's notes, charge and chain
can add a small mark to a hit. The server supplies the actual amount.

The fighter recoils or braces when the corresponding number appears.
If the fighter leaves before that moment, the client discards the
delayed reaction. A new character view with the same name does not
inherit the hit. On victory the fighter holds the final strike, lowers
their arms and looks towards the fallen creature. Walking away cuts
that movement short.

### Playfield and sound checks

The [motion tracks](client/scripts/world/combat_motion.gd) give Quick
half a second, Power 1.25 seconds and Spark 0.75 seconds to return to
stance. Ward braces in 0.09 seconds and lowers over 0.42 seconds.
The server’s recovery ticks govern when another move is legal.
The [pose checks](client/tests/motion_check.gd) sample joint and foot
positions, equipped variants and transitions. Use a running render to
judge hand placement and intersections with clothing.

The [first combat playtest](docs/design-bible.md#combat-should-be-readable-in-the-creature)
starts with the Glimmer moth. The [input check](client/tests/qa_battle.gd)
routes real pointer and keyboard events through a test scene with an
isolated peer. One click on an idle moth must request one encounter.
Two Quick presses in the same tick must request only one move. The
script also prints what a click during the duel actually sends.

Opening the journal blocks attacks, movement keys and field clicks.
Keyboard focus on a HUD button also suspends held movement. The
[panel test](client/tests/combat_scene_check.gd) holds all four
directions over the journal and clicks beside it, then verifies that
the next Shift-click reaches the moth once.

The [two-client test](tools/tests/field_loop.gd) uses real pointer
events. Fern takes one pulse and blocks the next. Both scenes check
the same six contacts against server damage and the sound signal.
Both clients check the order of Fern’s recoil, block and finishing
pose. Milo must stay clear of those reactions.
Quick takes 2 HP, the first pulse takes 3 from Fern, Spark takes 3
from the moth and Ward absorbs 3. Power takes 4, then only the
remaining 3. The mixer reserves one channel for the local player's
guard and damage responses. Only Fern receives dust and
practice XP. Milo sees the same fight with an unchanged inventory.

The [pulse forecast](server/game/pulse_test.go) uses the same damage
calculation as the hit. Against Mireback, a Bracken guard reduces
the first missed block from five to three. A successful Ward saves
that protection for later. With four HP left, the next five-point
pulse would defeat the fighter. The resulting hit reports four HP
lost. A visual warning for this case is planned.

The [defeat check](client/tests/qa_observer.gd) lets the moth
answer Quick with four pulses. The spectator disconnects after
the first and rejoins before the second. Both players must see
each contact once. The last number stays over the fight at (4,12)
even after the fighter appears back at spawn. Neither character
earns XP or loot. Reconnecting the fighter must keep that result.

The separate [warning sound test](client/tests/pulse_audio.gd)
follows the Ward window in the overlay. Its 14 openings match the
visual cue, while all 27 sampled approach frames remain silent.
The game still uses the original contact sounds during live fights.

The [audio check](client/tests/combat_audio.gd) drives a test signal.
The [sound generator](client/scripts/audio/combat_sfx.gd) has four
variations for each of five effects. One of four voices stays available
for the local player's Ward or damage response. Overflow drops sounds
instead of playing a late hit. Live play tests use a silent audio
driver. Listening and rendered timing review are still pending.
Reprise in the design bible is a proposal only.

The separate [contact audio test](client/tests/combat_contact_audio.gd)
checks an alternate connection to the same confirmed impacts. It
matches the delay on a damage number, preserves the order of two
hits in one tick and prepares 20 variations in small batches.
In this test a spectator hears quieter sounds farther from the
action. The boundary of Bellglass Hollow muffles the sound and a
distance of eight tiles silences it. Two voices remain available
for the local player. The live scene still uses the original
`impact_cue` connection.

The [scene check](client/tests/combat_scene_check.gd) places the
villager and moth almost directly behind one another at four window
sizes. Each new number moves clear of earlier labels. A line points
back to its target. The [independent check](client/tests/qa_battle.gd)
measures the label bounds and repeats the first move at a tick seen
before reconnecting. Accept it once on the new connection.

The [overlap check](client/tests/combat_overlap_audio.gd) starts
two fights before the sound bank has finished loading. It compares
the prepared clips with the delay on each damage label. A second
pass changes the frame rate during contact and tests which clips
the mixer prepares first when nearby fights compete for voices.
These checks use the silent driver. Live contact playback still
uses the first set of sounds.

### Current controls

Open **M** or click a creature. During a duel, click for Quick,
Shift-click for Power, Ctrl-click for Spark or press Space to Ward.
**1–4** select Quick, Power, Ward and Spark. **Esc** retreats.
The Glimmer moth flares over the meadow. A
Mireback near the eastern bank sends out stronger, more frequent pulses.
Each accepts one challenger. The reed sprite remains independent.

| Creature | Tile | HP | Pulse damage and interval | Common | Additional rare chance | XP per trained skill |
| --- | --- | ---: | --- | --- | --- | ---: |
| Glimmer moth (`glimmer`) | (3,12) | 12 | 3 every 10 ticks | Dust | Moon glass, 1 in 100,000 | 10 |
| Mireback (`mire`) | (18,11) | 30 | 5 every 8 ticks | Peat | Heartwood, 1 in 5,000 | 25 |
| Racehob (`racehob`) | (15,1) | 28 | 4 every 12, 9, 12, 6 ticks | Perch | Heartwood, 1 in 10,000 | 20 |
| Veilfin (`veil`) | (31,4) | 48 | 7 alternating every 10 and 7 ticks | Veil scale | Night pearl, 1 in 1,250 | 45 |
| Cairnweaver (`weaver`) | (41,23) | 60 | 8 every 12, 7 and 6 ticks in turn | Bellglass chitin | Star opal, 1 in 625 | 65 |

The [Racehob](README.md#a-knock-in-the-millrace) knocks at three-tick
intervals. Follow the rhythm of its tail movements
and watch the row of marks over the creature. The open circle is
the missing knock. Ward before it lands. The cycle runs through
three knocks, two, three and one. The den unlocks during the story,
before the player can finish it.

Finish **A Lantern for the Ridge** before approaching the Veilfin.
Its first swell lasts 2.5 seconds, followed by a rush of 1.75 seconds.
It alternates between these rhythms for the rest of the encounter.
Watch the warning before choosing a move with a long recovery.
Every observer sees the same countdown. The gate checks each
character’s journal independently.

The Cairnweaver in Bellglass Hollow requires **The Cold Light Below**.
Its three beats run from a three-second toll to a 1.75-second echo
and a 1.5-second aftertone. Ward three pulses in a row to add six
damage to the next Quick. The chain stays at three until you use
Quick or miss a Ward. Power and Spark leave it intact. The Dusk
circlet still charges Spark separately.

The [timing test](server/game/hollow_test.go) simulates a player whose
choice arrives two ticks after seeing the warning. Waiting to use Ward
when a move would leave too little recovery time allowed a win with
no equipment. Kiln gloves shortened that fight from 203 ticks to 178.
This tests one strategy under fixed delay. It does not model network
jitter or guarantee every sequence of moves will win.

Send `{"type":"engage","id":"glimmer"}`. The server approaches a
neighboring tile. When the creature names you as its opponent and
`recovery` is zero, send `{"type":"technique","id":"spark"}` or choose
another move. A tick is 250 ms. There is no automatic attack.

| Move | Level 1 effect | Recovery ticks | Skill |
| --- | --- | ---: | --- |
| `quick` | 2 damage | 2 | Attack |
| `power` | 4 damage | 5 | Strength |
| `spark` | 3 damage, 5 with Reedglass or 4, 4, 9 with Rainchord | 3 | Magic |
| `ward` | Absorb the next pulse during its last four ticks | 1 | Defence |

Nella Vey pays 3 marks for dust, 7 for peat, 12 for a Veil scale
and 240 for a Night pearl. Four Glimmer moth
victories earn enough for her 12-mark staff. Equip it from the satchel.
It adds two damage to Spark at every level and leaves recovery unchanged.
You can wear the badge at the same time.

For **54 marks**, Rainchord gives up one point of damage on each of the
first two Sparks compared with Reedglass. The third Spark spends both
notes for **+6** damage. At level 1 the three hits total 17 damage,
compared with 15 from Reedglass. Only a resolved Spark changes the count.
You can Ward between casts. Leaving the encounter clears the notes.
A new fight always starts at zero.

The [workbench patterns](SKILL_PROGRESSION.md#equipment-patterns)
let one character combine effects. A Tidebrand user can wear Kiln
gloves for stronger Quick moves. A Reedglass user with a Toll amulet
deals six damage with Spark before skill bonuses. A Dusk circlet adds
two more to the next Spark after a successful Ward. The **Spark charged**
cue stays up through Quick and Power. Warding again holds one charge.
Changing equipment during a fight ends the encounter.

The [four rare patterns](README.md#rare-materials-at-the-workbench)
compete with ordinary pieces for the same slots. At starting skill,
Pearl gloves raise Quick to 3 and Power to 6. Tidebrand brings that
Power to 8. With the Moon pendant, Spark deals 5 without a staff,
7 with Reedglass and 6 on the first Rainchord note. Briar boots
raise starting HP from 12 to 16. Neither the odds nor the amount
of skill XP per victory changes.

[Combined cues](README.md#combining-bonuses-in-the-hollow) wrap between
effects. With two notes, a charged circlet and a full chain, both Spark
and Quick show **+6**. The Spark label covers only the Rainchord bonus.
The circlet contributes another 2. Casting Spark leaves the Quick bonus
in place until you use it or miss a Ward.

Players normally start each fight with 12 HP. Fen boots raise this to 14.
A Wake cape extends the Ward window from four to five ticks.
The Chime mantle fits the same slot. It keeps the four-tick window.
Ward with **1 or 2 ticks** left to recover 2 HP when the pulse lands.
This can bring you back to full health. An earlier Ward still blocks
the hit and builds the Cairnweaver chain. It gives no healing. The
server clears the heal after each pulse and on leaving the encounter.

The badge, Reed coat and Starfall cape each reduce unguarded pulse
damage by one. A Bracken guard reduces the first unguarded pulse of
each fight by another two. **Guard ready** disappears after that pulse.
Damage never drops below one unless a ward absorbs it. Both ridge
effects end with the encounter. Neither changes the reed sprite trial.
The last tick of the warning still accepts a ward. A final hit resolves
before a simultaneous pulse. Power alone can win the introductory fight.
A fresh, unequipped character can beat the Mireback by alternating quick
moves and timely wards. Repeating Power alone loses that fight for
a new character, even with Tidebrand and a badge.

Each victory grants one common item and an independent server roll for
the rare item. Each successful technique earns skill XP once per victory.
Defence requires an absorbed pulse. Repeating a move cannot multiply the
award. Loot, XP and a 15-second rest persist together. Defeat returns the
character to the square. Walking away, stopping or disconnecting abandons
the fight without changing belongings. Warding alone cannot hold a claim
for longer than 20 seconds.
