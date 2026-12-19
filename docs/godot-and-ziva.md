# Running Godot and using Ziva

`GODOT` below stands for the Godot 4.7.2 executable. The export script reads it from the `GODOT_BIN` environment variable.
Run commands in the project folder.

## Running

| Goal | How |
|---|---|
| Play offline | Run `main.tscn` in the editor (F6). P pauses and resumes (offline only, temporary) |
| Local server | `GODOT --headless --path . -- --server` |
| Client to a local server | Run the project (F5), or `GODOT --path .` |
| Second client with lag | `GODOT --path . -- --fake-lag=100` |
| Exported Windows server | `run_server.bat`, after exporting the "Windows Server" preset |
| Export all builds | `.\tools\export\export_builds.ps1` |
| Deploy | `.\tools\deploy\deploy_server.ps1`: **only when the owner asks** |

Stop only servers you started. An old server left running causes "Version mismatch".

## Checks

| Check | Command |
|---|---|
| Import assets, refresh `class_name`s (do this first after adding a script) | `GODOT --headless --path . --import` |
| Find script errors: plays the arena offline for 120 frames | `GODOT --headless --path . res://main.tscn --quit-after 120` |
| Same for the server | `GODOT --headless --path . --quit-after 120 -- --server --port=7799` |
| Run a test script | `GODOT --headless --path . --script <script>` |
| Run one with rendering | `GODOT --path . --rendering-driver d3d12 --resolution 1280x720 --script <script>` |

These only check scripts that get loaded: not editor tools, nor client-only screens the arena skips. Messages about leaked
resources or objects while Godot exits are noise.

There are no automated tests. Keep throwaway test scripts out of the repository.

Pitfalls of `--script` runs:

- Scripts that refer to the `Network` autoload don't compile when the test script refers to them directly (`is TempleHusk`, or loading the husk scene). Load `main.tscn` and find nodes by name instead.
- Wait for the first frames before reading poses or physics.
- Headless runs show no effects. Render a window and save images to check visuals.

## Tools

| Tool | Command or place | Run it after |
|---|---|---|
| Navigation mesh | `GODOT --headless --path . --script res://tools/navigation/bake_navigation.gd -- res://levels/ancient_temple/ancient_temple.tscn` | Moving walls or props |
| Warrior clips | `... --script res://characters/animations/tools/build_sword_library.gd` | Changing its tables or sources |
| Sword arcs | `... --script res://characters/animations/tools/bake_sword_arcs.gd` | Changing attack clips or `AttackHits` |
| Husk clips | `... --script res://enemies/temple_husk/tools/build_husk_library.gd` | Changing its tables or sources |
| Prop import, floor grime, texture wear | Open in the script editor, File > Run | As needed |

## Ziva

[Ziva](https://ziva.sh) is an editor plugin (`addons/ziva_agent/`) whose MCP bridge lets an agent use the Godot editor.
The server is called `ziva-godot`. It is configured per user, not in this repository. The plugin's dock must be signed in,
and **the editor must be open with this project** for the tools that act on it.

To set it up for another agent, follow [Ziva's documentation](https://ziva.sh/docs). On this machine, Claude Code starts the
installed `zivacode.exe` with `--mcp-bridge` and `--godot-bin <Godot path>` plus further arguments; copy them from the
existing MCP configuration. Whether Codex and Claude Code can use the bridge at the same time hasn't been tested.

| Need | Tool |
|---|---|
| Project overview, scene structure | `get_project_info`, `get_scene_tree` |
| Errors and logs | `get_godot_errors` |
| Play a scene with timed inputs and get a picture | `run_scene` (give `duration_ms`) |
| Picture of the editor | `get_screenshot` |
| Run GDScript in a separate process | `execute_script` (never save `ProjectSettings` there) |
| Change a project setting | `update_project_setting` |
| Look up an API | `search_docs` |

Use normal file tools for scripts and documents.

**Don't use without the owner's agreement:**

- `setup_multiplayer`: it sets up Ziva's own relay, which conflicts with the ENet server.
- `generate_3d_model`, `rig_3d_model`, `generate_image`: models come from Tripo and images from the owner's ChatGPT workflow.
- `setup_analytics`, `asset_library`: they add outside services or content.

Don't update or edit the plugin as part of other work.

## The editor and files on disk

- If a scene is open with unsaved changes, editing it on disk causes a conflict. Ask the owner to save or close it first.
- After adding files, let the editor import them, or run `--import`.
- The editor sometimes rewrites `project.godot`. Look at its diff before committing anything.
