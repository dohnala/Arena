# Vision, status and roadmap

Snapshot: 2026-12-17, commit `5f277d6` plus the late-join fix, game version 0.2.0 (in development), network protocol 18.
Labels are explained in [README.md](README.md#how-facts-are-labelled).

## The game

**Arena is an isometric action game in the spirit of *Hades*, played online by up to three people.**
Players run, roll and fight undead temple guardians with melee combos in one room, the Ancient Temple.

### Long-term vision

What the owner has **stated**:

- A game "similar to Hades": its camera, dash, aim assist, health bars and stylised look are the named references.
- Publishing on Steam, with Steam multiplayer, friends and lobbies. The network code was designed so this can be added.
- More levels with other themes. Theme-specific assets therefore live inside their level's folder.
- More than one playable character. Damage settings were requested per character; the warrior is the only one so far.
- Stat modifiers: flat and percentage damage bonuses, a damage bonus for the special attack, bigger attack radius, faster attacks.
- A system of attributes, buffs, debuffs and abilities.
- Closed doors that are unlocked and replaced by open ones.

What is **not decided** (ask, don't assume): the core loop (runs, rooms, waves, score), win and lose conditions,
what happens when a player dies, progression and rewards, story, and whether players ever fight each other.
Today players can't damage each other, because attacks only look for enemies.

## Implemented

| Area | What works |
|---|---|
| Movement | Camera-relative run with acceleration, root-motion roll (dash) with cooldown |
| Attacks | Three-step primary combo, aimed jump attack, charge |
| Aiming | Mouse targeting and gamepad aim assist; attacks stop at striking distance |
| Damage | Per-clip hit windows and arcs, whole-number damage rolled by the server |
| Animation | Warrior with retargeted Mixamo clips, shortened wind-ups, root motion and rotation, stride matching |
| Player effects | Ember sword trails, charge embers, ghosts and dust, ground cracks, sparks and dust on the slam |
| Temple Husk | Idle, chase, scream, run, two attacks, staggers, navigation, network sync |
| Husk effects | Ichor spray and floor stains, death into black ash, rune-circle spawn |
| Enemy waves | Timed spawner with a cap, visible to late joiners |
| HUD | Player health, four abilities with cooldowns, bindings and tooltips, enemy health bars, FPS/ping |
| Multiplayer | Dedicated server, version check, one lobby of 3, prediction, interpolation, reconnect |
| Level | Ancient Temple with walls, props, braziers, banners, navigation mesh |
| Release | Export and deploy scripts, hosted Linux server, tag `v0.1.0` |

## Partially implemented

| Feature | What exists | What is missing |
|---|---|---|
| Player health | Takes damage, synced, shown in the HUD | Nothing happens at 0: no death, revive, respawn or healing |
| Player hit reaction | `take_damage()` receives the push; the library has `impact_*` and `death_*` clips | They aren't used |
| Damage modifiers | `roll_damage()`, `get_primary_attack_distance()` and `get_special_attack_distance()` are the places for them | No modifiers |
| Enemy waves | Fixed interval, one enemy type, endless | No escalation, no end, no rewards |
| Doors | `door_closed` prop | No open variant in the project, no unlocking |
| Steam | `NetworkTransport` and `LobbyService` base classes | No Steam code |
| Lobbies | One lobby per server process, joined automatically | No lobby choice, invites or names |
| Gamepad UI | Bindings and tooltips for PlayStation-style buttons | No other button styles |
| Training dummy | Scene and script work | Not placed in any level |

## Not implemented

Sound and music, menus and settings, saving, progression, more enemies, bosses, more levels, more characters,
attributes/buffs/debuffs, automated tests, continuous integration.

## Known bugs

| Bug | Evidence | Where |
|---|---|---|
| `!is_inside_tree()` error when the server quits and the local player is removed | Seen in a test; harmless so far | `camera/camera_follow.gd`, `_process()` |

## Technical debt and risks

- **Public repository with raw Mixamo files.** On 2026-12-17 the GitHub repository answered unauthenticated requests, and 63 raw Mixamo FBX files are tracked. The project's notes say Mixamo forbids redistributing raw files. The owner must decide; don't rewrite history on your own.
- **The newest visuals weren't tested online.** Spawn, death and late join passed an online test, but before the ash style, the rune image, the closing rings and the smaller circle. Those were checked in offline renders only.
- **Attack reach is predicted against moving enemies.** `Player.simulate()` reads enemy positions. A client sees husks about 7 ticks plus latency in the past, so client and server can disagree on where an attack stops, causing a correction. Comments saying enemies are "part of the level" date from the dummies.
- **Enemy networking is copied, not shared.** `Dummy` and `TempleHusk` each have their own health RPC, and the husk carries its own state sync. A second moving enemy is the moment to extract a base; agree on it first.
- **`EnemySpawner` expects the husk's fields** (`spawned`, `emerge_after`, `hears`, `is_dead`), so another `enemy_scene` needs them too.
- **Large scripts:** `player.gd` and `temple_husk.gd` are both over 800 lines.
- **No automated tests.** Checks are a headless parse, throwaway scripts and playing.
- **Unused content:** `levels/level_1.tscn`, the grid tile material, the ribbon trail (`SwordFx`, `TrailStyle.RIBBON`) and the flame card (`ChargeFx.use_embers = false`). The last two are kept as alternatives.
- **`run_server.bat` runs `builds/server/ArenaServer.console.exe`**, the editor's export path. `export_builds.ps1` writes to `builds/<version>/` instead, so the two don't meet.
- **Four abilities on a three-slot HUD slab:** the backplate art was painted for three.
- **Sample output in `server-operations.md`** shows older log wording.

## Next steps

**The owner has not chosen the next feature.** The Temple Husk plan had five phases (model, animations, AI, hit
reactions, VFX) and all are done. The owner then asked for a "phase 6", which was never defined.

Suggested candidates, none agreed:

1. Player death and respawn or revive: the biggest gap in the loop.
2. Sound.
3. A balancing pass (the F4 debug view exists for it).
4. Wave progression.
5. A second enemy type.
6. The modifier system, built the way [decisions.md](decisions.md#no-godotgas) describes.
