# Arena documentation

Start with [AGENTS.md](../AGENTS.md) (rules and commands). Then read what your task touches.

| Document | Read it when |
|---|---|
| [Roadmap 1.0](roadmap-1.0.md) | You want to choose the next v1.0 topic, plan its phases or check what remains |
| [status-and-roadmap.md](status-and-roadmap.md) | You need the vision, what works, what is partial, known bugs, or what comes next |
| [architecture.md](architecture.md) | You need the folder layout, scene trees, startup flow or who owns what |
| [combat-feel.md](combat-feel.md) | You need the playable combat baseline, Roll examples, feedback rules or future combat ideas |
| [gameplay-and-combat.md](gameplay-and-combat.md) | You change the player, attacks, animation, enemies, AI, spawning, effects or HUD |
| [multiplayer.md](multiplayer.md) | You add state, an RPC, a spawned object or anything that must look the same on every machine |
| [conventions.md](conventions.md) | You write GDScript, shaders or scenes |
| [asset-pipeline.md](asset-pipeline.md) | You make models, textures or animations (Tripo, Mixamo, ChatGPT images) |
| [godot-and-ziva.md](godot-and-ziva.md) | You run, test or inspect the game, or use the Ziva MCP server |
| [art-style.md](art-style.md) | You make anything visible |
| [decisions.md](decisions.md) | You are about to replace or redesign something |
| [server-operations.md](server-operations.md) | You export, deploy or operate the hosted server |
| [hosting-hetzner.md](hosting-hetzner.md) | You need the background of the hosting choice |

## How facts are labelled

- **Implemented**: the code is in the repository. Unless a line says otherwise, it describes the code as read on 2026-12-17, commit `5f277d6`.
- **Partial**: some of it is in the code; the missing part is named.
- **Stated**: the project owner asked for it or said it will come. It is not built.
- **Suggested**: an AI agent's idea. The owner has not agreed to it. Don't build it without asking.
- **Unverified**: concluded from reading code, not seen in a running game.

When a document and the code disagree, the code is right: fix the document in the same change.
Tuning numbers here are a snapshot; scenes override script defaults, so check the `.tscn` too.
