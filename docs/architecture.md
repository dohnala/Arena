# Architecture

## Technology

| | |
|---|---|
| Engine | Godot 4.7.2, GDScript only (no C#) |
| Renderer | Mobile, on Direct3D 12 in Windows. [Don't change it](decisions.md#d3d12-and-the-mobile-renderer) |
| Physics | Jolt, 60 ticks per second, physics interpolation on |
| Screen | 1920×1080 base, `canvas_items` / `expand`. Exports are fullscreen, editor runs windowed. 3D is rendered at most 1080 pixels tall, then upscaled |
| Networking | Godot's high-level multiplayer over ENet (UDP 7777) |

## Folders

| Folder | Contents |
|---|---|
| `autoload/` | `App` autoload, plus `GameInfo` (versions) and `LaunchArgs` helpers |
| `main.tscn`, `main.gd` | The match scene |
| `multiplayer/` | Everything about connections: transport, lobby, client flow, server, spawning, interpolation |
| `characters/player/` | Player simulation, input, networking, model, sword and charge effects |
| `characters/animations/` | Clip libraries, bone maps, Mixamo sources, build tools |
| `characters/warrior/`, `characters/weapons/` | Imported models |
| `enemies/` | Enemy scripts, the spawner, one folder per enemy |
| `effects/` | Reusable effects, not tied to one character |
| `levels/<level>/` | A level with its own props, materials, textures and concept art |
| `ui/` | HUD parts, one folder each |
| `assets/` | Shared shaders, effect textures, HUD art, fonts |
| `tools/` | Generators, importers, export and deploy scripts |
| `addons/` | Ziva and the Quaternius animation library (third-party, don't edit) |
| `builds/` | Exports, git-ignored |

Anything used by one theme belongs to that level's folder. Anything shared goes to `assets/` or `effects/`.

## Startup

```
Godot starts → App autoload decides the mode
 ├─ dedicated server (server export, or --server)
 │    DedicatedServer: unload the scene, listen, wait for a lobby
 │    first player creates the lobby → load main.tscn
 └─ client
      connection_screen.tscn → ClientSession.start()
      connect → version check → list lobbies → create or join → load main.tscn
      → tell the server "ready" → server spawns the player → cover fades out
```

Running `main.tscn` directly in the editor skips all of this: Godot's offline peer makes the game both server and
player 1. Exported games refuse that and go to the connection screen.

When the last player leaves, the server keeps the empty arena loaded. The next lobby replaces it with a fresh one.

## Autoloads

| Name | Script | Responsibility |
|---|---|---|
| `App` | `autoload/app.gd` | Client or server mode, quitting (Esc), owns `ClientSession` or `DedicatedServer` |
| `Network` | `multiplayer/network_manager.gd` | The connection, its states and signals, the version check, owns the lobby service at `/root/Network/Lobby` |

## Scenes

### Match: `main.tscn`

```
Main (main.gd)             HUD creation, loading cover, camera target, 3D scale
├─ Players                 spawned players, each named after its peer id
├─ PlayerSpawner           creates and removes players, decides who sees them
├─ Camera                  camera.tscn: CameraRig → CameraPivot → Camera3D
├─ CombatText              Numbers projects local outgoing damage above enemy bars
└─ AncientTemple           the level
```

`main.gd` adds in code, on clients only: `StatsOverlay`, the player health HUD, the ability HUD and `LoadingCover`.

### Level: `levels/ancient_temple/ancient_temple.tscn`

```
AncientTemple
├─ Floor        32×32 m body, tiles, ornament, gold borders, dirt decal
├─ WorldEnvironment, Lighting (two directional "moon" lights)
├─ Props        pedestals, braziers with firelight, vases, obstacles
├─ Walls        StoneWall pieces, banners, two invisible collision walls
├─ Entrance1/2  closed doors
├─ Bottom       the dark rock mass under the floor
├─ Navigation   NavigationRegion3D using navigation_mesh.tres
└─ Enemies
   ├─ Single    one Temple Husk and one Ravager
   └─ Spawner   disabled for review, four Marker3D spawn points retained
```

There are no visible walls on the camera's side, so they can't hide the player; invisible ones block the way.

### Player: `characters/player/player.tscn`

```
Player (CharacterBody3D, player.gd)    rules and simulation
├─ Pivot                               facing; also holds visual correction offsets
│  └─ PlayerModel (player_model.tscn)  body, sword, AnimationTree, effects
├─ CollisionShape3D                    capsule, 2.75 m
├─ PlayerInput                         reads devices, works out the aim
├─ Networking (PlayerNetworking)       calls simulate(), prediction, snapshots
└─ ServerSync                          MultiplayerSynchronizer
```

The player's origin is 1 m above its feet. **Enemies stand on their origin.** Keep that in mind for effects and heights.

### Shared enemies

`EnemyBody` extends CharacterBody3D. Both the Ravager and Temple Husk own a capsule,
NavigationAgent3D, HealthBar and Body with AnimationPlayer and Armature/GeneralSkeleton.
They share target selection, movement, reach, health, death cleanup and snapshot transport.
`EnemyBody` plays the kill layer at the last wound and the whoosh at dissolve
start. Each enemy supplies its own death voice and can select a paired whoosh.
Both use `EnemyBody._dissolve_death()` to start `BodyDissolve`. Both keep animating and
start dissolving halfway through their death clip (the Husk's `die_forward` or `die_backward`). Cleanup waits for
the remaining clip time or 2.2 s of ash, whichever is longer. The server owns
removal of spawned enemies and placed enemies clean themselves up on each machine.
Their own scripts decide attacks, reactions and clip transitions. Ravager is placed only.

### Temple Husk: `enemies/temple_husk/temple_husk.tscn`

```
TempleHusk (CharacterBody3D, temple_husk.gd, group "enemies")
├─ CollisionShape3D   built from radius and height in code
├─ Body               temple_husk.glb, scaled ×2.75, turned 180°
│  └─ AnimationPlayer library "husk"
├─ NavigationAgent3D
└─ HealthBar
```

## Responsibilities

| Question | Owner |
|---|---|
| Where is a player, what is it doing? | `Player.simulate()`, on the server; predicted on the owner's client |
| What does it look like? | `PlayerModel`, from the state the simulation sets |
| Who runs the simulation, with which input? | `PlayerNetworking` |
| What did the person press, where do they aim? | `PlayerInput` |
| Which enemy is meant? | `AttackTargeting` |
| When and where does an attack hit? | `AttackHits` |
| How hard? | `Player` and `EnemyAttack`, rolled on the server |
| What does an enemy do? | The enemy's script, on the server |
| When do enemies appear? | `EnemySpawner`, on the server |

## Physics layers

| Layer | Value | Who |
|---|---|---|
| 1 | `1 << 0` | Level: floor, walls, props |
| 2 | `1 << 1` | Players: collide with the level and grounded blockers. Teammate pairs are exempt. |
| 3 | `1 << 2` | Enemies: collide with the level and each other |

Players and husks pass through each other on purpose. The layers aren't named in the project settings; the constants are
in `player.gd` and `enemy_body.gd`. The blocking Ravager uses both layers 2 and 3 and tests all three.

## Groups

`players` (`Player.GROUP`) and `enemies` (`AttackTargeting.ENEMY_GROUP`). Targeting, hits, AI and spawning all find things
through these groups, so an enemy that shouldn't be hit (dying, emerging) leaves its group.
