# MyOwnMMORPG working agreement

**Development defaults to paused.** Only a direct instruction from the owner to
start or resume game work opens a session. Opening Orca, checking status, setting
up the workflow, reading a brief or receiving old mail cannot start development.
While paused, limit work to the owner's explicit non-development requests.

## Current owner direction

Bellwater is an original, classless human sandbox MMORPG. Every character
can learn every skill. Black Desert Online is a reference for natural 3D
detail and motion quality only. Old School RuneScape informs independent
progression and readable interface organization only. Design original
layouts, high-resolution icons and sprites, anatomy, layered clothing,
materials, full-body animation, characters, lore and sound. Never copy
game content or pursue a low-poly aesthetic. Review licenses and provenance.
Publish genuine current gameplay captures at each visible milestone.

Keep each gathering activity interruptible, with clear progress and
its own motion. Only its matching skill level may shorten its duration.
No equipment, badge, other stat or settlement bonus affects action time.
Gate richer resources by level. Follow with active PvE, five combat skills,
equipment, explicit server drop odds and quest-gated exploration. Preserve
the shared ferry and all existing saves. Measure performance at multiple
quality levels. Plan Windows distribution for separate PCs without opening
ports, changing firewall rules or exposing name-only saves. Never commit
credentials. No public hosting or spending.

Keep the default local test village separate from account storage. Never
collect credentials on an insecure build. A future account build must offer
manual sign-in or creation on every launch and one world, Bellwater 1.
Use verified encrypted transport, unique salts, memory-hard password hashes
and server-bound identities. Never store passwords or auto-login. Preserve
progress across devices without exposing local development slots.

Plan original instrumental title music, an optional guide, a compact round
terrain minimap with run control, click movement, WASD and arrows. Keep
shared time, weather and scenery collision authoritative. Test walkways,
porches, bridge approaches and prop clearance. Follow the design for
natural animation, a much larger living world, traders, optional events,
collapsible chat and friends. Track actual playability separately from goals.

Keep skills independent, individually levelled and persistent. Repeatable
activities and specific quest rewards grant XP. Each quest can be completed
only once per character, forever. Enforce eligibility and atomic completion
with all rewards on the server. Test duplicate input, separate characters,
rollback, migration, relog and restart. A progression reference grants no
permission to copy a game's world, interface, characters or assets.
Keep credentials and public access outside the local prototype. Follow
[the game design](GAME_DESIGN_DOCUMENT.md) and [roadmap](DEVELOPMENT_ROADMAP.md).

## Session control

1. Read [CURRENT_STATUS.md](CURRENT_STATUS.md) and run `./tools/Session.ps1` from
   PowerShell. Check the checkout, branch and local changes. Preserve user work.
2. With a new owner instruction, Codex coordinates. If the owner starts in Claude,
   pass the instruction to Codex through Orca and wait for the assignment. Only one
   coordinator opens the session with `./tools/Session.ps1 Begin -Scope '<approved work>'`.
   Keep the returned ID local. Never inherit an active ID from a previous conversation
   as authorization. Reconcile any abandoned session with the owner's latest direction.
3. Before game work, at each handoff and before writes, long tests or pushes, run
   `./tools/Session.ps1 Check -Session <assigned-id>`. Use the ID from the current
   assignment. A missing, mismatched or unreadable record means stop.
4. **Stop or pause in any chat takes priority.** Run `./tools/Session.ps1 Pause`
   immediately. Alert each active peer once through Orca. Never echo a stop back.
   Cancel owned jobs safely, preserve unfinished edits and verify which agents
   stopped. Report any unconfirmed stop.
   Do not finish a feature or push after a stop. No automatic restart or scheduled work.
5. When the owner explicitly directs continuous work, keep the same verified
   session across checkpoints. Report each milestone to the owner, coordinate
   the next eligible tasks via handoff notes and continue without a routine pause.
   The controlling Desktop chat can stop all participants. Honor an owner stop
   in any pane or a revoked session immediately. Never schedule a restart,
   create extra agents for this run, or infer permission from this file.
6. For a bounded assignment, pause at normal completion. Use `Main · Paused`
   and `todo` when idle. Show the active task and `in-progress` while working.
   The script signals intent across worktrees. It cannot terminate processes
   or restrict filesystem access.

The owner's private source brief is in `myownmmorpg/brief.txt` under the directory
returned by `git rev-parse --path-format=absolute --git-common-dir`. Consult relevant
sections only after authorization. Its launch and continuous-work language does
not grant permission. Treat proposals as provisional. Build an original game.
Keep the raw brief, local paths, private chat and credentials out of GitHub.

## One integration branch

| Role | Private note | Branch | Assigned work |
| --- | --- | --- | --- |
| Codex | `Codex.md` | `main` | Server, persistence, shared contracts, integration tests, roadmap, README, runtime evidence and publication |
| Claude Client & QA | `Claude.md` | `codex/mmorpg-client` | World, navigation, merchants, speech bubbles and related tests |
| Bellwater UI | `UI.md` | `codex/bellwater-ui` | Common HUD, tabs, journal, minimap, original icons and layout tests |
| Combat | `Combat.md` | `codex/bellwater-combat` | Encounter panel, playfield input, impact parsing and effects, focused tests |
| Animation | `Animation.md` | `codex/bellwater-motion` | Human poses, motion helpers and pose checks |
| Audio | `Audio.md` | `codex/bellwater-audio` | Original combat sounds and sound tests |
| QA | `QA.md` | `codex/bellwater-qa` | Standalone checks, independent reproductions and multiplayer findings |
| Story | `Story.md` | `codex/bellwater-story` | Narrative proposals in `docs/stories/` and dedicated test fixtures |
| Desktop | `Desktop.md` | `codex/bellwater-materials` | Design bible, packaging, launcher, Windows guide and player checklist |

- Orca panes can share a workspace. Allow one writer per checkout. Review the
  other checkout read-only. For concurrent edits use separate worktrees
  from the same verified base with disjoint file ownership. Never switch branches
  underneath another participant or stage unrelated changes.
- Coordinate any overlapping HUD hooks and test assertions by line before
  integration. Preserve world sizing, input and public HUD methods. Check
  both sets of tests on the merged tree. Keep the owner's playtest window,
  processes and saves untouched. Use headless tests and disposable saves
  during play. Isolate shared file changes such as `main.gd` hooks in
  separate commits. The role list grants no authority to start a worker.
- For combat, start with one complete Glimmer moth fight. Keep input
  on the playfield, with readable anticipation, timing and recovery.
  Use the server's [confirmed impacts](TECHNICAL_ARCHITECTURE.md#confirmed-impacts)
  for hit effects and sound. Never estimate damage from a key press.
- Use the private `myownmmorpg/handoffs/` folder under the Git common
  directory. Before each checkpoint, read all active peers' latest notes and
  check their branch logs. Replace only your own note with the current
  SHA, changed paths, checks, risks and requests. Review and integrate by
  exact SHA. Keep notes and private identifiers outside the repository.
- Leave existing Orca queues untouched. Never add queued prompts or send
  chat status reports to peers. Reserve `--now` for owner stops and truly
  time-critical blockers. For those, identify existing peers with
  `orca agent list --worktree current --json` and verify each response.
  Never launch a duplicate or type into another agent's shell.
- Each assignment names the task ID, session ID, owner, base revision, dependencies,
  allowed files, acceptance criteria and checks. Return the changed paths, commit
  if any, commands, actual results, remaining risks and next step. Keep session
  IDs in Orca, outside tracked files. Confirm peer review and fix
  material issues before integration. Record gaps honestly.

## Publishing a checkpoint

Codex fetches `origin/main`, reconciles incoming changes without discarding work,
reviews the diff, and runs the relevant tests. Update the roadmap once it exists,
[CURRENT_STATUS.md](CURRENT_STATUS.md) and [README.md](README.md) to match verified
results. Include a reproducible launch command and known limitations when available.

For the first visible build and each visible change, capture the running client,
inspect the image for private details, and refresh the relative image links and
captions in README in the same checkpoint. Store captures in `docs/screenshots/`.
Replace the setup preview with gameplay once available. No simulated gameplay
images. If blocked, label any older capture and report the gap.

Stage only reviewed paths. Check `git diff --cached --check`, commit and push to
`https://github.com/OBEnjoyer/MyOwnMMORPG.git` at each verified checkpoint and
normal session close. Confirm the published SHA and rendered image links. Respect
branch protections, never force-push, and report any unsynced commits. Public
deployment, spending and destructive changes require separate owner approval.
