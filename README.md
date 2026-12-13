# MyOwnMMORPG · Bellwater

**Build note.** After Iven’s colour story, follow a loose blue thread
upstream to [A Knock in the Millrace](#a-knock-in-the-millrace).
The screenshots show earlier runs, before the new panels, Larkcross,
playfield combat and the millrace. Updated captures and frame times
are pending. Existing ZIPs keep their original controls and stories.

![Two connected players in Bellwater wearing textured clothing](docs/screenshots/bellwater-villagers.png)

*Fern and Milo in the village square, captured in the running Godot client.
The characters wear textured clothing and move on an original animated
mesh. The round map shows the crossing. Satchel and Gear sit above the
skill grid. For these captures the test client shows the ridge gate at
dusk and the Starwell mosaic at night. The other ridge scenes, village
square, gear, strongbox, shoals, Lowmere, Hollow and clothier use clear
daylight. The clock and weather icon still follow the server.*

Bellwater is an original, classless human sandbox MMORPG in development.
One character can learn every skill. The playable build is a local world
for desktop clients on the same computer.

The ferry bell has fallen silent. Help the village workshop test a new
frame, follow silverfin along the river and learn why a reed sprite keeps
answering the missing bell.

The [Windows playtest checklist](docs/player-request-checklist.md) covers
build **7b9a09e9**. It lists what you can play locally, what runs only
in tests and what remains unfinished. For changes on main, see
[current status](CURRENT_STATUS.md).

## Play locally

For a local Windows x64 playtest, see the [ZIP build and launch guide](docs/windows.md).
The package runs a village on the same computer. This repository includes
the packaging script and export preset. It has no published binary release.
Packages built with [StartVillage](docs/windows.md#switching-versions) make
a one-time copy of an existing save per game revision. The launcher waits
for its own server to start before opening the client. If another village
is already running on that port, the new game stays closed.

For release checks, see [Test a local Windows build](#test-a-local-windows-build).

Use Go 1.26 or newer and Godot 4.8. Run these from the repository root.

```sh
go test ./...
go run ./server
```

In another terminal, import the client once and start the game.

```sh
godot --headless --path client --import
godot --path client
```

![The local Bellwater 1 title and character selector](docs/screenshots/bellwater-title.png)

*Choose a local name and enter Bellwater 1. The music button mutes
The Crossing at Dawn, an [original instrumental loop](tools/render_theme.py).*

Enter **Fern**. Run `godot --path client -- --name=Milo` in a third
terminal for a second player. Each name selects a persistent character
on this computer. Use `--name=Fern` to skip the selector during testing.

### Getting around

| Action | Control |
| --- | --- |
| Walk | Click the ground or round map, or use WASD or the arrow keys relative to the camera |
| Run or walk | Click the figure beside the map. The server confirms the change |
| Turn, tilt and zoom | Right-drag, Q/E to turn, R/F to tilt, mouse wheel to zoom |
| [Look up at the sky](docs/screenshots/bellwater-sky.png) | Zoom in close and hold F. Press Home to reset |
| Replay the [optional guide](docs/screenshots/bellwater-guide.png) | H |
| Focus chat or leave the text field | Enter or Esc |
| Open Bag, Gear, Skills or Quests | Click a tab under the map or press **F1**, **F2**, **F3** or **F4** respectively |
| Choose a story from the keyboard | Press **J**, use **Up** or **Down**, then press **Enter** or **Space** |
| Focus an open shop, strongbox or trade window | Press **Tab** with no other control selected, then Tab through the buttons |
| Fold the open page | Choose its tab or shortcut again |
| Read a story or claim its reward | Open **F4** and choose a title, or open the full journal with **J** |
| Adjust graphics | Click **Graphics** in the top left to cycle Low, Medium, High and Ultra |
| Toggle effects | Click **Sound** in the top left. The title has a separate music switch |
| Stop moving or gathering, or leave an encounter | Esc |

Running covers up to two clear tiles in a straight line per tick.
It cannot cross walls, skip a corner or speed up gathering.
The seven-page guide includes [selling loot](docs/screenshots/bellwater-guide-trader.png)
and [crafting gear](docs/screenshots/bellwater-guide-gear.png).
The client synthesizes [seven original effects](client/scripts/audio/sfx.gd)
for chopping, mining, fishing, foraging, trades, crafting and leveling.

If you gather while viewing another page, a **+** on Bag signals new
items. Check Skills to see each activity's level and XP. The number on
Quests counts available stories and those ready to finish. A star marks
a story ready to claim. The journal shows each objective's progress and
lists the skill rewards. Hover over a stack for its exact count.
You can leave the panel folded while you travel.

Leave your character still for a few seconds. Villagers look around,
shift their weight, stretch, rub their hands or scratch their heads.
Equipping a staff during a stretch brings your hands down into the
[carrying pose](docs/screenshots/bellwater-idle-carry.png).

![Orla stretching in the square while Nella tends the cart](docs/screenshots/bellwater-idle-stretch.png)

### Your first three stories

1. Press **J** and accept **A Frame for the Bell**. Progress starts at acceptance.
2. Click an alder and a russet ore rock. Your character walks into range
   and gathers. Click open ground to walk, scroll to zoom, right-drag
   to orbit and press Esc to stop.
3. Open the journal and complete the quest. Accept **Where the Water
   Turns**. Click the silverfin pool south of the bridge, then the herbs
   southwest of the square. Finish the story in the journal to reach
   level 2 in Fishing and Foraging.
4. Press **B** for **Village activities**. Turn the log and ore into a
   bellmaker’s badge, then equip it. Use the fish and mint for silverfin
   stew. Selecting a recipe takes you to the right work site.
5. Accept **An Answer in the Reeds** with **J**. Reopen **B** and
   challenge the reed sprite. When it glows gold, press **Space** or
   click **Guard now**. After the win, complete the story in the journal.

![The journal after finishing A Frame for the Bell, with objectives and rewards](docs/screenshots/bellwater-journal.png)

*The first story is complete. Where the Water Turns is now available.
The server saves completion and all quest XP in one transaction.*

Press **J** to return to your selected story. The journal scrolls to
its title when it opens. Activities can be repeated. **Every quest is
once per character.**
You can play [eleven stories and train 19 independent skills](SKILL_PROGRESSION.md).
If saving a claim fails, the story stays active. You can try again
without losing your progress. The [claim test](server/game/claim_test.go)
checks each story before and after a reload.

### A Colour for the Crossing

After **Where the Water Turns**, the journal offers three paths.
You can help Iven Pell with a batch of coats before or after the
reed sprite duel. Each story has its own progress.

![Fern ready to finish the clothier's story while the reed duel remains available](docs/screenshots/bellwater-colours.png)

1. Accept **A Colour for the Crossing** in **J**. Gather river sage
   southeast of the bridge at (17,12). The survey gives enough
   Foraging XP to pick it.
2. Put two river mint in your satchel. In **B**, tend the flax beds
   twice, then weave sailcloth. The recipes take you to each site.
3. [Finish the story](docs/screenshots/bellwater-dyebook.png) in **J**
   for 15 Foraging, 20 Gardening and 25 Weaving XP. This also unlocks
   Kingfisher blue for your character.
4. Click [Iven’s window](docs/screenshots/bellwater-iven.png) on the east
   cottage. You walk to (12,4) and open the [dye book](docs/screenshots/bellwater-clothier.png).
   Wear the blue or return to **Village colours** for free.

![Fern in the blue coat earned from the crossing story](docs/screenshots/bellwater-kingfisher.png)

You can visit Iven before finishing the story. Bring five ferry marks
in your satchel for [Madder red](docs/screenshots/bellwater-madder.png)
or nine for Saffron gold. Buying a colour adds it to the book. Choose
**Wear** to put it on. Your Reed coat or either cape covers the cloth
underneath. Take it off to see the selected colour again.

### A Knock in the Millrace

After **A Colour for the Crossing**, accept Iven’s next story in
**J**. Someone has been pulling blue threads from the cloth.

1. Follow the thread upstream to the west bank at (14,1).
2. Visit that tile from 21:00 until just before 05:00 on the village
   clock. For a daylight route, catch a perch after finding the
   thread. A perch already in your bag won’t count.
3. Open **M** and select **Racehob**. Watch its tail strike the
   sluice. It knocks three times, then twice, then three times,
   then once. The next beat after each group is the pulse.
   Try Spark between warnings and Ward when the countdown opens.
4. Finish in **J** for 25 Fishing, 35 Defence and 20 Attack XP.
   The basket stays on the bank when you return. You can face the
   creature again for practice and loot. Each character receives
   the story award once.

### Beneath the Ferry Wake

A lead line hauled up from the shoals feels warm. Find the deep channel
that runs under the ferry route. This side story opens after the survey.
You can do it alongside the dye story and the sprite duel.

1. In **J**, scroll to **Beneath the Ferry Wake** and accept it.
   Start with one alder log, one russet ore, a silverfin and two river mint.
2. In **B**, simmer the stew. Tend flax, weave cloth, plane a board and
   forge rivets. Fit out the survey skiff with the last three products.
3. Choose **Chart the eastern shoals**. This uses the stew and leaves
   the skiff in your satchel for future surveys.
4. In **M**, challenge Mireback. Watch the pulse countdown and use Ward
   during the warning. Spark works between pulses.
5. [Check all four objectives](docs/screenshots/bellwater-soundings.png)
   in **J**. Scroll to **Complete quest** for a [single award](docs/screenshots/bellwater-soundings-done.png)
   of 20 Cooking, 35 Boatbuilding and 40 Navigation XP.

![Fern at the bridge after completing the chart, with Mireback on the bank](docs/screenshots/bellwater-shoals.png)

*Keep the skiff to chart the shoals again. Sailing is still planned.*

### The pass to Lowmere

From the village square, follow the lane south to the
[gate at (10,17)](docs/screenshots/bellwater-lock.png). Finishing
**Beneath the Ferry Wake** [opens the pass](docs/screenshots/bellwater-pass.png)
for your character. If you finished the story in a previous build, you
can walk straight through. You can leave your skiff in the strongbox.

![Fern on the second bridge across the river in Lowmere](docs/screenshots/bellwater-lowmere.png)

Follow the lane to the fork at (10,23). Turn west toward the
[marsh pools](docs/screenshots/bellwater-marsh.png) or cross the bridge
to see the [strands of bellglass beneath the hill](docs/screenshots/bellwater-hills.png).
You can log out on either bank and return there. The marsh pools
lie beyond the fence. Follow the road east to reach the Hollow.

### The Cold Light Below

After **Beneath the Ferry Wake**, open **J** and accept
[The Cold Light Below](docs/screenshots/bellwater-coldlight.png).
Train each gathering skill to level 4 (180 XP). You can use lower-tier
resources to get there. Look for the myrtle’s broad leaves near the
western fence and the blue eel rolling in the water south of the bridge.

| On the way | Action | Skill |
| --- | --- | --- |
| Northwest of the fork at (5,20) | [Cut bog yew](docs/screenshots/bellwater-yew.png) | Woodcutting |
| Southwest at (6,26) | [Pick bog myrtle](docs/screenshots/bellwater-myrtle.png) | Foraging |
| South of the bridge at (15,26) | [Catch a lantern eel](docs/screenshots/bellwater-eel.png) | Fishing |
| Across the river at (26,20) | [Mine blue shale](docs/screenshots/bellwater-shale.png) | Mining |

Each harvest gives 70 XP in one skill. Finish all four after accepting
the story, then [claim another 70 XP in each skill](docs/screenshots/bellwater-coldlight-done.png)
once. Starting at exactly 180 XP, the harvest and story together bring
each skill to level 5. You can [sell the shale](docs/screenshots/bellwater-shale-sale.png),
[store the yew](docs/screenshots/bellwater-stored-yew.png) or exchange
your finds before claiming. Receiving another player's items gives no
story credit.

### Bellglass Hollow

The eels disappear into a crack beneath the hill. Head east along the
Lowmere road to (33,23). The [curtain of glass](docs/screenshots/bellwater-hollow-sealed.png)
lifts when you claim **The Cold Light Below**. If you finished it in a
previous build, [the passage](docs/screenshots/bellwater-hollow-gate.png)
is already open. Starwell has its own gate.

Drag with the right mouse button to look down the central aisle.
The camera moves closer [near a wall](docs/screenshots/bellwater-hollow-wall.png).
A [pillar in the foreground](docs/screenshots/bellwater-hollow-pillar.png)
fades until you can see your character again.

![Fern following the stone aisle toward the Cairnweaver](docs/screenshots/bellwater-hollow.png)

The **Cairnweaver** waits between the pillars at (41,23). Open **M**
to challenge it. Its pulse follows a three-beat pattern.

| Beat | Interval | What to try |
| --- | ---: | --- |
| [Toll](docs/screenshots/bellwater-toll.png) | 3 s | Use Quick early and leave time to Ward |
| Echo | 1.75 s | Watch the shorter countdown |
| [Aftertone](docs/screenshots/bellwater-aftertone.png) | 1.5 s | Ward as soon as the warning appears |

Block three pulses in a row and your [next Quick](docs/screenshots/bellwater-counter.png)
deals six extra damage. An unguarded hit breaks the chain.
Each [victory](docs/screenshots/bellwater-weaver-loot.png) grants 65 XP once per
skill used successfully, one Bellglass chitin and a separate 1 in 625
chance of a Star opal. Nella pays 18 marks for chitin and 360 for an
opal. You can return for another fight after the 15-second rest.

![The Cairnweaver signals the next beat with a cyan glow](docs/screenshots/bellwater-echo.png)

*The strip above the fight shows your recovery time and Ward chain.
The shell glows orange before each pulse. Use Ward as soon as it lights up
and your recovery ends.*

### The Ferryman’s Chord

After **The Cold Light Below**, accept **The Ferryman’s Chord** in **J**.
The ferryman wants the bell to ring like the notes beneath the hill.
You can do these two tasks in either order.

1. Win a Cairnweaver fight after using **Quick +6**. Ward three pulses
   in a row to light the button. Spend the bonus before the next hit
   breaks the chain. Any attack can finish the fight.
2. [Restore a bell fitting](docs/screenshots/bellwater-chord-fitting.png)
   at the workshop. Open **B** and use a Ferry crest plate and a chart.
   You can use ingredients you already own. Make the fitting yourself
   after accepting the quest.

![Both tasks checked off in the journal](docs/screenshots/bellwater-chord.png)

*Claim [40 Attack, 40 Defence and 55 Restoration XP](docs/screenshots/bellwater-chord-done.png)
once. Keep the chitin and fitting for a [Chime mantle](#the-chime-mantle).
You still earn combat and workshop XP each time you practise.*

### Take the east road

After the sprite duel, finish the third story and accept **A Lantern
for the Ridge**. Follow the bridge road east to Bracken Rise.

![The east road below the lanterns at the Starwell gate at dusk](docs/screenshots/bellwater-bracken.png)

1. Train Woodcutting to level 3. Three willow logs after the first
   story will get you there. Cut a rowan on the north side of the road.
2. Gather river mint, tend flax and weave sailcloth in **B**. Defeat
   the Glimmer moth. These objectives can be done in any order.
3. [Complete the story](docs/screenshots/bellwater-lantern.png) in **J**.
   Follow the north spur through the gate. It opens permanently for
   your character, even if another player still sees it closed.

![Fern mining sunstone inside Starwell](docs/screenshots/bellwater-starwell.png)

*Level 3 Mining lets you work the seam. Sunstone earns 45 Mining XP
and sells for six marks. Rowan, hill heather and dace give 45 XP in
their own skills and sell for four marks apiece.*

![Fern chopping a rowan on the north side of the east road](docs/screenshots/bellwater-rowan.png)

*Look for the rowan’s narrow crown and clusters of red berries. The
sunstone seam glows amber inside the drystone wall. The lantern gate
is the only way through.*

### Larkcross

Follow the east road past the Starwell turn. You can reach Larkcross
on your first day. The road stays straight from the edge of Bracken
Rise to the far end of town. Seven buildings flank the two main streets.
The belfry has four clock faces that follow village time.

At the crossing (44,8), turn south and look west for the bell tower.
The steps are at (41,11). Follow Market Street east to (55,8), or
head west for the bridge back to Bellwater. The town has no quest
requirement. The ridge wall keeps the Starwell gate intact.

### The Long Measure

Finish **A Frame for the Bell** to unlock Linn’s survey. Open **F4**,
scroll to **The Long Measure** and accept it in the journal. The four
objectives count in any order after you accept.

1. Bring one alder log and one copper ore to the workshop. In **B**,
   plane a board and forge rivets. If you used your first supplies,
   gather another pair. Keep both finished pieces.
2. Cross the village bridge at (15,8). Running across counts even
   if you finish a stride on the far bank.
3. Follow the east road to [Larkcross](#larkcross) and stand at the
   tower steps at (41,11).
4. Open **J** and complete the story once for **25 Carpentry, 25 Smithing
   and 20 Navigation XP**. Each workshop task also grants 15 practice XP.

### Tamsin’s window

From the crossing, walk three tiles east and turn south. Look for a
carpenter’s square above the counter. Click **Tamsin Rill** at (47,11)
and choose a sale. Your character walks to (47,10) to hand over one
item. If you made a board and rivets for Linn, selling both earns
six ferry marks. You keep your survey progress.

Villagers behind the counters turn towards visitors. Click to read
their greetings in a speech bubble. Nella and Tamsin thank you when the
server confirms a trade. Iven’s greetings change as you follow the
thread upstream.

| When Tamsin buys | Payment per item |
| --- | --- |
| From the first visit | Alder board 3, copper rivets 3, sailcloth 4 |
| After completing The Long Measure | Ferry crest plate 5, reed chime 9, restored bell fitting 22 |

You can sell more goods whenever you like. Only crafting earns practice
XP. To spend the marks on a staff, follow the west road back to
[Nella’s cart](#trading-with-nella).

### Creatures of the crossing

For your first fight, head southwest to the Glimmer moth at (3,12).
Click it once to approach. When the duel starts, keep the pointer on
the moth and choose your move. **M** opens the field guide with drop
odds. **Esc** retreats.

| Move | Playfield control | Key | When to use it |
| --- | --- | --- | --- |
| Quick | Click the creature | **1** | A short opening. Recover in half a second. |
| Power | **Shift** + click | **2** | Just after a pulse. Recovery takes 1.25 seconds. |
| Ward | **Space** | **3** | During the warning. Hold off the incoming pulse. |
| Spark | **Ctrl** + click | **4** | Cast with or without a staff. Recover in 0.75 seconds. |

Try Quick, then watch the wings. A ring counts down above your
opponent. Press Space during the warning. A shield confirms your
Ward is up. Wait for the block and use Power. A hit shows the health
actually lost. A shield shows how much the Ward absorbed. You can
also click the illustrated move icons.

The Veilfin guards Starwell. The [Cairnweaver](#bellglass-hollow) waits
under the eastern hill in Lowmere. Both require personal quest progress.
The [Racehob](#a-knock-in-the-millrace) comes out of its den partway
through Iven’s second story. Follow the thread before challenging it.

The server now reports [each impact](TECHNICAL_ARCHITECTURE.md#confirmed-impacts)
in order, including the final hit, blocked damage and actual healing.
Quick, Power and Spark use different full-body movements. Ward plants
the feet and raises the arms. Each confirmed contact triggers a cue
for the [combat sound generator](client/scripts/audio/combat_sfx.gd).
Watch the fighter recoil on a hit, brace on a block and hold the
finishing strike. Nearby players see the same reactions. The server
also calculates how hard the next pulse would hit. A warning for a
potential knockout still needs a client display.
When two hits land together, a line points each number back to its
target. The numbers move around names and speech when space allows.
Move keys and icons grow on small screens.
You can recognize the moth by the closing wing shapes, Mireback by
a sinking band and Veilfin by its wave and rush symbols. In the
Hollow, three markers track the Cairnweaver’s rhythm.
The images below predate these poses and the current controls.

![The Glimmer moth signals its pulse while Fern prepares a ward](docs/screenshots/bellwater-glimmer.png)

*The Glimmer moth gives you a second to react. Win with a mix of moves to
train Attack, Strength, Defence and Magic in one encounter.*

![Mireback facing Fern on the far bank with the Ward prompt active](docs/screenshots/bellwater-mire.png)

*The Mireback hits harder and more frequently. Try Quick between wards.
The [encounter guide](COMBAT_DESIGN.md#creatures-of-the-crossing) lists
damage, timing and the odds of moon glass and heartwood.*

### A Thread of Night

After opening Starwell, accept the fifth story in **J**. Train Fishing
and Foraging to level 3. Gather hill heather south of the road and
catch a dace in the small, stone-lined pool at (30,13).

![Fern fishing between the reeds and lily pads on Bracken Rise](docs/screenshots/bellwater-dace.png)

Return through the gate and select **Veilfin** in **M**.
At [night](docs/screenshots/bellwater-starlight.png), look for a trail
of blue lights across its fins just above the star mosaic.

![Veilfin hovering over the Starwell mosaic](docs/screenshots/bellwater-veilfin.png)

*The Veilfin’s slow swell lasts 2.5 seconds. The [rush](docs/screenshots/bellwater-rush.png)
that follows lasts 1.75 seconds. Watch the pulse bar and use Ward during
the warning. Try Spark between pulses.*

A victory earns a Veil scale and a 1 in 1,250 chance of a Night pearl.
[Finish the story](docs/screenshots/bellwater-thread.png) for 45 Fishing,
45 Foraging and 30 Magic XP. After that you can keep gathering and
challenging the Veilfin for practice and loot.

### Gathering at your own pace

Hover over a resource for its level requirement, duration and XP. Click
to approach it. The progress bar starts once you’re in range. Press **Esc**
or move away to cancel. You receive the item and XP only when work ends.
From a low angle, a hillside can hide a resource. Move around the slope
or raise the camera to see the tree, rock or fishing spot before clicking.

![Fern fishing beside the bridge, with line, float and a live timer](docs/screenshots/bellwater-fishing.png)

*Only Fishing levels shorten the wait for a catch. An equipped badge helps
with the reed sprite but has no effect on gathering.*

The current cast leaves slack in the line until the float dips.
Watch the line tighten before the character reels in. Chopping and
mining now include a weight shift before contact and a brief rest
between swings. Stopping just before the last swing puts the tool away.
If two villagers finish at once, only one gets the resource. Watch
whose character follows through on the swing. Both players see the
winner finish and the other worker put the tool away. The screenshots
above predate these changes.

At level 2, try [willow](docs/screenshots/bellwater-willow.png) and tin
east of the bridge, perch upriver or sage on the far bank. Each earns
25 XP. Compare the [alder timer](docs/screenshots/bellwater-chopping.png)
with the durations in the [skill guide](SKILL_PROGRESSION.md).

After three to seven harvests, a villager may ask for help. Choose
**Take part** for one surprise item or **Not now** to carry on.
You can leave the card open and decide after reconnecting.

![An optional event offers a choice after harvesting](docs/screenshots/bellwater-event.png)

*The server saves the [offer](TECHNICAL_ARCHITECTURE.md#optional-events)
with its reward. A gift gives no XP and cannot complete a quest objective.*

### Trading with Nella

Click **Nella Vey** by the gold pennant northwest of the workshop.
Choose a sale and your character walks over to the cart. Glimmer dust
earns three marks and Mireback peat earns seven. Prefer gathering?
Sell one alder log, one russet ore, three willow and two tin for 12 marks.
Nella pays eight marks each for bog yew, blue shale, lantern eel and
bog myrtle from Lowmere.

You can stop on the way to either counter to cancel an order. Once
the trade goes through, only your character receives the
[server receipt](TECHNICAL_ARCHITECTURE.md#merchant-receipts).
The client currently shows the change in items and marks.

![Nella's counter with 12 ferry marks available](docs/screenshots/bellwater-trader.png)

*Spend 12 marks on a Reedglass staff. Click the staff in your satchel
to equip it and click the [Weapon slot](docs/screenshots/bellwater-staff.png)
to remove it. The staff adds two damage to Spark. The badge fits in
a separate slot. The Gear tab shows each worn item.*

On the east road, Fern carries the [staff upright](docs/screenshots/bellwater-staff-walk.png)
and [Tidebrand low](docs/screenshots/bellwater-tidebrand-walk.png).
Gathering puts the held item away.

### Rainchord staff

Sell 27 willow or three Bellglass chitin to cover the **54 marks** at
[Nella’s counter](docs/screenshots/bellwater-rain-shop.png). Clear your
hand slot, then click Rainchord in your satchel. Fern carries its
[three hanging chimes](docs/screenshots/bellwater-rain-staff.png) over
one shoulder [on the move](docs/screenshots/bellwater-rain-walk.png).

Each of your first two Sparks adds 1 damage and earns a note. At two
notes the **4 Spark +6** button lights up. Cast again to spend the notes
and start the cycle over. Ward whenever you need to. Your notes last
until you spend them or leave the encounter.

![Fern at two notes with Spark ready and 22 health left on Mireback](docs/screenshots/bellwater-rain-notes.png)

*At level 1 with just the staff, six Sparks [defeat Mireback](docs/screenshots/bellwater-rain-win.png)
for 25 Magic XP. The three hits in each cycle deal 4, 4 and 9 damage.*

### Leave supplies at the cottage

Click the [oak chest](docs/screenshots/bellwater-strongbox.png) against
the west cottage, just across the lane from Nella. Your character
walks up to the strongbox and opens it. The number in the bottom right
of each slot shows how many items the stack holds.

![Fern splitting alder logs and marks between Satchel and Strongbox](docs/screenshots/bellwater-bank.png)

Choose **1**, **5**, **10** or **All**, then click a stack on the left
to deposit or on the right to withdraw. **Deposit satchel** puts
everything away except worn gear. Withdraw ingredients and marks
before using them at the workshop or shop. Each column scrolls when
it fills. A [stored badge](docs/screenshots/bellwater-stored.png)
still counts toward the one-copy limit. The workshop tells you where
to find it.

The strongbox belongs to the character. Keep this build on your
computer. Anyone using the same local test name can resume that save.

### Wear what you make

Gather river mint twice. In **B → Village activities**, tend the flax
beds twice and weave one sailcloth. That earns 20 Weaving XP. Press
**G** or choose **Gear → Gear crafting** to see your first unlocked coat.

![The workbench shows materials and skill levels for the first four equipment patterns](docs/screenshots/bellwater-patterns.png)

*Use the sailcloth and remaining flax for a Reed coat. Click it in your
satchel to wear it. [Both players see the fabric change](docs/screenshots/bellwater-coat.png).*

![A connected villager wearing six crafted pieces and a bellmaker’s badge](docs/screenshots/bellwater-outfit.png)

*Fern earned the set through harvesting, production and three monster
victories. The test advanced server ticks between actions, then rejoined
the save in Godot. The gear comparison uses fixed daylight. See the
[cape from behind](docs/screenshots/bellwater-cape.png) and
[all thirteen patterns and their effects](SKILL_PROGRESSION.md#equipment-patterns).*

### Rare materials at the workbench

Each victory gives a common drop. The server also rolls once for a
rare material. You can finish every story without finding one. If you
have a rare material, you can also trade it with another player before
crafting. The finished piece stays with its maker.

| Creature | Rare material | Chance per win | What you can make |
| --- | --- | ---: | --- |
| Glimmer moth | Moon glass | 1 in 100,000 | Moon pendant for 2 extra Spark damage |
| Racehob | Heartwood | 1 in 10,000 | Briar boots for 4 extra starting HP |
| Mireback | Heartwood | 1 in 5,000 | Briar boots for 4 extra starting HP |
| Veilfin | Night pearl | 1 in 1,250 | Pearl gloves for 1 extra Quick and 2 extra Power damage |
| Cairnweaver | Star opal | 1 in 625 | Starfall cape to soften every missed pulse by 1 |

Press **G** and scroll below the Chime mantle. Check the
[skill and materials](SKILL_PROGRESSION.md#equipment-patterns), then
choose **Craft**. Take off the previous item in that slot before
putting on the new one. A Starfall cape shares its slot with the
Wake cape and Chime mantle. You can still block the whole pulse with Ward.

### Gear from the ridge

Keep your first Veil scale and mine a sunstone. At Engraving level 3,
combine them with a Ferry crest plate for a **Dusk circlet**. With
Carpentry level 3, turn two rowan logs, hill heather and copper rivets
into a **Bracken guard**. Both [workbench patterns](docs/screenshots/bellwater-ridge-patterns.png)
award 45 XP in their own skill. Equip them from the Satchel.

![Fern wearing a sunstone circlet and a rowan guard beside Milo](docs/screenshots/bellwater-ridge-gear.png)

*Watch the [timing bar during a monster fight](docs/screenshots/bellwater-charged.png).
A successful Ward charges your next Spark for two extra damage.
The guard reduces the first pulse you miss by up to two damage. Both effects reset
when the fight ends. Gathering speed still comes from skill alone.*

### The Chime mantle

At **Weaving level 4**, take one Bellglass chitin, a restored bell
fitting and two sailcloth to the [workbench](docs/screenshots/bellwater-mantle-pattern.png).
Press **G**, scroll to **Chime mantle** and choose **Craft** for
60 Weaving XP. If you’re wearing a Wake cape, remove it before you
equip the mantle from your satchel.

![Fern in the indigo Chime mantle beside Milo in the square](docs/screenshots/bellwater-mantle.png)

*The bellglass trim follows Fern’s shoulders. Compare the High preset
above with [the same view on Low](docs/screenshots/bellwater-mantle-low.png).*

The Wake cape lets you Ward a tick earlier. The mantle rewards a
later block. Watch for [Late ward mends 2](docs/screenshots/bellwater-late-ward.png)
in the final half second before a pulse. Press **3** during that window.
Fern [recovered from 8 to 10 HP](docs/screenshots/bellwater-mend.png)
when the Mireback hit. An earlier Ward still blocks damage.

### Combining bonuses in the Hollow

With Rainchord, a Dusk circlet, a Bracken guard and a Chime mantle
equipped, cast Spark twice. Ward the first two pulses. Wait until
the **Late ward mends 2** cue on the third, then press **3**.

![Two notes, two Wards and an incoming pulse in a 1024 by 600 window](docs/screenshots/bellwater-ensemble.png)

*Fern has two Rainchord notes and a charged circlet. A third Ward
readies Quick too. [Casting Spark](docs/screenshots/bellwater-ensemble-cast.png)
spends the notes and circlet charge. The Cairnweaver drops from 50 to
38 HP and Quick keeps its +6 bonus for the next move.*

### Workshop and shared goals

![Village activities showing badge ingredients and skill XP](docs/screenshots/bellwater-workshop.png)

*Fern has enough wood and ore for a badge. Scroll the list to see the
trade recipes, required materials and rewards.*

![The reed sprite glowing gold while guard is available](docs/screenshots/bellwater-sprite.png)

*The [reed sprite](COMBAT_DESIGN.md) signals its next pulse. The four-tick
guard window lasts one second at level 1.*

Open **B → Ferry bell** to contribute an alder board, copper rivets,
a restored fitting or the sprite’s chime. The village needs only one of
each. Follow the [workshop route](SKILL_PROGRESSION.md) to make the fitting.

![Fern at the landing with all four ferry parts fitted](docs/screenshots/bellwater-ferry.png)

*All four parts are installed. The [shared bell](TECHNICAL_ARCHITECTURE.md#shared-ferry-bell)
shortens the wait for depleted resources to return for everyone.*

### Exchange with another player

Stand beside another idle player and click the ground at their feet.
If you are too far away, the first click walks you closer. Click again
to invite them. The other player has 20 seconds to [accept or decline](docs/screenshots/bellwater-invite.png).

![Fern reviews the revised offer of one ore for two logs](docs/screenshots/bellwater-exchange.png)

Choose **1**, **5**, **10** or **All** and click one satchel stack.
You can offer materials, supplies or ferry marks. Each side must offer
a different item. Equipment stays with its owner.

Check both quantities and press **Confirm**. If [an offer changes](docs/screenshots/bellwater-revised.png),
both confirmations clear. The other player gets two seconds to check
the change before confirming again. You have one minute from acceptance.
Use **Cancel** or walk away to leave before settlement.

The village transfers both stacks together after both players confirm.
See the [receipt and new balance](docs/screenshots/bellwater-receipt.png).
Exchanges award no skill XP or quest progress.

### A shared village

![Fern and Milo talking beside the path with the clock and map visible](docs/screenshots/bellwater-chat.png)

*Press Enter to chat. Local speech fades above the speaker and reaches
six tiles. World messages reach every connected player. The small button
in the top right of the chat panel collapses it.*

In the current build, folded chat shows a count of new messages.
Hover for the Local and World counts. Press **Enter** or click the
button to reopen the panel. Folding it keeps your draft.

Open **Friends** to add someone who is online. Their name and map
marker turn green. Each row shows **Online** or **Away**. To correct
a slip, press **Undo** within eight seconds of removing a friend.
This works for the latest removal even if the friend is away. Your
list stays private. The [server](TECHNICAL_ARCHITECTURE.md#chat-and-friends)
saves no chat history. [Earlier Friends panel](docs/screenshots/bellwater-friends.png)
shows the layout before status labels and Undo.

Click the ground to return to walking after using the keyboard in
a panel. Holding a movement key while a Friends button has focus
keeps your character in place. The journal also blocks clicks
beside it. Close it with **J** to resume play.

The map shows the shared time and weather. One day lasts 24 real minutes.
Watch for birds, breaching fish and a passing sailboat. These details
are local to each client. Buildings fade when they block the camera.
Leaves, trunks and branches fade along the line of sight to your character.
Compare the [south path](docs/screenshots/bellwater-orbit-south.png),
[mine](docs/screenshots/bellwater-orbit-mine.png), [strongbox](docs/screenshots/bellwater-orbit-box.png),
[square](docs/screenshots/bellwater-orbit-square.png), [Starwell gate](docs/screenshots/bellwater-orbit-wall.png)
and [sunstone seam](docs/screenshots/bellwater-orbit-seam.png). You can still
click the visible trunk to gather. The faded area can look grainy.

![Fern on the crossing in evening rain](docs/screenshots/bellwater-rain.png)

*The distant hills beyond the water are scenery. Play stays within the
village, Bracken Rise, Starwell, Lowmere and Bellglass Hollow.
The [frame time measurements](docs/performance.md)
cover the [square](docs/screenshots/bellwater-square.png),
[riverbank](docs/screenshots/bellwater-shore.png) and
[Hollow](docs/screenshots/bellwater-cave.png) with eight players
connected to one village. Distant trees still have simple silhouettes.*

## Direction

The [design bible](docs/design-bible.md) sets the visual target for the
ferry landing and the timing of a first fight. Its opening illustration
is an AI-generated concept painting. The playable views in this README
come from running the game.

The [roadmap](DEVELOPMENT_ROADMAP.md) covers gear-specific animation, more shops,
connected regions and quest-gated dungeons. Larkcross is open for
exploration, [Linn’s survey](#the-long-measure) and
[workshop sales](#tamsins-window).
See the [world playtest checklist](docs/world-experience.md) for the
planned sign-in, exploration and progression tests.

### Story drafts

In [Where the Rain Stands](docs/stories/keeping/README.md), a square
of wet grass marks the floor of a vanished byre. This remains a
standalone design test. The [Millrace draft](docs/stories/millrace/README.md)
records the earlier idea behind [Iven’s second story](#a-knock-in-the-millrace).
The playable version includes a rare Heartwood roll.

### Account preview

![The empty Bellwater 1 test selector after encrypted connection verification](docs/screenshots/bellwater-login.png)

*The [isolated account pilot](docs/account-pilot.md) offers manual
sign-in or account creation for Bellwater 1. The test creates a fresh
character, gathers a log, then signs back in to the same server save.*

A [four-launch test](docs/account-pilot.md#four-separate-launches) restarts
the server between Godot processes. Fern returned with the same quest,
items, position and XP, even from a different client profile. Pip started
with an empty satchel. A [second test](docs/account-pilot.md#two-signed-in-players)
signs them in together. Fern adds Pip as a friend, Pip gathers a log,
and they watch each other move. They then switch profiles and sign
back in after server restarts. Both profiles are on one PC.

[Server tests](docs/account-pilot.md#saved-recovery-codes) also reset a
test account with a single-use code and check its quest rewards after
restart. A [second restore drill](docs/account-pilot.md#reopening-the-checkpoint-index)
checks the backup against a separate test database. It refuses an old
copy after a reset or an interrupted session. In a [process exit test](docs/account-pilot.md#the-village-process-exits-mid-harvest),
Fern kept her first quest reward and had to restart the unfinished willow
cut. When the process [exited before commit](docs/account-pilot.md#exiting-before-commit),
the original login and unclaimed quest survived. A retry paid the
reward once. There is no player recovery screen.

Only automated tests use the account screen. The ordinary local game
has no passwords and cannot host friends on other computers. No public
service is available.

Black Desert Online is a reference for natural 3D detail and animation
quality. Old School RuneScape is a reference for progression and practical
interface organization. Bellwater uses its own world, stories and layout.

## Saves and limits

Use `ws://127.0.0.1:8787/ws`. The server rejects `localhost` and browser
origins. Names are local slots without passwords. Keep the prototype on
loopback. Stop the server with Ctrl+C and make a private backup before
upgrading. Starting the current server upgrades save formats 1–27 to
**28**. Keep the older copy if you plan to play an earlier build again.

### Copy and restore a local village

With the server stopped, copy your local save to a new file in an
existing private folder outside the checkout. Use a new filename each
time. This example uses your home folder in PowerShell.

```powershell
go run ./server -save data/bellwater.db -copy-save "$HOME/Bellwater-before-upgrade.db"
```

To restore, make a **separate working copy** and launch that village.
Keep the backup untouched. Each command must succeed before continuing.

```powershell
go run ./server -save "$HOME/Bellwater-before-upgrade.db" -copy-save data/restored.db
if ($LASTEXITCODE -eq 0) { go run ./server -save data/restored.db }
```

The [copy command](server/copy.go) checks the database and the copied
bytes. It refuses a running server, account databases and existing
destinations. The destination filesystem must support hard links.
Only use trusted local saves. Copies contain the whole village.

## Network performance

The server plans movement with a [grid search](docs/performance.md#route-searches).
The [latest benchmark](docs/performance.md#shorter-queue-entries)
measured a median of 6.47 microseconds to plan a route along the east
road and 14.40 to reach the far corner of the Hollow on the same PC.
The server still checks each step against the character’s current access.

In a [16-player walking test](docs/performance.md#server-traffic), an
optional server update reduced JSON traffic from 85.95 to 16.42 KiB/s
per player. With eight players gathering and eight walking, it fell from
86.52 to 24.54 KiB/s. The test used Go clients on the Hollow map.
Godot requests compact updates after a full snapshot and
returns to full snapshots if an update falls out of sequence.
[Building the player list once](docs/performance.md#building-the-public-player-list)
saved 75 KiB of server allocations per tick with 16 players.
Changes to inventory, quest progress and combat can require
more data.

## Art and verification

These [combat checks](COMBAT_DESIGN.md#playfield-and-sound-checks) run
after the normal client import. They test input, contact ordering,
poses and sound generation.

```sh
godot --headless --path client --script res://tests/qa_battle.gd
godot --headless --path client --script res://tests/combat_check.gd
godot --headless --audio-driver Dummy --path client --script res://tests/combat_scene_check.gd
godot --headless --audio-driver Dummy --path client --script res://tests/qa_camera.gd
godot --headless --path client --script res://tests/motion_check.gd
godot --headless --path client --script res://tests/gather_check.gd
godot --headless --path client --script res://tests/work_check.gd
godot --headless --path client --script res://tests/stride_check.gd
godot --headless --path client --script res://tests/reaction_check.gd
godot --headless --path client --script res://tests/ground_check.gd
godot --headless --path client --script res://tests/victory_check.gd
godot --headless --path client --script res://tests/transition_check.gd
godot --headless --audio-driver Dummy --path client --script res://tests/combat_audio.gd
```

The [villager](client/assets/characters/README.md) has a 16-joint skeleton
and animated walking, idle and work poses. It currently has one body and
hairstyle with color variations. Clothing can intersect at extreme angles.

![Fern mining a russet ore seam with Milo nearby](docs/screenshots/bellwater-ore.png)

*Fern mines russet ore after her first woodcutting reward.
[See Fern and Milo beside the alder before harvest](docs/screenshots/bellwater-alder.png).*

Each harvestable [alder](client/assets/nature/harvest.gd) has 2,940
wind-animated leaves. Harvested nodes show a cut stump or scattered
rock until the server reports regrowth.
The [material library](docs/materials.md) includes 33 ambientCG texture maps
by Lennart Demes under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
The goal is a richly detailed, realistic world with expressive people and
animated surroundings. [Historical low-poly baseline](docs/screenshots/bellwater-baseline.png).

To run the client and integration checks from PowerShell with Godot on PATH,
use the following after import.

```powershell
godot --headless --path client --script res://assets/materials/check.gd
godot --headless --path client --script res://assets/characters/check.gd
godot --headless --path client --script res://tests/run_tests.gd
$env:GODOT_BIN = (Get-Command godot).Source
$env:BELLWATER_CLIENT_TEST = '1'
go test ./server -run 'TestGodotPeer|TestClientLoop' -count=1 -timeout 20m -v
```

For a shorter check, keep the two environment variables above and run
the playfield fights. The first starts two clients and compares every
contact. The second takes on the Glimmer moth and Mireback in sequence.
The observer test checks both views after closing the journal and
reconnecting. The defeat test drops the spectator between pulses
and checks that the final hit stays where the fight ended.

To test the clothier’s trail, the two-client encounter and canceled sales, run

```powershell
go test ./server -run 'TestClientLoop/(millrace|shopreceipt|tamsin)' -count=1 -timeout 5m -v
```

The full run includes `TestClientLoop/checks` for the standalone
client suite, gathering, keyboard input and the local selector.
`TestClientLoop/poses` runs 13 checks of the animated skeleton,
including bridge crossings and stops just before a harvest.
Targeted runs import the client and verify its collision map first.
The [crowded village check](docs/performance.md#large-village-snapshots)
also runs the client decoder on a large server frame when these
environment variables are set.

```powershell
go test ./server/game -run '^TestCrowdedJournalFrame$' -count=1 -v
go test ./server -run 'TestClientLoop/alder' -count=1 -timeout 3m -v
go test ./server -run 'TestClientLoop/(panels|field|observer|defeat)' -count=1 -timeout 8m -v
```

The [audio tests](server/client_test.go) use Godot's silent driver.
They exercise thirteen scripts for river ambience, music, walking,
workshop gestures, gathering and creature warnings. These new cues
are still being tested separately from the live game. The checks
measure timing and signal levels. A listening pass remains open.

```powershell
go test ./server -run 'TestClientLoop/audio' -count=1 -timeout 5m -v
```

For the original 15 skills, all four ferry deliveries, two event choices
and a trade from a fresh character, run the extended checks.

```powershell
$env:BELLWATER_FULL_TRADES = '1'
go test ./server -run 'TestClientLoop/(workshop|events|market|gear|ridgegear|mantle|rainstaff|ensemble|idle|outfit|tamsin)' -count=1 -timeout 16m -v
Remove-Item Env:BELLWATER_FULL_TRADES
```

The rare equipment test starts with fixed materials and skill XP in
a disposable save. A second client watches the outfit change. The
[server tests](server/game/rare_gear_test.go) check the roll boundaries
and interrupted work separately.

```powershell
go test ./server -run 'TestClientLoop/raregear' -count=1 -timeout 6m -v
```

For real frames, set `BELLWATER_CAPTURE` to a new absolute PNG filename
before running the Go tests. The scene test saves the connected players
there and adds `-alder.png`, `-ore.png`, `-journal.png`, `-workshop.png`
`-sprite.png`, `-chopping.png`, `-willow.png`, `-fishing.png`, `-glimmer.png`
`-mire.png`, `-title.png`, `-guide.png`, `-friends.png` and `-chat.png` beside it.
The rendered valley and sky tests save `-valley.png` and `-sky.png`.
The [camera test](tools/tests/orbit_loop.gd) saves `-orbit-wall.png`,
`-orbit-seam.png`, `-orbit-square.png`, `-orbit-box.png`, `-orbit-south.png`
and `-orbit-mine.png` for inspection.
The guide adds `-guide-trader.png` and `-guide-gear.png`.
The strongbox check saves `-strongbox.png`, `-bank.png` and `-stored.png`.
The combined gear check saves `-ensemble.png` and `-ensemble-cast.png`
at 1024×600. Its [setup](server/ensemble_test.go) earns all four pieces.
The Rainchord check adds `-rain-shop.png`, `-rain-staff.png`,
`-rain-walk.png`, `-rain-notes.png` and `-rain-win.png`.
The [idle check](tools/tests/idle_loop.gd) saves `-idle-trader.png`,
`-idle-stretch.png` and `-idle-carry.png`.
The mantle check saves `-mantle-pattern.png`, `-mantle.png`, `-mantle-low.png`,
`-late-ward.png` and `-mend.png`.
The exchange check saves `-invite.png`, `-revised.png`, `-exchange.png`
and `-receipt.png`.
The side story check saves `-colours.png` and `-dyebook.png`. The visit to
Iven adds `-iven.png`, `-clothier.png`, `-madder.png` and `-kingfisher.png`.
The skiff route adds `-shoals.png`, `-soundings.png` and `-soundings-done.png`.
The Lowmere route adds `-lock.png`, `-pass.png`, `-marsh.png`, `-lowmere.png`
and `-hills.png`. Harvesting in Lowmere adds `-yew.png`, `-shale.png`,
`-myrtle.png`, `-eel.png`, `-stored-yew.png`, `-shale-sale.png`,
`-coldlight.png`, `-coldlight-done.png` and `-hollow-sealed.png`.
The [town route](tools/tests/lowmere_loop.gd) saves `-east-road.png`,
`-larkcross.png`, `-belfry.png` and `-market-street.png`.
The [tower story](tools/tests/soundings_loop.gd) uses `-measure-tower.png`,
`-measure.png` and `-measure-done.png`.
The rare-pattern route adds `-rare-patterns.png`, `-rare-front.png`,
`-rare-cape.png` and `-rare-pulse.png` from the fixed test supplies.
The [market test](tools/tests/market_loop.gd) adds `-town-sales.png`,
`-tower-orders.png` and `-tamsin.png`. The [playfield fight](tools/tests/field_loop.gd)
adds `-field-spark.png`, `-field-ward.png` and `-field-finish.png`.
The [Hollow test](tools/tests/hollow_loop.gd) saves `-hollow-gate.png`,
`-hollow-fade.png`, `-hollow-wall.png`, `-hollow-pillar.png`, `-hollow.png`,
`-toll.png`, `-echo.png`, `-aftertone.png`, `-counter.png` and `-weaver-loot.png`.
The ninth story adds `-chord.png`, `-chord-fitting.png` and `-chord-done.png`.
The eastern route adds `-bracken.png`, `-lantern.png`, `-starwell.png` and `-rowan.png`.
The fifth story adds `-starlight.png`, `-veilfin.png`, `-rush.png`, `-thread.png` and `-dace.png`.
The optional [performance checks](docs/performance.md) save `-square.png`,
`-shore.png` and `-cave.png` on High, plus `-square-low.png`, `-shore-low.png`
and `-cave-low.png` on Low.
The gear routes add `-outfit.png`, `-cape.png`, `-staff-walk.png`,
`-tidebrand-walk.png`, `-ridge-patterns.png`, `-ridge-gear.png`
and `-charged.png`. Extended checks add
`-ferry.png`, `-event.png`, `-trader.png`, `-staff.png`, `-patterns.png`
and `-coat.png`. Use a fresh
filename for each run. Tests use temporary villages and leave your
own save untouched.

### Test a local Windows build

To check a **trusted local build** on Windows, extract the ZIP and run
the following from the matching source checkout. Set the folder to the
one containing `Bellwater.exe`, `Bellwater.pck` and `Village.exe`.

```powershell
$env:BELLWATER_TEST_PACKAGE = (Resolve-Path ./Bellwater).Path
try {
    go test ./server -run '^TestWindowsPackage$' -count=1 -v
} finally {
    Remove-Item Env:BELLWATER_TEST_PACKAGE
}
```

This [headless test](server/package_windows_test.go) runs two release
clients and a village with temporary settings and a fresh save. It checks
movement, harvesting, quest XP and recovery from an offline copy.
While Fern finishes the first story, Pip walks to the Larkcross tower.
After recovery, Pip must return at the tower with no rewards or open gates.
After the restore it checks all three gates and attempts to enter Lowmere
without the required story. The village must refuse that move.
The current source test expects local mode, eleven journal entries,
19 skills and the expected dye locks. The test switches to compact
updates and back to full snapshots with the same XP and items. Test the
launcher and graphics separately using the [play guide](docs/windows.md).

The test earns access to Lowmere in a second village through ordinary
server actions. A release client accepts the eighth story and cuts bog yew.
After another restart, the server must report that objective, the yew
and the character’s Woodcutting XP. The incomplete story must still
block entry to the Hollow. A third village starts with a completed
format 21 save. A release client walks through the gate, then the test
restarts the server and checks the saved position and creature access.

[Status](CURRENT_STATUS.md) · [Roadmap](DEVELOPMENT_ROADMAP.md) ·
[Design](GAME_DESIGN_DOCUMENT.md) · [Architecture](TECHNICAL_ARCHITECTURE.md)
· [Research](RESEARCH_AND_ANALYSIS.md)

Development defaults to paused. An explicitly authorized continuous run
continues across checkpoints until an owner stop or a revoked session.
See [the working agreement](AGENTS.md).
