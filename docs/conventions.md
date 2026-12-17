# Conventions

These describe how the existing code is written. Match them.

## GDScript

- Tabs, UTF-8, LF line endings. Typed variables, parameters and return values.
- `class_name` on reusable scripts. Files are `snake_case`, classes `PascalCase`, constants `UPPER_CASE`, private members start with `_`.
- Every script opens with a `##` comment that says what it is, what it isn't responsible for and how it fits in. Update it when behaviour changes.
- Comments give the reason or the unit: `(m)`, `(s)`, `(m/s²)`. Plain sentences, no change history.
- Tunable values are `@export` with a range, a suffix and a `##` description, so the owner can tune them in the inspector. Internal values are `const`.
- `#region` groups long scripts. `@onready` for child nodes.
- `StringName` literals (`&"name"`) for clips, groups and shader parameters.
- Errors use `push_error`. Logs start with a tag: `[Network]`, `[Server]`, `[PlayerSpawner]`.
- Godot writes a `.uid` file beside each script and shader. Commit it, and move it with its file.

## Patterns in use

| Pattern | Example |
|---|---|
| Simulation separate from looks | `Player` sets state, `PlayerModel` shows it |
| One fixed-tick function for server, prediction and replay | `Player.simulate()` |
| Component nodes with one job | `PlayerInput`, `PlayerNetworking` |
| Property setters that emit and update the view | `health` |
| Signals up, calls down | `health_changed`, `player_added` |
| Static helpers without state | `AttackTargeting`, `AttackHits`, `LaunchArgs` |
| Duck-typed enemy contract through groups and `has_method` | `take_damage()`, `get_radius()` |
| Data as resources or constant tables | `EnemyAttack`, `AttackHits.HITS`, `ABILITIES` |
| Effects that build themselves in code | `IchorSpray`, `SpawnRift` |
| Generated assets with a build script in the repository | `sword_and_shield.res`, `sword_arcs.gd` |
| Base class with a replaceable implementation | `NetworkTransport`, `LobbyService` |

## Effects

- Purely visual. Return early when `DisplayServer.get_name() == "headless"`.
- Either follow the character or stay in the world, and say which in the header comment.
- Free themselves, or reuse one particle system. Share meshes and materials between instances.
- Effects on the floor are flat quads a little above it, **not `Decal` nodes**. The Mobile renderer allows 8 decals per mesh, and the floor is one mesh.
- Existing heights: ichor 0.015 m, cracks 0.02 m, spawn circle 0.03 m. Pick a free one to avoid flicker.

## Shaders

- Must work in the Mobile renderer. Don't read the screen, depth or normal textures.
- One `.gdshader` per look, in `assets/shaders/` (HUD shaders sit next to their script), with commented uniforms.
- Textures that act as masks are white on black; colour and glow come from the shader.

## Scenes and files

- Prefer the editor or the Ziva tools for scenes. If you edit a `.tscn` as text, keep its ids and make small changes.
- Change project settings through the editor or Ziva's `update_project_setting`, not by text while the editor is open.
- One folder per thing (prop, enemy, weapon) with its scene, model, materials and textures.
- Don't edit generated files by hand. Exception: the trail windows in `sword_arcs.gd` may be tuned, but baking again overwrites them.
- Original images are kept in a `source/` folder next to the processed ones.

## Git

- Work on `main`. Short imperative subject, for example "Add the Temple Husk enemy".
- **Commit and push only when the owner says so.**
- Attribute commits to the agent that wrote them.
- `project.godot` has an uncommitted reordering of `ability_info`, made by the editor. Leave it out of commits.
- `*.TMP`, `builds/`, `.godot/` and `network_local.cfg` are ignored.

## Writing for the owner

Plain, short answers. Visual work goes in small steps: build one, show a picture or let the owner try it, then adjust.
