# Vision, status and roadmap

Use [Roadmap 1.0](roadmap-1.0.md) to choose and track v1.0 topics.
This page records implementation details, approvals and known issues.

Development snapshot on 2026-12-20, game version 0.2.0, network protocol 47.
Labels are explained in [README.md](README.md#how-facts-are-labelled).

## The game

**Phase 4 complete.** Camera impacts, enemy flashes, the player damage vignette
and combat audio for the Warrior, Temple Husk and Ravager are implemented.

**Phase 5A combat audit.** The temple has one Temple Husk at (6, 0, 2) and
one Ravager at (2, 0, −6). Waves remain disabled.

Ten fixed 60 FPS offline runs used held primary from spawn with scripted aim at
the Husk, then the Ravager. No movement input, rolls or abilities. Attack lunges
remained active. All ten cleared in 18.18–20.18 s with 2–19 of 50 HP remaining.
This tests the cost of ignoring defense with accurate aim in this encounter only.
At baseline all four damaging moves rolled 2–3 per target. The two spins cover 360 degrees.
At two walls, Charge travelled about 1 cm with no hit and spent its 5 s cooldown.
A similarly short Charge against the Ravager dealt damage.

**Phase 5B.1 approved.** Slash, finisher, Charge and Ground Slam now
use 100%, 160%, 200% and 300% of base damage respectively. Tooltips show the
resulting per-target ranges. Repeating the ten held-primary trials yielded ten
clears averaging 15.02 s and 22.7 HP remaining. Attack cadence, cooldowns,
enemy health and stagger strengths are unchanged.

**Phase 5B.1a approved.** Outgoing damage numbers pop above
each enemy's health bar and fade independently. Only the attacker sees them.
**Phase 5B.1b approved.** Overlapping numbers separate and passed local multiplayer checks.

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

- A [training mode](roadmap-1.0.md#training) with configurable character progression, enemies and difficulty.
- A game "similar to Hades": its camera, dash, aim assist, health bars and stylised look are the named references.
- Publishing on Steam, with Steam multiplayer, friends and lobbies. The network code was designed so this can be added.
- More levels with other themes. Theme-specific assets therefore live inside their level's folder.
- More than one playable character. Damage settings were requested per character; the warrior is the only one so far.
- Stat modifiers: flat and percentage damage bonuses, a damage bonus for the special attack, bigger attack radius, faster attacks.
- A system of attributes, buffs, debuffs and abilities.
- Closed doors that are unlocked and replaced by open ones.

The owner wants runs through connected rooms, shops, upgrades and permanent progression.
Open decisions include wave structure, scoring, win and loss conditions, what happens after death,
reward rules, story and whether players ever fight each other.
Today players can't damage each other, because attacks only look for enemies.

## Implemented

| Area | What works |
|---|---|
| Movement | Camera-relative run with acceleration, root-motion roll (dash) with cooldown |
| Attacks | Three-step primary combo, aimed jump attack, charge |
| Aiming | Mouse targeting and gamepad aim assist; attacks stop at striking distance |
| Damage | Per-clip hit windows and arcs, whole-number damage rolled by the server |
| Animation | Warrior with retargeted Mixamo clips, shortened wind-ups, root motion and rotation, stride matching |
| Player effects | Silver Edge ribbon and faint graphite blade wisps by default. Original fire trails remain available via TrailStyle.EMBERS. Charge ghosts and dust, ground cracks, sparks and dust on the slam |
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

Phase 5B.2a approved. At 60 Hz a sustained combo takes 108 ticks
(34 after each slash and 40 after either spin). Clip playback is unchanged.
Phase 5B.2b approved. The last swing restores steering speed over 150 ms
from its chain point.

Phase 5B.2c validation found two issues addressed in 5B.2d and 5B.2e. Rendered keyboard/mouse and
controller input tests chained through both slashes, spin, Slam, roll and
buffered Charge, then resumed held primary and returned to locomotion on release.
The ten 60 FPS held-primary trials above now averaged 14.07 s and 26.7 HP.
In a separate comparison (seeds 4720–4729, same encounter, varying only
slash_chain_ratio), 1.0 averaged 15.61 s and 19.3 HP versus 13.97 s and
27.8 HP at 0.85. All cleared. The Husk reached its attack hit moment in
7/10 versus 0/10 trials. Stagger entries rose from one to two per trial.
A trace showed two finishers restarting the opening scream after stagger,
outside the wind-up interrupt budget.

Phase 5B.2d approved. Close or fast approaches skip both enemy
introductions. Each enemy gets one chance and the world spaces cries by 12 s.
An interrupted scream no longer restarts. At the solo spawn both enemies
skip their introductions. Repeating seeds 4720–4729 yielded ten clears and
25.1 HP remaining on average. The Husk still reached its hit moment in 0/10.
In a trace, a heavy hit staggered it while idle, then a later spin interrupted
its attack. No stagger changes made.

Phase 5B.2e approved. Warriors pass through teammates on both
server and clients. The close-following and three-player crossing checks
passed with protocol 42 (see multiplayer.md).

Phase 5B.3 approved as an audit only. With the Ravager disabled (60 FPS, seeds 4720–4724),
held primary killed the 20 HP Husk in 4.32–4.82 s from spawn before its first
strike. A temporary 100 HP control reached 1–2 strikes in 12 s under the same
pressure. Synthetic frontal heavy hits 0.9 s apart kept restarting the 1.1 s
stagger before any attack started. This bypasses the wind-up interrupt limit.
Suggested: retain current tuning and revisit stagger refresh for durable variants.

Stated direction: build a varied, tunable enemy pool first. Players will choose
room paths toward a boss and get a progression opportunity in each room.
Balance encounters against expected player progression when those rooms exist.

Phase 5B.4a approved. Charge uses five per-target tiers of
120–200% by forward distance at first contact. The tooltip shows 2–6 damage
per enemy and up to 200% of base. Blocked attempts spend the 5 s cooldown.
Phase 5B.4b approved. Charge stops on first contact. The angled
wall test now stops in one tick after 1.3 cm instead of sliding 11.19 m.
Phase 5B.4c approved. All 72 distance calculations, 14
in-level tier probes and 11 obstacle/path cases passed. A blocked Charge
accepted a buffered retry at tick 300. Static multiplayer stops matched.
A moving Ravager produced a temporary 0.73 m correction at 100 ms simulated
RTT (see multiplayer.md). Deferred by the owner to a dedicated multiplayer
phase. No gameplay changes in this audit.

Phase 5B.5 approved as an audit
only. Slam dealt damage on tick 37 and accepted movement or a buffered roll
on tick 39.

Phase 5B.6a approved. Roll now travels 6.5 m over 0.42 s,
clearing 3.5 m on tick 12 and ending on tick 26 at 60 Hz. The tooltip
shows the configured distance.
Phase 5B.6b approved. The first 150 ms of Roll prevent damage.
Phase 5B.6c approved. Roll preserves the earned primary combo
step for 500 ms after recovery. Combo indicator deferred to the final UI pass.
Dedicated Roll attack deferred. Phase 5B.6d Roll validation complete,
awaiting review before Phase 5C group tests. See [combat feel](combat-feel.md)
for the baseline and future critical hits, executions, elemental effects and combo UI.

Phase 5B.7b approved. Shared server poise replaces the Husk's
interrupt rules. Breaks use hit_small or hit_big with one pain grunt.
F4 shows aligned poise and blue stagger locally. A repeat hit cannot restart a break.
In 40 seeded solo temple trials with a stationary player holding primary and
the Ravager disabled, the Husk damaged the player in 36 at 20 HP and all 40
at the trial setting of 22 HP. No guaranteed strikes.

Phase 5B.7c validation approved. At 60 Hz the Husk refilled after 48
stagger ticks and could break again after 90 more. A subthreshold hit kept
the attack active, a break cancelled it and the next attack dealt damage.
Late clients can see health before poise. See multiplayer.md for the startup
gap investigation. No combat tuning or protocol changes in this validation.

Phase 5B.7d animation and 5B.7e Ravager poise approved.
Ravager has 140 poise. Only Charge or Slam against a grounded Ravager can
break it. The 1.2 s clip plays at 80% speed over the 1.5 s opening.
F4 shows both enemy meters. Try a full primary combo, Charge and Slam.
Phase 5B.7f approved. Ravagers show light-blue “Staggered” text at 24 px
at 1080p. No Husk label or balance changes.
Review Cinder Slash's base 1.5/s tooltip against the sustained 1.8 s combo.
Temple Husk primary impacts await in-game review. Slash 1 plays C and Slash 2
plays 3, selected by the actual swing even when another Warrior hits between them.

Ravager Stage 4 still requires owner approval after each effect.
The landing effects are approved. Ravager spawn VFX are deferred until the spawning system is decided.

Suggested candidates, none agreed:

1. Decide whether to respawn or revive fallen players.
2. A balancing pass (the F4 debug view exists for it).
3. Wave progression.
4. The modifier system, built the way [decisions.md](decisions.md#no-godotgas) describes.
