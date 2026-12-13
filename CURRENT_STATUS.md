# Bellwater • current status

**Local multiplayer prototype.** Continuous work requires an explicit owner
assignment. Default to paused otherwise. A stop or failed session check
takes priority. This document cannot authorize development.

[Run locally](README.md#play-locally) · [Roadmap](DEVELOPMENT_ROADMAP.md) ·
[Design](GAME_DESIGN_DOCUMENT.md) · [Protocol](TECHNICAL_ARCHITECTURE.md)

## Playable today

Bellwater is a classless human sandbox in development. The current build
is local only. Gathering uses skill-only timing, visible interruptible
progress and level-gated resource tiers. Larger regions and Windows delivery
for separate PCs remain on the [roadmap](DEVELOPMENT_ROADMAP.md).
The [Windows package](docs/windows.md) is for a local playtest on one PC.
The unsigned ZIP has no public release. The last two-client extraction
check was reported at 7b9a09e. The Windows export combining Larkcross
and UI revision 7d14bbe passed
the [two-client runtime test](server/package_windows_test.go). The test
ran the release binaries directly with temporary settings and a new
loopback save. Fern finished the first quest and kept the same inventory,
position and 20 Woodcutting, 20 Mining and 10 Crafting XP after a server
restore and attempted replay. Pip walked to Larkcross and returned
to the tower steps after the restore with no rewards and all three
gates still locked. The 7b9a09e ZIP also passed the two-player test after
extraction, including motion fallback, Lowmere and Hollow entry.
Older local copies do not update when the source changes.

The [Windows launcher](docs/windows.md#switching-versions) now checks that
its own server started and copies an existing offline save once per game
revision. The [launcher test](tools/windowslauncher/main_test.go) uses
stand-in programs to simulate a busy port, successful startup and an
existing backup. The earlier extraction check predates this change.
The ordinary local build has no credential entry or public listener.

The [offline copy command](README.md#copy-and-restore-a-local-village)
can back up a stopped development village and restore it under a new
filename. The Windows test used the updated journal and format 27
server to do both operations before rejoining the restored save.
The server reported local mode, 19 skills, ten stories, a locked
Kingfisher blue and matching progression across compact and full updates.
The restored village still had all three gates locked for Fern. The
server rejected a direct order to move to the southern bridge.
In a second village, the Windows client accepted **The Cold Light Below**
and cut bog yew. One log, 265 Woodcutting XP and the first objective
survived a server restart. The unfinished story left Bellglass Hollow
closed. A third village started with a format 21 save and a completed
story. The release client walked to (37,23) inside the Hollow. Another
restart preserved the position, access, inventory and XP.
The [copy tests](server/copy_test.go) cover a live database lock, a
partial write, a destination collision, mode mismatch, migration and
independent play after restoring a character with two unlocked colours.

DEV-007 adds an [isolated account pilot](docs/account-pilot.md). The
playtest reports local mode and Bellwater 1. Only the WSS test harness
allows registration or sign-in. Its [empty selector](docs/screenshots/bellwater-login.png)
appears after transport and world verification. It uses separate saves
and generated test inputs. Each launch requires an explicit choice.
[Four separate processes](docs/account-pilot.md#four-separate-launches)
checked the blank selector after every restart. Fern finished the first
story and returned to (14,8) with one log, one ore and 20 Woodcutting,
20 Mining and 10 Crafting XP. A fresh account started empty in the
same profile. A second client profile restored Fern from the same local
server database. [Four further launches](docs/account-pilot.md#two-signed-in-players)
checked two players online at once and then returning on swapped profiles
after restarts. Fern kept Pip on her list at (17,8). Pip returned at
(12,8) with 10 Woodcutting XP, one log, an empty list and an available
first story. Neither profile contained either generated test password.
This remains editor QA on one computer.
[Recovery tests](server/recovery_test.go) exercised optional saved codes
on encrypted loopback. Two concurrent uses produced one reset. A failed
transaction preserved the previous login and code. A restart kept quest
completion and inventory. The local build rejects these commands.
For the account restore drill, the test held the latest stopped
village’s SHA-256 digest in memory. It rejected the pre-reset backup,
restored the current copy and denied the old password and spent code.
A [second drill](server/checkpoint_test.go) closed and reopened a
separate index database between backups. The new password, inventory
and XP survived. A concurrent opener and a resume after an interrupted
run both failed.

In a [separate process test](server/interruption_test.go), the village
exited during a willow cut after a password reset and the first quest.
The supervising test still held the index lock. It validated the working
file and prepared a new checkpoint. The old backup, old password, spent
code and second quest claim all failed. Fern kept 20 Woodcutting,
20 Mining and 10 Crafting XP. Restarting the cut earned 25 Woodcutting XP.
Two more runs [interrupted a write before commit](docs/account-pilot.md#exiting-before-commit).
One staged a password reset and one staged the first story reward.
In each case the original login, unused recovery code, completed tasks
and both gathered items survived. A retry granted the reward only once.
Both processes ran on the same PC. Losing the supervisor or the machine
still requires a separate recovery plan.

The desktop client has [two connected villagers](docs/screenshots/bellwater-villagers.png),
click movement, gathering, fishing, foraging, a scrollable inventory and
skill panel, [quest journal](docs/screenshots/bellwater-journal.png) and
reconnect. Characters have skinned animation and PBR clothing. There is one
base body and hairstyle. Extreme poses may show clothing intersections.
The alders have wind-animated foliage and the ore uses textured stone
with copper seams. The terrain pass from e775772 adds textured ground,
moving grass, clouds, lighting and refractive water. The buildings pass
from 3e5cdd8 adds timber framing, slate roofs, lamps, bridge railings,
fences and village landmarks. The forest now uses animated leaf cards,
bark textures and instanced broadleaf trees, conifers and shrubs.
Four [graphics presets](docs/performance.md) adjust render scale, shadows,
grass and lighting. Measurements include the distant landscape in
clear daylight and a rainy night, plus a separate eight-player run
with the HUD on one GPU. The horizon is scenery.

The [eleven permanent quests and 19 independent skills](SKILL_PROGRESSION.md)
share one character. Successful actions advance only active quests.
Completion and all quest XP commit together. Save format 29 migrates
formats 1 through 28. Existing quests, equipment, items, timers and XP
survive. Back up the database while the server is stopped before upgrading.

DEV-026 adds [A Colour for the Crossing](README.md#a-colour-for-the-crossing).
After the survey, earn Kingfisher blue by gathering sage, tending flax
and weaving cloth. Both this route and the reed duel can be active.
Click [Iven’s window](docs/screenshots/bellwater-iven.png) to buy or
wear a colour. The [dye book](docs/screenshots/bellwater-clothier.png)
keeps unlocked colours. Clothes worn over the dyed fabric still show.

Press **B** for [Village activities](docs/screenshots/bellwater-workshop.png).
The workshop, badge controls, nine trade recipes and timed reed sprite
encounter are playable. Press **Space** while the sprite glows gold.
Use **J** to read the journal. The client integration from 82656dc
also combines simultaneous XP and item notifications.

DEV-006 adds the [shared ferry bell](TECHNICAL_ARCHITECTURE.md#shared-ferry-bell)
to the village. Use **B → Ferry bell** to see who fitted each part.
Completing the project shortens new resource waits to six seconds across
the village. Existing timers run to their original deadlines.

DEV-013 adds [timed work](docs/screenshots/bellwater-chopping.png),
[willow](docs/screenshots/bellwater-willow.png), tin, perch and sage.
Progress and the target are visible to other villagers. Only the matching
skill changes gathering duration.

UI-01 puts one collapsible panel under the round map. **F1–F4** open
Bag, Gear, Skills and Quests. Pressing the active key again folds the
page. Gear has nine usable slots. Skills scrolls through all 19 skills.
Quests links each story to its journal entry. The [layout tests](client/tests/test_hud_layout.gd)
check five viewport sizes from 1024×600 to 3440×1440. This layout
postdates the earlier ZIP playtest and the existing captures.
The journal shows a bar and count for each objective. Rewards have
their own lines. Item tooltips include exact stack counts.

DEV-014 adds [Glimmer moth and Mireback](COMBAT_DESIGN.md#creatures-of-the-crossing)
encounters. Press **M** or click either creature. Quick, Power, Ward and Spark
train Attack, Strength, Defence and Magic on victory. [Playfield controls](README.md#creatures-of-the-crossing)
let you fight by clicking the opponent and pressing Space to Ward.

DEV-015 adds [Nella Vey’s shop](docs/screenshots/bellwater-trader.png).
Sell one item at a time from 25 kinds of goods. Spend 12 marks on the
[Reedglass staff](docs/screenshots/bellwater-staff.png). Equipping it
adds two damage to Spark. The staff appears in the hand and Gear tab.
Open [Gear crafting](docs/screenshots/bellwater-patterns.png) with **G**.
Thirteen workbench patterns combine across slots. The coat, cape and boots
change the colors of existing skinned surfaces. The hand item, gloves
and amulet attach to bones. Everyone sees the [coat](docs/screenshots/bellwater-coat.png).
The badge has no separate model. The cape obscures most of the amulet
from the front. The two staves and Tidebrand have distinct carry
poses for idle and walking. Garment cuts and more animations are pending.

DEV-018 opens on a [local name selector](docs/screenshots/bellwater-title.png)
with an original 36-second instrumental loop and mute button. Press **H**
to replay the [skippable guide](docs/screenshots/bellwater-guide.png).
All seven pages fit their text, including selling loot and equipping
items. Closing the window stops the theme and allows an audio mix to
finish before exiting. The separate **Sound** setting controls seven
original effects for work, trade and skill progress.
Opening Village activities folds the chat to keep its controls clear.

DEV-019 and DEV-020 add a server clock, weather, scenery checks, keyboard
travel and running. The map clock, sky and weather follow live snapshots.
Birds, jumping fish and a sailing punt are local scenery. Houses fade
when they obstruct the camera. A cool fill light helps on cloudy nights.
Zoom in close and hold **F** for a [view above the trees](docs/screenshots/bellwater-sky.png).
Walk with WASD or arrows, click the map or ground and switch pace with
the button beside the map. Skill tooltips now show resource unlocks.

DEV-021 adds [chat and overhead speech](docs/screenshots/bellwater-chat.png)
and [green friend markers](docs/screenshots/bellwater-friends.png). The
server keeps friend choices private across logins and stores no chat history.

DEV-022 has three [optional server events](TECHNICAL_ARCHITECTURE.md#optional-events)
with persistent offers, dismissal and one randomly chosen gift. They
do not award XP. Choose **Take part** or **Not now** on the
[event card](docs/screenshots/bellwater-event.png).

DEV-023 extends the map from 21 to 33 columns. The east road reaches
[Bracken Rise](docs/screenshots/bellwater-bracken.png). A fourth story,
[A Lantern for the Ridge](docs/screenshots/bellwater-lantern.png),
opens Starwell for one character. Rowan, heather, dace and sunstone
each require level 3 and grant 45 XP. The ridge is a small outdoor
area. A continuous drystone wall marks the boundary. Look for red berries
on [rowan](docs/screenshots/bellwater-rowan.png) and amber crystals at the seam.
The first underground room lies beyond Lowmere. Cities remain planned.

DEV-024 adds the [Veilfin](docs/screenshots/bellwater-veilfin.png)
and the fifth story, [A Thread of Night](README.md#a-thread-of-night).
Only characters who have opened Starwell can engage. A successful
technique earns 45 XP in its skill on victory. Practice and loot are
repeatable. The story reward is permanent. The Veilfin now shows spotted
upper fins over a softer mosaic and amber crystals stand clear of the
rock. [Night capture](docs/screenshots/bellwater-starlight.png) uses a
clear sky at 22:00. The [view from the fence](docs/screenshots/bellwater-orbit-wall.png)
now stays clear through scenery leaves. The ridge wall has alternating
flat stones along its top.

DEV-025 adds [two ridge patterns](README.md#gear-from-the-ridge).
The Dusk circlet charges Spark after a successful Ward. The Bracken
guard protects against the first missed pulse of a fight. Both attach
to the character rig. The guard arm moves forward while walking and
the guard disappears during gathering.

DEV-008 adds a [strongbox](README.md#leave-supplies-at-the-cottage) at
the west cottage. Only the character using the chest receives its
balances. Transfers move supplies, marks and spare gear without XP.
Local names still offer no protection against someone else on the
same computer using the same name. The chest is easiest to see from
the north. Satchel and Strongbox scroll independently. The shop and
workbench count stored equipment toward each character’s one-copy
limit.

DEV-008 also adds [player exchanges](TECHNICAL_ARCHITECTURE.md#player-exchanges)
to the [running game](README.md#exchange-with-another-player). Two
neighbours can exchange materials, supplies and marks. Both must
confirm the latest offers. Invite a player by clicking their tile.

DEV-027 adds [optional motion updates](TECHNICAL_ARCHITECTURE.md#optional-motion-updates)
to the server. Connections start with full states. Go clients tested both
modes together over local WebSockets and the isolated account pilot.
The Godot client opts in after a full snapshot and returns to full
states for the rest of the connection on a rejected motion update.
The [walk test](client/tests/motion_loop.gd) verified compact updates
before and after a reconnect. The [account test](tools/tests/account_loop.gd)
also checked them after registration and a fresh sign-in.

DEV-028 adds [Beneath the Ferry Wake](README.md#beneath-the-ferry-wake).
On the survey branch, cook stew, build a skiff, chart the eastern shoals
and defeat Mireback. The skiff remains a reusable navigation tool.

DEV-029 opens the [pass to Lowmere](README.md#the-pass-to-lowmere)
for each character who finished that story. A second bridge links the
two banks. Both banks and the gate have 351 walkable tiles in total.
The story grants the same access to returning players without another
claim.

DEV-030 adds [The Cold Light Below](README.md#the-cold-light-below).
Four new sites require level 4 in their respective skills. Each gives
70 XP per harvest and sells for eight marks. The story grants 70 more
XP once in each skill. A player can keep or sell the items at any
stage of the story. Completion opens the eastern gate, even if the
character finished the story before the gate was added.

DEV-031 adds [Bellglass Hollow](README.md#bellglass-hollow) beyond the
eastern bank. The passage and cavern add 71 walkable tiles. Three
consecutive Wards against the Cairnweaver prepare a stronger Quick.
The server awards 65 XP per successful technique on victory, one
Bellglass chitin and a 1 in 625 chance of a Star opal.

DEV-032 adds [The Ferryman’s Chord](README.md#the-ferrymans-chord).
Win a fight with a counter and restore a bell fitting for a one-time
reward of 40 Attack, 40 Defence and 55 Restoration XP.
The camera fades the roof on entry, moves closer near solid rock and
fades individual pillars. The [live test](tools/tests/hollow_loop.gd)
now checks two views from (37,23) that used to hide Fern. With the
surface normals corrected, the ribs catch the light as the shell
changes from gold to blue to violet.

DEV-033 adds the [Chime mantle](README.md#the-chime-mantle).
The ninth pattern uses chitin and a bell fitting. A Ward in the
last two ticks of a pulse heals up to 2 HP. It shares the cape slot
with the Wake cape. The bonus lasts only for the current encounter.

DEV-011 adds five idle gestures to players and traders. The
[live check](tools/tests/idle_loop.gd) observed both traders and clicked
a staff in the satchel during Orla’s stretch. Orla lowered her hands,
carried the staff and walked away. The same run covered both mantle
views, the three Hollow beats, motion, two players and gathering.
The workbench wraps long effects and the mantle has wider silver stitching.

DEV-034 adds the [Rainchord staff](README.md#rainchord-staff) to Nella’s
counter. It costs 54 ferry marks. Each third Spark gains 6 damage.
The staff stays equipped after logout. Unspent notes disappear.

DEV-035 extends the east road through [Larkcross](README.md#larkcross).
The town adds 262 open tiles. The streets meet at (44,8) and the
bell tower steps face the road at (41,11).
Headless checks cover the shared clock, clear streets, building heights,
lanterns and camera fading. The village spire now tapers upward. The
north square has continuous cobbles. Rendered views and updated frame
times are pending. Existing captures predate those changes.

DEV-036 adds [The Long Measure](README.md#the-long-measure) after the
frame. Workshop practice and survey rewards stay separate. Completing
the story leaves the board and rivets in the bag.

DEV-037 adds [Tamsin Rill](README.md#tamsins-window). She buys three
workshop goods from anyone. A character who has completed the survey
can also sell crest plates, reed chimes and restored bell fittings.
The journal now supports keyboard selection with Up, Down and Enter.
Bag updates preserve the focused item and scroll position.

DEV-038 adds [four optional patterns](README.md#rare-materials-at-the-workbench)
after the Chime mantle in **G**. Each uses one rare material. You can
exchange the material, craft one piece, wear it or keep it in the
strongbox. No story needs a rare drop.

DEV-040 adds [A Knock in the Millrace](README.md#a-knock-in-the-millrace)
and the Racehob. Completing Iven’s colour story opens the new journal
entry. Discovery belongs to each character. The creature rests for
everyone after a victory. Traders turn towards visitors and speak
overhead. Iven offers a clue for the current stage of the story.

## Verification

- The [Millrace route](tools/tests/millrace_loop.gd) used two headless
  clients. The field guide showed the first step after acceptance.
  Fern discovered the den, saw the rhythm and odds, won with Spark and
  Ward and completed the story. The patched cloth, basket, XP and loot
  survived reconnect. Milo saw the same knocks and rest period but kept
  his own unresolved trail. [Migration checks](server/millrace_test.go)
  cover both save modes, two restarts and denied repeat claims.
- In the [market test](tools/tests/market_loop.gd), another harvest
  canceled the walk to sell a log. Nella said nothing about the extra
  wood. The next sale produced one thank you. [Three-player tests](tools/tests/qa_receipts_test.go)
  also checked failed writes and receipts after rejoining.
- The [crowded frame check](docs/performance.md#large-village-snapshots)
  measured 33,288 bytes for a character with 50 private friends
  in a village with five fights and eleven harvests. Godot parsed
  the full frame and accepted a padded version of exactly 65,536
  bytes. One byte more failed the size check.
- The [contact audio check](client/tests/combat_contact_audio.gd)
  passed 18 timing cases and compared a spectator at one, five
  and eight tiles. Preparing 20 clips took 252 blocks and 229,320
  bytes of sample data. The full silent suite now covers thirteen
  scripts. The new timing and distance controls await a live
  connection. Existing game sound and mute still passed.
- [Two connections](tools/tests/social_loop.gd) verified immediate
  Undo, Undo after confirmation and Undo while a friend was away.
  The returning friend regained a green name and map marker and saw
  no reciprocal entry. [Server checks](server/game/social_test.go)
  covered rollback, privacy, expiry and disconnect. At four window
  sizes the [input test](client/tests/qa_battle.gd) observed one add
  after immediate Undo. Held **D** sent no steps from the focused
  Friends tab. Clicking the world returned control to the player.
- [Street checks](client/tests/qa_streets.gd) sampled six paths at
  three heights. The closest mesh was 0.30 m from the centre line
  at the village doors. [Server routes](tools/tests/qa_progress_test.go)
  checked both walking and running through those paths and stopped
  at the counter.
- Two clients verified [defeat and reconnect](client/tests/qa_observer.gd).
  The spectator rejoined during the fight, saw all five contacts
  once and kept the final number at the moth. Both inventories and
  XP totals stayed unchanged. [Rollback tests](tools/tests/qa_progress_test.go)
  cover simultaneous movement and victory, followed by a separate
  quest claim and gate unlock.
- The [sound checks](server/client_test.go) measured 42 travel contacts,
  39 workshop contacts and 14 warning openings. The [fishing check](client/tests/gather_audio.gd)
  now waits for the playback signal with a wall-clock deadline. Three
  runs finished the release in 118–179 ms. The new generators still
  need connections in the live scene and a listening pass.
- [Shop receipts](TECHNICAL_ARCHITECTURE.md#merchant-receipts)
  now accompany committed orders. [Two players](server/game/market_test.go)
  sold at separate counters on the same tick. Each saw only their
  own receipt. A failed save, cancellation and same-tick reconnect
  returned none. [Live orders](server/tamsin_test.go) passed on
  both local and temporary account connections. Trader dialogue
  is still awaiting client integration.
- [Creature warnings](client/scripts/combat/tell_overlay.gd) now
  count down at the target. The live playfield check follows the
  moth's position, verifies the shield after Ward and waits for the
  Spark and finishing numbers to appear in view. The strongbox and
  exchange use the same button and slot styling. Tab enters an open
  counter from the world. Empty worn slots show item outlines.
- [Movement](client/tests/stride_check.gd) and [work](client/tests/work_check.gd)
  passed 13 and 36 checks. They cover turning, changing pace, carrying
  different equipment, kneeling to forage and standing at the bench.
  The [reaction test](client/tests/reaction_check.gd) passes 22 pose
  checks in isolation. The two-client fight also verifies the reactions.

- [Fixed materials](server/rare_gear_test.go) in a format 27 test village
  covered a two-player exchange, four crafts, storage, equip and two
  server restarts in local and test account modes. [Rule tests](server/game/rare_gear_test.go)
  checked both roll boundaries, a low skill, cancellation on the final
  tick, failed writes and combat effects. The 16-player test with
  ten simultaneous impacts now peaks at 29,352 bytes.
  Ten live headless routes passed together after waiting for the gear
  page to finish laying out before clicking. They included both field
  routes, the coat, ridge pieces, mantle, rare pieces, Rainchord,
  strongbox, Tamsin and the earned outfit. A second client saw the
  four rare pieces equipped. The first Mireback pulse took Fern from
  16 HP to 12. No production drop rates changed.

- Twelve live headless routes passed together. They covered both
  playfield fights, [spectator reconnect](client/tests/qa_observer.gd),
  Rainchord, Lowmere harvests, the Hollow counter, combined bonuses,
  motion updates, Veilfin, the village scene, gathering and the four
  combat techniques. The duel tests set the headless viewport after
  startup so a 64×64 dummy window cannot distort pointer targeting.

- [Interaction checks](client/tests/combat_check.gd) passed 362 cases.
  At four window sizes, the [two labels](client/tests/combat_scene_check.gd)
  stayed apart even with their targets projected within a pixel.
  The first move after reconnect worked on a reused tick. Duplicate
  input on that same tick stayed blocked. The smallest move tiles
  measure at least 46 pixels with a 14-pixel minimum key font.
  The [camera test](client/tests/qa_camera.gd) measured terrain
  clearance and 250 skinned sole vertices. At both window sizes, all
  264 views cleared the ground by at least 0.63 m. The moving Hollow
  turn cleared it by 1.46 m. Power kept both wrists in all 90 close
  samples after the elbow and reach changes.

- The [ground checks](client/tests/ground_check.gd) sample idle,
  equipped and working poses and both bridge decks. The deepest
  measured running step went from 172 mm below the planks to 1 mm.
  A last-tick stop left zero frames of the finishing pose. The server
  identifies the successful player when two people target one tree.
  Both clients [tested the same alder](tools/tests/alder_race.gd).
  Milo stopped after 11 of 12 ticks. On regrowth both workers stayed
  until the end. In each round both clients showed only the winner
  finishing. One wood and 10 Woodcutting XP went to that character
  alone. The next frame cleared the result.

- [Gathering motion](client/tests/gather_check.gd) passed 83 checks
  covering chop, mine, fish, line tension, observers and interruption.
  Swing spacing follows the server window. The new poses add no
  speed bonus. Live sound and rendered review are separate checks.

- [Market rules](server/game/tamsin_test.go) cover a canceled walk,
  a disconnect, switching counters, a failed write and duplicate
  commands. [Two players](server/tamsin_test.go) saw different offers.
  Only the seller received eight marks. Her stock, XP and position
  survived a server restart in both local and test account modes.
  The [live route](tools/tests/market_loop.gd) sold a board at the
  counting house, claimed the tower reward, sold a crest plate and
  rejoined with eight marks. Nella offered the correct stock on return.
  The shop, tower, town, village market, strongbox, social, scene
  and both playfield routes passed in the same headless build.

- In the [two-client playfield test](tools/tests/field_loop.gd) Fern
  won with clicks, Shift, Ctrl and Space. Fern and Milo saw the same
  six contacts in order, including a missed block, a successful Ward
  and the finishing hit. The sound signal fired once per contact.
  Both clients also tracked Fern's recoil, block and final Power
  pose. Milo showed none of these reactions. The [server forecast](server/game/pulse_test.go)
  gives the next unwarded damage to both players. A visual knockout
  warning still needs client work.
  Fern gained one dust and 10 XP each in Attack, Strength, Defence and
  Magic. Milo gained neither loot nor XP. A second route beat the
  moth and Mireback without using the move buttons.

- [Combat motion](client/scripts/world/combat_motion.gd) passed 80
  checks of foot placement, transitions, Ward and equipment variants.
  [Independent server checks](tools/tests/qa_battle_test.go) passed
  twelve runs covering cancellation, failed victory saves, hit order
  and private rewards. The gathering check intermittently reported
  two audio objects at exit on the previous and current client.
  The finishing splash passed. The final pose, sound mix and
  rendered review are still open.

- The [tower test](server/measure_test.go) migrated a format 26 save
  in local and account modes. Running from (14,8) to (16,8) counted
  the bridge. The [client](tools/tests/soundings_loop.gd) selected
  the tenth story, made both parts and reconnected at the tower.
  The claim raised Carpentry and Smithing from 15 to 40 each and
  Navigation from 0 to 20. A second reconnect kept those totals.
  The other player stayed locked. The server refused a second claim.

- [Playfield input](client/tests/qa_battle.gd) and [combat sound](client/tests/combat_audio.gd)
  were tested headlessly with the compact HUD. At both 1024×576 and
  3440×1440, a click engaged the moth once and a double press of **1**
  issued one Quick. A click in an ongoing duel now issues Quick.
  The sound generator passed 256 requests, the four-voice limit, mute
  and shutdown in isolation. The live test checked the connection
  with a silent audio driver. Pressing **1** over the open journal
  leaves the moth unharmed. At four sizes, the client sent no
  movement or combat orders from held keys or clicks beside the
  open journal. **Shift** plus a click sent one Power after closing it.
  The [design bible](docs/design-bible.md) sets the playtest goals.

- DEV-039 added [ordered combat impacts](TECHNICAL_ARCHITECTURE.md#confirmed-impacts).
  Four fights resolved eight contacts in one tick. All sixteen players
  saw them in the same order. At DEV-039 the largest frame was 26,253 bytes.
  [Two clients](server/monster_test.go) received the same final Spark.
  The reward went only to its caster. Failed saves discarded the hits.
  The new presentation remains in development and the earlier Windows
  export predates the impact field.

- [Broadcast checks](server/game/broadcast_test.go) matched 480 complete
  JSON frames against individual snapshots. A queued frame still described
  the original harvest after the player left. Sixteen connections received
  all 768 updates per traffic sample in full and compact modes. In the
  mixed run the slowest interval reached 320 ms under concurrent load.
  Shared player lists saved [75 KiB per tick](docs/performance.md#building-the-public-player-list)
  on the 16-player Hollow map.

- The [town test](server/game/larkcross_test.go) checked 2,096 walk
  and run commands across all 262 open tiles. The route planner
  matched an independent search in 9,744 cases. [Two players](server/larkcross_test.go)
  saw the same movement and different region names. Both save modes
  retained the staff and position after a format 25 upgrade and restart.
  With 16 players the starting state occupied 24,929 bytes.

- [Rainchord tests](server/game/rain_test.go) covered an interrupted
  purchase, the one-copy limit, changing staves, Ward between Sparks,
  a charged circlet with an amulet, disconnect and a single victory
  reward. [Two connections](server/rain_test.go) checked the format 24
  upgrade, rejection of a client price, a 54-mark purchase and an
  interrupted fight across restart in local and test account modes.
  Two Godot clients saw six Sparks reduce Mireback from 30 HP to zero.
  Only Fern gained 25 Magic XP. Both [shop descriptions](docs/screenshots/bellwater-rain-shop.png)
  fit the counter. With [four effects](README.md#combining-bonuses-in-the-hollow)
  active at 1024×600, the timing strip kept clear of the minimap and
  identity panel. The charged Spark took 12 HP and left Quick ready
  for a counter after recovery. Retreat gave no XP.

- Go 1.27.5 and Godot 4.8 stable on Windows. `go test -cover -count=1 ./...`
  passed with 84.1% server, 95.4% game and 71.0% launcher coverage. `go vet ./...` and
  `go mod verify` passed.
- The [mantle tests](server/game/mantle_test.go) checked each tick of
  the Ward window, extra health from boots, an interrupted fight, slot
  swaps and a failed save. [Two sockets](server/mantle_test.go) verified
  a format 23 upgrade and restart in both local and temporary account
  worlds. In the [running client](tools/tests/market_loop.gd), Fern went
  from 180 to 240 Weaving XP. Milo saw the mantle appear and disappear.
  Against the Mireback, a late Ward raised Fern’s health from 8 to 10. Retreat left
  skill XP unchanged.
- Ten runs of the travel tests covered identical two-socket snapshots,
  a weather transition at midnight, restart, bridge traffic, blocked
  steps and unchanged gathering times. A [live scene test](tools/tests/arrival_loop.gd)
  joined through the title, advanced through the guide, ran across the bridge
  and tried to leave the bridge over water. The exported world manifest
  matched all 207 permanent scenery cells on the Larkcross map.
  The [road test](tools/tests/lowmere_loop.gd) joined with three closed
  gates, ran east, reconnected at the bell tower, crossed Market Street
  and returned to the village.
- The [migration test](server/regions_test.go) used both local names
  and temporary WSS accounts. It checked a version 13 save, a locked
  observer, personal gate access, new harvests, gear, friends, XP,
  reconnect, restart, replay rejection and the return trip. The
  [game tests](server/game/regions_test.go) checked every tile, both
  steps of a run, failed storage and level gates.
- The [east road scene](tools/tests/starwell_loop.gd) starts after the
  server earns three stories and the fourth story’s objectives through
  normal play at accelerated ticks. Godot clicks the journal reward,
  checks the route preview, [mines sunstone](docs/screenshots/bellwater-starwell.png)
  and walks back through the passage at normal speed. The client
  verifies both resource models, cuts a second rowan and checks the
  45 XP gain. Mesh tests sample the wall at quarter-tile intervals
  and check that the stones stay clear of walkable ground.
- The [return test](tools/tests/return_loop.gd) disconnected a local
  client, completed the fourth story and accepted the fifth in a second
  client, then reconnected the first. Its journal selected the new story.
- The [Veilfin test](tools/tests/veil_loop.gd) used field guide and
  combat button clicks to defeat the creature. It checked both rhythms,
  earned one scale, confirmed Magic and Defence XP, finished the story
  and caught another dace without a second story award.
- [Server simulations](server/game/veil_test.go) checked spectator timing,
  defeat, victory, rest, guaranteed loot, rare odds, sales, restart and
  failed storage. The [socket test](server/veil_test.go) migrated a
  character off the new creature tile and verified progress after restart.
- A larger snapshot exposed a stalled observer during the merchant test.
  Both sockets now read throughout the trade and 30 reruns passed. The
  server still disconnects slow readers.
- The [journal migration test](server/journal_test.go) now reads both
  players’ updates during each harvest and after Fern reconnects. Pip
  must still have the first story available when Fern claims her reward.
  Ten consecutive runs passed on the current map.
- A real [Godot run](client/tests/monster_loop.gd) beat the
  [Glimmer moth](docs/screenshots/bellwater-glimmer.png) and
  [Mireback](docs/screenshots/bellwater-mire.png), checked the panel bounds,
  used all four skills and earned both common drops.
- `go test ./... -run Monster -count=10` passed, including timing,
  balance, simultaneous claims, all possible drop rolls, a failed
  victory write and two real sockets with a version 7 upgrade and restart.
- The [gathering test](client/tests/gathering_loop.gd) interrupted a cut
  before any reward. The first quest reduced alder time from 12 ticks to
  11 and left [fishing](docs/screenshots/bellwater-fishing.png) at 16.
  The willow gave 25 XP. Server tests checked all four level 2 gates, gear and
  ferry independence, interruption, failed saves, migration and restart.
- The [claim test](server/game/claim_test.go) supplies each story’s
  objective events and checks the claim separately from its playthrough.
  Across 18 reloads, an interrupted save preserved the active objectives.
  Retrying saved the completion and XP together. Duplicate requests
  failed even after reopening the village. Pip’s progress stayed separate.
- The [save validation test](server/game/catalog_bounds_test.go)
  checks every item in both the satchel and strongbox, including the
  single-copy limits for worn gear. It also checks all 19 XP balances.
- `go test ./... -run 'Quest|Journal|Skill|Trade'` covers the quest chain, 15
  independent curves, replay attempts, failed writes, separate characters,
  an existing save, a mid-quest disconnect and a post-reward restart.
  The linked trades test ran two cycles from gathering to restored fittings.
  The version 4 migration test preserved both completed and active quests.
- `go test ./... -run Project -count=5` passed. Two sockets migrated a
  version 5 village, installed four parts and saw the same completed bell
  after restart. Simulation tests cover simultaneous offers for one slot,
  stop, disconnect, failed final writes, retry and a newcomer’s benefit.
- `TestClientLoop` passed with two players and real scene input. The
  rendered test clicked an alder canopy and a copper deposit, completed
  the first story and verified level 2 Mining at 20 XP. It accepted the
  second story, fished, foraged, completed it and verified 25 XP each in
  Fishing and Foraging. The third story unlocked. Completed quests had no
  further action. A clean Godot import passed the unit suite, the check of all 11
  material presets and 33 maps, and the skin, clothing and motion tests.
  Three separate title-only exits through the client’s `--quit-after=2`
  option completed without leaked audio warnings. Godot's own forced
  exit option bypasses the normal shutdown path.
- `TestClientLoop/workshop` passed headless and rendered. Fern completed
  three quests, crafted and equipped the badge, cooked stew and used
  [Guard now](docs/screenshots/bellwater-sprite.png). Final totals included
  55 Harmony XP and 40 Crafting XP. The separate rendered run with
  `BELLWATER_FULL_TRADES=1` earned XP in the original 15 skills, made a skiff, chart
  and restored fitting and [installed all four parts](docs/screenshots/bellwater-ferry.png).
  It checked one debit per part and a disabled button on completion.
- `go test ./server -run Account -count=10` checked real WSS joins, save
  isolation, unique salts, rollback, duplicate attempts and restored XP,
  inventory, position and permanent quest flags.
- The [account scene test](tools/tests/account_loop.gd) created Fern,
  earned one log and 10 Woodcutting XP, launched a fresh scene, tried
  the wrong password and restored Fern with the right one. The separate
  [offline restore](server/accounts_test.go) preserved two private slots
  and prevented a second quest reward. The original and backup were
  byte-for-byte unchanged. No player credentials were used.
- The client unit suite deliberately presents an untrusted root and an
  incorrect host. Godot can print TLS verification errors for those
  rejection tests. Any such error during a live join fails the run.
- The [sound effects](client/scripts/audio/sfx.gd) are synthesized in
  Godot. Integration checks track all seven event triggers with the
  dummy audio driver. They do not measure perceived loudness or quality.
  A pointer test checked that **Sound** toggles and stays clear of
  **Village activities** at five viewport sizes from 1024×600 to 2560×1080.
- A [live scene and second client](tools/tests/social_loop.gd) agreed on
  sky and weather, exchanged both kinds of chat, added and removed a
  friend and verified the name color, map marker and speech expiry.
- Six runs of the social and event tests checked the six-tile boundary, one-way
  friend lists, offline removals, a version 9 migration, failed writes,
  disconnects, throttling, queue pressure and no saved chat transcript.
  Event tests covered duplicate claims, full stacks, a version 10 save,
  failed saves, dismissal and restart without a second payout.
- The rendered [event test](tools/tests/event_loop.gd) accepted one offer
  and declined the next with no XP change. The [counter test](tools/tests/market_loop.gd)
  caught a 1,077-pixel-tall panel on a 900-pixel screen. The fix passed
  at 1600×900 with seven sales, a 12-mark purchase and staff equip and
  removal. Buttons stayed active across server updates. Layout tests
  covered 1024×600 and 1280×720. Server tests covered price checks,
  interruption, duplicate orders, failed writes and a version 11 save
  on the trader’s tile. Gear and marks survived restart.
- The [frame time tests](docs/performance.md) measured 600 frames at
  each of four quality settings in three locations with eight connections.
  On High at 1600×900 on an RTX 3080, the median and 95th percentile
  were 6.68 and 9.85 ms in the square, 4.28 and 4.92 ms on the
  Lowmere bank and 3.26 and 3.95 ms in Bellglass Hollow. The seven
  other players stayed in the square. Distant trees still use simple
  silhouettes.
- Ten runs of gear, merchant and monster tests covered six skill gates,
  one copy per character, failed saves, two clients, a version 12
  upgrade, reconnect, restart and combat effects. The [earned set](server/gear_test.go)
  route starts empty, dismisses gifts and needs no rare drops. A
  16-player starting snapshot before Lowmere occupied 19,191 bytes.
  The same test on the larger map measured 19,738 bytes, then 21,190
  bytes with the four new sites and eighth story. The fourth creature
  and underground chamber brought it to 22,136 bytes. With the ninth
  story the same starting state measured 22,572 bytes. The Chime
  mantle pattern and item brought it to 22,838 bytes. Rainchord adds
  another 97 bytes for a total of 22,935.
- The [route benchmark](docs/performance.md#route-searches) measured
  6.47 microseconds and 352 heap bytes per east-road request. The
  trip from the square to (42,27) took 14.40 microseconds. All 7,482
  combinations of destination and gate access agreed with a separate
  search that stores whole paths. Tests cover a tied destination,
  a route starting on newly occupied ground and every tile in the grid.
- [Sixteen live sockets](docs/performance.md#server-traffic) received
  all 48 ticks in each sample and agreed on every position. Three
  paired runs measured about 81% fewer JSON bytes with motion enabled.
  Three more pairs with eight gatherers and eight walkers saved 72%.
  All observers agreed on resource availability and each gatherer
  received their own item and 10 XP.
  [Stream checks](server/motion_test.go) covered quest progress, offer
  edits, receipts, harvest rewards, resource regrowth and reconnects.
- The [outfit test](docs/screenshots/bellwater-outfit.png) joined an
  earned save, verified the first six crafted items plus the badge, and
  inspected both the front and [back](docs/screenshots/bellwater-cape.png).
  The equipment test holds the lighting at clear 10:30 for comparison.
  The clock on the map continues to display live server time.
- [The live workbench test](tools/tests/market_loop.gd) gathered mint
  twice, made two flax and one sailcloth, unlocked the Reed coat at
  20 Weaving XP and reached 45 XP after crafting. A second [Godot scene](tools/tests/gear_witness.gd)
  confirmed the coat changed color and then returned to the original
  material on removal. An earlier headless run mixed a stale client
  with a newer test. The runner now copies both before import. The
  matching headless and rendered runs passed.
- The [ridge gear route](server/ridge_gear_test.go) earned the five
  stories, a Veil scale and the remaining supplies from a fresh slot
  at accelerated ticks. A version 15 save kept its gear, quest flags
  and materials through upgrade. Repeated crafting failed. Both new
  items and the exact costs and XP survived restart.
- Two running clients saw the circlet and guard appear and disappear.
  In the [Mireback fight](docs/screenshots/bellwater-charged.png), the
  timing bar showed both effects. The charged Spark dealt six damage.
  The next two unguarded pulses dealt one and three. Retreat cleared
  the effects and gave no XP. Longer ingredient lists can still be
  cut short in the panel. See the [recipes](SKILL_PROGRESSION.md#equipment-patterns).
- The [camera test](tools/tests/orbit_loop.gd) records six angles for
  visual inspection. Both Starwell views and the [village square](docs/screenshots/bellwater-orbit-square.png)
  were clear. The camera now fades trunks and branches as well as leaves.
  Pointer rays at Fern’s chest missed the hidden trees by the mine,
  strongbox and south path. Visible branches retain some grain.
  Clicks on the ground and resource picks now follow the height of the
  terrain. The [Lowmere client](tools/tests/lowmere_loop.gd) aimed at
  village alder and herbs from (4,23). Both rays reached the escarpment
  first. Neither selected a resource through the bank.
  A second test aimed at the base of an alder through the northwest
  cottage. The cursor stayed clear and a click sent no gather order.
  The [merchant test](tools/tests/market_loop.gd) checked that a wall
  hid Nella from the initial view, then turned the camera and traded.
  The [river test](tools/tests/marsh_loop.gd) checks that the
  blue lantern eel surfaces during the cast.
- During the long walk to an alder, the [reconnect check](server/integration_test.go)
  now reads both sockets. The observer sees the same position and stump
  without gaining wood or XP. Slow-reader limits remain unchanged.
- The [strongbox tests](server/game/bank_test.go) covered all 48 item
  types, duplicate gear, interrupted writes and overfilled stacks.
  [Two connections](server/bank_test.go) checked version 16 migration,
  independent balances, restart and stale instructions in both local
  and test account modes. The [running client](tools/tests/bank_loop.gd)
  used earned goods, split seven logs, moved marks and willow, deposited
  the satchel and withdrew supplies. A second character saw an empty
  strongbox. The first still owned the same goods after reconnect.
- The strongbox panel fit 64 test stacks per side at 1024×600,
  1280×720 and 2560×1080. Icons and counts stayed inside their slots.
  The live chest click, transfer and reconnect passed both headless and
  at 1600×900. On square viewports the test zooms out to keep the chest
  clear of the satchel. A stale transfer showed a reason and
  released the controls. Client tests also checked that a stored
  Reedglass staff cannot be bought a second time. After a live
  reconnect, the player put the badge away. The workshop showed
  [its location](docs/screenshots/bellwater-stored.png) and disabled crafting.
- [Exchange simulations](server/game/exchange_test.go) checked 500 rounds,
  including 100 cancellations, against expected per-character totals.
  Other cases covered changing an offer, withdrawing consent, an expired
  invitation, movement, disconnects, full stacks and failed storage.
  [Two sockets](server/exchange_test.go) completed an exchange in both
  local and test account modes. The goods survived restart. An earlier
  confirmation could not authorize a later transaction.
- In a [live exchange](tools/tests/exchange_loop.gd), Fern clicked Pip's
  tile and cancelled, then accepted Pip's invitation. Reducing the offer
  from two ore to one cleared Fern's confirmation. Both players received
  matching receipts for one ore in return for two logs, with unchanged
  XP and quests. A separate server test ensures an immediate invitation
  from a third player cannot hide either receipt.
- A [second live check](client/tests/exchange_loop.gd) traded two logs for two
  ore, then declined the next invitation with balances unchanged.
- [Clothier tests](server/clothier_test.go) covered version 17 upgrades,
  local and encrypted test accounts, separate unlocks, payment, restart
  and replay rejection. Failed saves left marks, XP and colours intact.
  In [Godot](tools/tests/colours_loop.gd), Fern claimed the side story
  with the duel still available. The journal removed the claim control.
  Foraging, Gardening and Weaving reached 75, 50 and 45 XP, respectively.
  The [window test](client/tests/clothier_loop.gd) verified a locked
  reward and a paid colour before completion. The two-client run
  clicked through the book and checked the actual coat materials.
  Fern spent five of six marks on Madder red, switched back for free,
  equipped a badge and reconnected. Both clients saw Kingfisher blue
  with the badge. Milo kept his own colours and spent nothing.
- The camera test at the east cottage used 80° yaw, 20° pitch and
  distance 4.2. The wall behind Fern stayed solid and hid Nella’s
  name. The client now hides a whole name when a wall blocks the view.
  A new eight-player sample on High measured 5.29 ms median and
  6.90 ms at the 95th percentile over 600 frames.
- [Version 18 upgrades](server/soundings_test.go) kept gear colours,
  storage and the survey in both local and encrypted tests. Reloading
  after charting preserved the skiff, chart and progress. Claiming the
  seventh quest again after a restart failed. Simulated write failure
  preserved the pending reward. An accelerated test hit the command
  limit using Quick. Using Spark and Ward passed with the same limit.
- The [Godot route](tools/tests/soundings_loop.gd) accepted the seventh
  quest, used seven recipes and fought Mireback through the controls.
  The first claim left Fern at 35 Cooking, 65 Boatbuilding and 60
  Navigation XP. The journal removed the claim control. After scrolling
  away and closing the journal before the fight, reopening it revealed
  the seventh story automatically. A separate [layout test](client/tests/test_scene.gd)
  covered nine entries and a long title.
- The original seven live checks in `TestClientLoop` passed together at 1600×900,
  including the extended workshop route through all four deliveries.
- One earlier rendered gathering run failed the combined willow animation and
  XP assertion. The isolated headless test and a fresh rendered run
  passed both checks. The cause remains unconfirmed.
- Race detection remains outstanding because the current toolchain has
  cgo disabled and no C compiler on PATH. Keep the prototype on loopback.
- The [dace pool](docs/screenshots/bellwater-dace.png) has fieldstones,
  bulrushes and lily pads. The running client caught another dace after
  finishing the fifth story and earned 45 Fishing XP without another
  quest reward. The pool still occupies one tile. The camera check uses
  a closer view with the water above the action bar.

- [Lowmere routing](server/game/lowmere_test.go) checks every tile
  with both passes closed, either one open, and both open. It also
  checks a failed quest save, the two-cell run and the road home.
  [Through a restart](server/lowmere_test.go), characters from format 19
  kept an earned pass without another XP award. Local and temporary WSS
  accounts resumed on the gate tile. Two clients on the same server
  [saw different access](server/soundings_test.go) at the bridge.
- The [running client](tools/tests/lowmere_loop.gd) rejected an unearned
  route. Fern walked through the earned gate, crossed both banks, rejoined
  at (29,23) and returned with the same skiff and 60 Navigation XP.
  The [live claim](tools/tests/soundings_loop.gd) opened only the south
  gate. The gate stayed closed until the journal confirmed completion.
- [Level 4 tests](server/game/marsh_test.go) checked a failed claim,
  duplicate attempts, trade without a gate unlock, stack limits and
  the three new occupied tiles. The eel pool remains impassable river.
  [Two-player tests](server/marsh_test.go) earned the required levels
  through ordinary play. Both local slots and temporary WSS accounts
  retained four harvests, a sale, a single claim and the story status
  through upgrades and restarts.
- The [playthrough](tools/tests/marsh_loop.gd) picked four sites with
  the mouse, stored yew, sold shale, claimed the story and reconnected
  in Lowmere. It checked the new labels and icons, then verified the
  satchel, strongbox, quest status and all four XP balances after login.

- [Hollow tests](server/game/hollow_test.go) compare access under
  all six valid gate combinations. They exercise unearned entry,
  step and run, a failed claim and a failed victory save. With two
  ticks of input delay the test won in 203 ticks without equipment
  and in 178 with Kiln gloves.
- [Two-socket tests](server/hollow_test.go) verify the chamber with
  a format 21 upgrade, separate local slots and temporary WSS accounts.
  A locked observer saw the duel without gaining access. Disconnecting
  mid-fight kept the position without rewards. A victory saved chitin,
  Attack and Defence XP and a 15-second rest across a restart.
- The [rendered encounter](tools/tests/hollow_loop.gd) used the field
  guide, Ward and Quick. It checked the three countdowns, a full chain,
  chitin, 65 XP in both Attack and Defence, a reconnect during the
  creature’s rest and a walk through both gates back to the square.
  The test also checked an intermediate roof fade on the way in and
  a solid roof after leaving. It keeps frames in memory until the
  fight ends so saving a screenshot cannot delay a timed input.

- [The ninth story](server/overtone_test.go) survived restarts with
  local names and temporary accounts. A second character stayed locked.
  The [game tests](server/game/overtone_test.go) exercise late acceptance,
  a win without the counter, storage failure and replay. The running
  client clicked the counter, rejoined, made the fitting and claimed
  the reward. A second reconnect kept the XP and completed journal.

## Next integration

Check the finishing pose and peer reaction timing in a rendered fight.
Review the Hollow camera turn and bridge footing in a rendered scene.
The trade pose and pre-pulse stance have isolated tests and still
need live connections.
Rendered review and new captures remain pending.
Recovery UI, notifications, independent protection for checkpoints
and further equipment animations are pending.
No public access or deployment.

## Standalone story tests

The [two story prototypes](docs/stories/README.md) live outside the
game module. Each passed three runs and `go vet`. From each story
directory, run `go test -cover -count=3 ./...`. The keeping fixture
covered 93.6% of its statements and millrace covered 90.5%. Their
sample characters and combat rules have no effect on village saves.
The playable Millrace story uses the village server and its own
loot table. Where the Rain Stands remains a standalone prototype.
