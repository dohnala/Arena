# Vision, status and roadmap

Development snapshot on 2026-12-19, game version 0.2.0, network protocol 40.
Labels are explained in [README.md](README.md#how-facts-are-labelled).

## The game

**Phase 4 complete.** Camera impacts, enemy flashes, the player damage vignette
and combat audio for the Warrior, Temple Husk and Ravager are implemented.
The temple still uses the single-Ravager audio test layout. Phase 5 is undecided.

**Temporary offline pause.** P pauses `main.tscn` run offline and shows "Paused";
P resumes (`OfflinePause`). Online, P does nothing. A pause menu for keyboard and
controller is **stated** for later and will replace it.

Ravager and Temple Husk face the target before committing each swing and hold that facing through
recovery. The Husk's two-handed overhand uses an expanding arc. The fixed crimson cone counts down to the server hit, including for late joins.

**Phase 2 approved with a 150 ms input buffer.** The combo and buffered
transitions ran at fixed 30, 60 and 120 FPS with injected mouse/keyboard and joypad
events. A 900-tick offline replay check found no divergent states or overlapping actions.
See [multiplayer testing](multiplayer.md#testing) for a position correction near walls.
**Phase 4A approved.** The local camera reacts to confirmed hits,
incoming damage and Ground Slam landing. Tune Camera Impact on the Camera node.
**Phase 4B approved.** Enemy flashes and the local damage vignette are in place.
**Phase 4C.2 approved in game.** The Warrior's primary combo plays ten blade sweeps across four clips.
**Phase 4C.3 approved in game.** Confirmed wounds play the Round 4 light or heavy
wet cut on Temple Husk and metallic clash on Ravager. One sample per material
and strength.
**Phase 4C.4 approved in game.** Primary attacks use D1–D4 at 35% per regular
swing and F1/F3 at 85% per finisher.
**Phase 4C.5 approved in game.** Rolls play D1–D3 with a 40% chance of R1 or R2.
**Phase 4C.6 approved in game.** Charge plays D1–D3 and C1/C2 on every launch,
plus S2 when blocked.
**Phase 4C.7 complete.** Cataclysm approved in game. Every Ground Slam
uses one of G1–G3 without consecutive repeats.
**Phase 4D.1 Temple Husk voice approved takes in game.** Scream A3/B3, idle groan 2 and
death cry 3.
**Phase 4D.2 Husk attack layers in game.** Effort L2/H1, arm swing L1/H4 and Warrior
hit L1/H1, protocol 36.
**Phase 4D.3 Husk footsteps in game.** Wet soft step 2 at measured walk and run
landings.
Husk sound variation: pitch ±2.5% (`pitch_variation` 1.025, also the Warrior hit),
volume ±1 dB on every Husk sound; sword impacts on the Husk keep their pitch (`impact_pitch_variation`
1). The earlier ±6% was too much.
**Phase 4D.4 Husk pain grunts in game** (light dry 2, wet 1, wet 2; heavy 2, 3).
**Phase 4D.5 Husk dissolve whoosh in game** (dark whoosh 1 and 3).
**Husk aggro and death falls.** It screams on sight and always runs (walk kept, unused).
It falls with `die_forward` or `die_backward` by the killing blow's direction, then
dissolves halfway through the fall with the whoosh.
**Husk sword impacts per attack** (protocol 37): slash light 4, finisher jump 4, Ground
Slam jump 1, Charge heavy 4, plus the killing-blow layer overkill 2.
For audio testing the level has one Ravager at (2, 0, −6) and no Husks.
The original (−2, 0, −10) clipped the raised head at the top of the opening view.
**Phase 4C.8 approved.** Six worn stone steps without immediate repeats, about 15 dB below combat.
**Phase 4C.9 approved.** Warrior small pain S1/S2 at 65%, heavy H1/H2 and
death D1/D2 at 100%. Protocol 38 carries pain severity on confirmed hits.

**Phase 3 approved with hold to attack.** Phase 3B validation passed with injected
mouse/keyboard and gamepad events at fixed 30, 60 and 120 FPS. Replaying 1,800 ticks
produced no divergent states or overlapping actions. See [multiplayer tests](multiplayer.md#testing).

**Phase 2A approved.** Ground Slam cancels primary attacks immediately, has a 5 s cooldown
from takeoff and returns control on landing. Ready rolls take priority and remain fully
committed. Phase 1B and 1C introduced steering on all combo steps at 6 m/s.

**Phase 1A approved.** For the movement-only test open
`characters/animations/temple_locomotion.tscn` and press F6. This offline test starts in
mouse aim with the normal follow camera and player collision. AI and combat are disabled.
For the grid open `characters/animations/locomotion_preview.tscn`
and press F6. WASD moves at up to 8 m/s on a metre grid, F switches between fixed and mouse
facing, Space toggles quarter speed and Esc exits. Mouse facing uses the camera ray at the
Warrior's pivot height so moving the cursor up faces up. This standalone preview leaves the arena
unchanged.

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
what happens after death, progression and rewards, story, and whether players ever fight each other.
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

Ravager is in Stage 4 review. Fissure glow is off for the Phase 4B playtest. Molten sword cuts remain enabled.
Impact effects are approved. The black ash dissolve starts halfway through Die and is ready for review.
It plans two or three swipes with equal probability.
Swipes blend during the end of the returning step,
with the same playback speed throughout and three hits in about 3.85 s.
All jumps wait 2 s after target acquisition by default.
Jump aim leads retreats by 90% and sideways or approaching movement by 50%.
A crimson landing warning shows the damage radius and an expanding ring counts down to impact.
The landing scatters dust and loose stone over short dark fractures.
Ravager stops at 3.4 m, hits up to 3.7 m and aims to land 3 m from the player.
Retreating beyond 5.2 m cancels remaining swings
and triggers a jump attempt. The temple has one [Ravager](gameplay-and-combat.md#ravager) and
one Temple Husk. Waves remain disabled. Run main.tscn offline or use a matching
protocol 33 client and server. Stages 1–3 were approved. Spawn VFX are on hold.

| Feature | What exists | What is missing |
|---|---|---|
| Player health | At zero HP the Warrior falls, loses control and drops enemy aggro | No revive, respawn or healing |
| Player hit reaction | Brief upper-body overlay and directional blood spray on enemy hits | No input lock or pushback |
| Damage modifiers | `roll_damage()`, `get_primary_attack_distance()` and `get_special_attack_distance()` are the places for them | No modifiers |
| Enemy waves | Fixed interval, one enemy type, endless | No escalation, no end, no rewards |
| Doors | `door_closed` prop | No open variant in the project, no unlocking |
| Steam | `NetworkTransport` and `LobbyService` base classes | No Steam code |
| Lobbies | One lobby per server process, joined automatically | No lobby choice, invites or names |
| Gamepad UI | Bindings and tooltips for PlayStation-style buttons | No other button styles |
| Training dummy | Scene and script work | Not placed in any level |

## Not implemented

Other audio and music, menus and settings, saving, progression, bosses, more levels, more characters,
attributes/buffs/debuffs, automated tests, continuous integration.

## Known bugs

| Bug | Evidence | Where |
|---|---|---|
| Repeated light Husk stagger can miss its recoil and grunt on clients | Reported during Phase 4D.4 | `enemies/temple_husk/temple_husk.gd` |
| `!is_inside_tree()` error when the server quits and the local player is removed | Seen in a test; harmless so far | `camera/camera_follow.gd`, `_process()` |

## Technical debt and risks

- **Raw Mixamo sources.** The owner approved including these files in the repository. The repository was publicly accessible on 2026-12-17. The project's earlier notes flag a redistribution concern. Repository approval does not establish third-party licensing rights.
- **The newest visuals weren't tested online.** Spawn, death and late join passed an online test, but before the ash style, the rune image, the closing rings and the smaller circle. Those were checked in offline renders only.
- **Attack reach is predicted against moving enemies.** `Player.simulate()` reads enemy positions. A client sees husks about 7 ticks plus latency in the past, so client and server can disagree on where an attack stops, causing a correction. Comments saying enemies are "part of the level" date from the dummies.
- **Blocking enemies and prediction.** Players can pass under an airborne Ravager. Test for movement corrections when crossing at takeoff or impact under lag.
- **`EnemySpawner` expects `emerge_after`** from the Husk. `EnemyBody` supplies `spawned`, `hears` and `is_dead`. Ravager is still placed only.
- **Large scripts:** `player.gd` is over 800 lines.
- **No automated tests.** Checks are a headless parse, throwaway scripts and playing.
- **Unused content:** `levels/level_1.tscn`, the grid tile material, the ribbon trail (`SwordFx`, `TrailStyle.RIBBON`) and the flame card (`ChargeFx.use_embers = false`). The last two are kept as alternatives.
- **`run_server.bat` runs `builds/server/ArenaServer.console.exe`**, the editor's export path. `export_builds.ps1` writes to `builds/<version>/` instead, so the two don't meet.
- **Four abilities on a three-slot HUD slab:** the backplate art was painted for three.
- **Sample output in `server-operations.md`** shows older log wording.

## Phase 4E — Ravager audio complete

**Phase 4E.1 approved.** Ravager aggro uses Ancient Predator A1 and A2 without
immediate repeats during the Mixamo roar.
**Phase 4E.2 approved.** Idle breaths B2–B4 and growls G1/G2 share the roar voice.
**Phase 4E.3 approved.** F1 follows run contacts at Husk-like volume. M1 follows
60% of steps. Running reuses the approved breaths and growls at shorter intervals.
**Phase 4E.4 and swipe contact from 4E.6 approved.** E1/E2 alternate with
S4 on both hands. Successful swipes alternate I1+I3 and I1+I4 (mix B).
**Phase 4E.5 and jump contact from 4E.6 approved.** Cataclysm version 3
plays on both hits and misses, with a separate crush for each Warrior hit.
Use the normal 15 m detection range for playtests. The opening
roar now leaves two seconds for pursuit on foot before jumps become eligible.
**Phase 4E.7 approved.** Ravager pain uses L3 at 50% and alternating H1/H2
on all nonlethal heavy hits, with about ±2.5% pitch variation.
**Phase 4E.8 approved.** Fallen Beast and Shattered Obsidian alternate
across Ravager deaths. Both enemies now use EnemyBody's kill and dissolve sounds.

## Next steps

Ravager Stage 4 still requires owner approval after each effect.
The landing effects are approved. Ravager spawn VFX are deferred until the spawning system is decided.

Suggested candidates, none agreed:

1. Decide whether to respawn or revive fallen players.
2. A balancing pass (the F4 debug view exists for it).
3. Wave progression.
4. The modifier system, built the way [decisions.md](decisions.md#no-godotgas) describes.
