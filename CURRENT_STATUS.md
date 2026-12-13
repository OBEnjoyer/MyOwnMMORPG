# MyOwnMMORPG

**Paused · Awaiting the owner's start instruction**

The Orca workspace is ready. Game development has not started.
There is no playable client, server or gameplay screenshot yet.

## Workspace

| Orca pane | Responsibility |
| --- | --- |
| Codex · Integration | Coordinate tasks, integrate changes and publish verified checkpoints |
| Claude · Client & QA | Implement assigned client work and independently test changes |

Both panes share the main checkout. Only one agent writes here at a time.
Parallel changes use separate worktrees with agreed file ownership.

## Setup checks

- Both Orca chats loaded their roles. Codex sent Claude a setup message,
  read the reply and confirmed that both agents would wait for the owner.
- `./tools/Session.ps1` reported `PAUSED` in the project. In a temporary Git
  repository, the script rejected duplicate starts, stale IDs and a damaged
  state file. Pausing twice was safe.
- No game tests have run. The only screenshot shows the Orca workspace.

## Next handoff

After explicit authorization, confirm the scope and inspect the available tools.
Use the private brief to identify the first task and its acceptance criteria.
No work is queued to start automatically.

At the next checkpoint, record task owners, changed files, test commands and
results, build instructions, blockers and the exact next step here.

See [the working agreement](AGENTS.md) for pause controls and publication checks.
