# Bellwater client for Godot 4.8

Bellwater is a classless human sandbox. Players keep the same character
as they learn different trades, explore and fight. The current local
prototype covers one village, the Lowmere basin below it and Bellglass
Hollow, a cave under its eastern hills. The client
renders shared state and the server controls movement, inventory, XP and
quest completion.

The client targets natural proportions, physically based HD materials,
smooth activity-specific animation and readable high-resolution icons.
Plans include a larger world with quest-unlocked dungeons and hidden areas,
distinct biomes and cities, clothing shops, magic staves and monster drops.
Friend hosting on separate PCs needs a private connection and
authenticated character saves before it can replace local play.

## Join the local village

Start the [server](../README.md#play-locally) first. Run the following from the
repository root. Import once after cloning or changing art assets.

```powershell
godot --headless --path client --import
godot --path client -- --name=Fern
```

A second terminal can run `godot --path client -- --name=Oak`. Reconnect with
the same name to resume. Names select local save slots without passwords.
Use the numeric loopback address. To choose a different local port, pass
`--url=ws://127.0.0.1:8791/ws` after `--` and start the server on that port.

| Input | Action |
| --- | --- |
| Left click the ground or minimap | Walk along the previewed route |
| Click an alder, copper deposit, fishing pool or mint patch | Approach and gather once |
| J | Open the journal, accept an available story or finish its objectives |
| B | Open village activities for recipes, equipment, the reed sprite and ferry bell |
| Space or Guard now | Guard when the reed sprite glows gold |
| Esc | Stop the current action |
| Right or middle drag, Q/E or arrows | Rotate and tilt the camera |
| Mouse wheel, + or - | Zoom |
| Home | Reset the view |
| Ctrl + or Ctrl - | Scale the interface |

Start with **A Frame for the Bell** in the journal. Gather wood and ore
after accepting the quest, then return to the journal to finish it.
Completion and all skill rewards save together. Activities remain repeatable.
Each character can finish each story once. The [skill guide](../SKILL_PROGRESSION.md)
lists all 15 skills and their rewards.

Gathering takes time once you reach the resource. Watch the activity bar
and stay until the work finishes. Moving or stopping cancels the attempt.
Only the corresponding skill level shortens that activity. At level 2,
woodcutting unlocks willow, mining unlocks tin, fishing unlocks perch
and foraging unlocks sage. These resources grant 25 XP each.

Open **Village activities** to make and equip a badge. Choose a recipe to
travel to its work site. Each recipe shows how many ingredients you have
and how many it needs. To help other players restore the ferry bell, open
**Ferry bell** and contribute an available part. A successful delivery
uses one item. Everyone in that village shares the permanent result.

A rock escarpment closes the south of the village. The gate where the
lane leaves southward opens for a character only when the server reports
that character's quest for it complete. Below lies **Lowmere**: a
reedy marsh with pools and low mist west of the river, stony hills to the
east and a second bridge between them. At level 4, Lowmere offers bog
yew, blue shale, lantern eels in the river and bog myrtle. Each harvest
grants 70 XP. The tooltip explains the level, XP and time before you start.

The Lowmere track ends at a dark arched mouth in the eastern hillside.
A curtain of bellglass strands hangs across it. The strands draw up only
for a character whose quest for it the server reports complete. Inside
**Bellglass Hollow**, rock pillars, glowing glass and still pools lead to
the Cairnweaver. This bell-shaped creature tolls, echoes and shivers on
three beats. The duel strip names each beat before it lands. It also
counts your ward chain: ward three pulses in a row and the next Quick
strikes harder. The server decides every blow and drop. The cave roof
hides while you are inside so the camera can see the floor.

## Art and motion

The [skinned villager](assets/characters/README.md) uses articulated limbs
and layered garments. The [surface library](../docs/materials.md) supplies
base color, normal and roughness maps for fabric, leather, bark, rock and
the village. Harvestable alders have individual wind-animated leaves.
The grass, river, banks and sky use custom shaders. Some scenery still
uses simplified geometry while the village is being rebuilt.

## Run checks

```powershell
godot --headless --path client --script res://assets/materials/check.gd
godot --headless --path client --script res://assets/characters/check.gd
godot --headless --path client --script res://tests/gathering_check.gd
godot --headless --path client --script res://tests/run_tests.gd
```

The client tests check protocol parsing, navigation, snapshot changes, the
journal, reconnects and the main scene. For a complete playthrough, start
a separate server with a **new, empty** save. The test commits permanent
progress to that save. The following commands use PowerShell.

```powershell
go run ./server -port 8795 -save "$env:TEMP/bellwater-$([guid]::NewGuid()).db"
```

In another terminal, run the test against that isolated server. It clicks
the workshop and encounter controls, finishes the three stories, checks
XP in all 15 skills and fits the four shared bell parts.

```powershell
$env:BELLWATER_FULL_TRADES = "1"
godot --path client --script res://tests/workshop_loop.gd -- --url=ws://127.0.0.1:8795/ws
```

Leave the variable unset for the shorter three-story test. To test
interruptions, skill-specific timing, the willow unlock and fishing,
use another empty server save and run the following.

```powershell
godot --path client --script res://tests/gathering_loop.gd -- --url=ws://127.0.0.1:8795/ws
```
 Stop the test
server with Ctrl+C when finished. The [integration checks](../README.md)
also exercise two simultaneous players.

For a short client run, `--auto=gather:t1,wait:3,move:9:9,stop` sends
ordinary intents after the first snapshot. Pass `--report=out.json` to
write the final state, `--screenshot=frame.png --screenshot-delay=6` to
save a frame and exit, or `--quit-after=N` to exit after N seconds.
