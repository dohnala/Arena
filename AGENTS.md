# Arena: instructions for AI coding agents

Arena is an isometric action game inspired by *Hades*, for up to three players online. Godot 4.7.2, GDScript,
dedicated server. This file holds the rules; details are in [docs/](docs/README.md).

Several agents (Claude Code, Codex) work on this project. The repository is their only shared memory: write down here or
in `docs/` whatever the next agent needs.

## Before you start

1. Run `git status` and `git log -5`. Uncommitted work may belong to the owner or another agent: don't overwrite, stash or commit it.
2. Read the document for your area:
   - Vision, status, bugs, next steps: [status-and-roadmap.md](docs/status-and-roadmap.md)
   - Structure and scenes: [architecture.md](docs/architecture.md)
   - Player, enemies, combat, effects: [gameplay-and-combat.md](docs/gameplay-and-combat.md)
   - Anything networked: [multiplayer.md](docs/multiplayer.md)
   - Code style and patterns: [conventions.md](docs/conventions.md)
   - Models, textures, animations: [asset-pipeline.md](docs/asset-pipeline.md), [art-style.md](docs/art-style.md)
   - Running, testing, Ziva: [godot-and-ziva.md](docs/godot-and-ziva.md)
   - Why things are as they are: [decisions.md](docs/decisions.md)
3. Read the header comment of each script you change. It explains the design.

## Hard rules

1. **Commit, push, deploy, tag or release only when the owner asks.** Approval for one doesn't cover the next.
2. **The server decides.** Clients send input, never results. Damage, AI and spawning run only on the server.
3. **`Player.simulate()` must be deterministic.** No random calls, timers, `await`, input or camera inside it. All of its state goes through `get_sim_state()` / `set_sim_state()`, with new fields at the end.
4. **Raise `GameInfo.PROTOCOL_VERSION`** when RPCs, snapshots, input packets or synced properties change.
5. **Stay on Direct3D 12 and the Mobile renderer.** Other settings crashed the owner's graphics driver. No screen, depth or normal reads in shaders.
6. **Don't bring back pushback, flinch or hit freeze.** The owner tried and removed them.
7. **Effects are visual only** and must do nothing on the headless server.
8. **No `Decal` nodes for effects.** Use flat quads above the floor.
9. **Don't edit generated files** (`*.res` animation libraries, `sword_arcs.gd`, `navigation_mesh.tres`). Change and run their build script.
10. **Keep secrets out.** Never print, commit or document the contents of `network_local.cfg`, keys, tokens or the owner's personal details.
11. **Ask before downloading files**, adding plugins or spending paid credits.
12. **Don't edit `addons/`.**
13. The owner approves including Arena's raw Mixamo FBX sources and their Godot import settings in this repository. No separate asset confirmation is needed for an authorized commit or push. Rule 1 still applies.

## Ask before redesigning

Networking and prediction, transport and lobby interfaces, renderer settings, the player simulation, combat rules and feel,
the hit and targeting model, husk staggers, the camera, the animation and Tripo pipelines, finished effects and HUD, hosting,
folder structure. The full list with reasons: [decisions.md](docs/decisions.md#summary-ask-before-redesigning).

Build what was asked, in the existing patterns. Mention other improvements instead of making them.

## Commands

`GODOT` is the Godot 4.7.2 executable. Run these in the project folder.

| Goal | Command |
|---|---|
| Import, refresh class names (after adding files) | `GODOT --headless --path . --import` |
| Check for script errors (plays the arena offline for 120 frames) | `GODOT --headless --path . res://main.tscn --quit-after 120` |
| Local server | `GODOT --headless --path . -- --server` |
| Client | `GODOT --path .` |
| Client with lag | `GODOT --path . -- --fake-lag=100` |
| Offline play | Run `main.tscn` in the editor |

There are no automated tests.

## Done means

- The script check prints no script errors. Leak messages while Godot exits can be ignored.
- You ran the change. For networked changes: a server and two clients, one joining late.
- For visual changes: you looked at a rendered picture and showed the owner.
- You say plainly what you didn't test.
- Header comments and the affected document are updated in the same change, including [status-and-roadmap.md](docs/status-and-roadmap.md) when a feature, bug or plan changed.

## Style in short

Tabs, typed GDScript, `##` header comments that give purpose and reasons, `@export` with units for anything tunable, log lines
with a `[Tag]`. 1 unit = 1 m, characters face -Z. Scenes override script defaults, so check both. Commit subjects are short
and imperative; attribute each commit to the agent that wrote it.

## Working alongside another agent

- One agent per area at a time. `player.gd`, `temple_husk.gd`, `ancient_temple.tscn`, `project.godot` and `.tscn` files in general merge badly.
- For work at the same time, use separate branches or worktrees, and let the owner decide on merging.
- Only one agent should drive the Godot editor at a time.
- Stop only processes you started.
- `project.godot` has a small uncommitted change made by the editor (an input action moved). Leave it out of commits.

## Planned is not built

The next feature isn't chosen. Documents mark ideas as **stated** (the owner wants it) or **suggested** (an agent's idea).
Don't start either without being asked.
