# Gameplay and combat

Everything here is implemented unless it says otherwise. Numbers are the values in effect in the scenes on 2026-12-17.

## Controls

| Action | Keyboard / mouse | Gamepad (PlayStation) | Input action |
|---|---|---|---|
| Move | WASD | Left stick | `move_*` |
| Roll | Space | Cross | `dash` |
| Primary attack | Left button | Square | `attack_primary` |
| Special (jump) | Right button | Triangle | `attack_special` |
| Charge | Q | Circle | `attack_charge` |
| Ability tooltips | Hover | Touchpad, then d-pad | `ability_info` |
| Stats text | F3 | | `toggle_fps` |
| Enemy debug tint | F4 | | read in `EnemyDebug`, no input action |
| Quit | Esc | | `quit_game` |

## Player

### The simulation

`Player.simulate()` advances a player by exactly one physics tick from one input. The server, the owner's prediction and
replays after a correction all run it, so it must give the same result each time. The rules are in
[multiplayer.md](multiplayer.md#changing-the-player-simulation).

Order within a tick: cooldowns, facing, button presses (charge, then special, then primary, then roll), then one
movement: charge, special, attack, roll or running.

| Setting | Value |
|---|---|
| Health | 50 |
| Speed, acceleration, deceleration | 10 m/s, 70, 80 m/s² |
| Roll | 0.55 s (`player.tscn` overrides the script's 0.18), about 8.8 m from the clip, 2 s cooldown |
| Damage | 2–3 per hit, all attacks |

A roll has **no invulnerability**: `take_damage()` doesn't check it.

### Primary attack (Cinder Slash)

- Combo: `attack_slash_1` → `attack_slash_2` → finisher, then from the start. Finishers are `attack_spin_low` and `attack_spin_high`, equally likely.
- The finisher is picked by hashing the player id and attack number, not by a random generator, so every machine agrees.
- Every clip is stretched to `attack_duration` (1 s).
- A press in the last `combo_input_window` (0.2 s) before the hit is done, or later, queues the next attack. Earlier presses are ignored.
- `attack_speed` (1.5 per second) sets when a queued attack starts. It never cuts off a hit, which caps it near 3 per second.
- The player moves only with the clip's own steps, and stops 0.3 m from an enemy in the way (`attack_reach`).
- Roll, charge and a queued special can follow or cancel it.

### Special attack (Ground Slam)

- `attack_jump` at 1.5× speed. The leap lands where it was aimed, up to the clip's full distance.
- Enemies in the way don't stop it, so the player can land in a pack.
- It hits once, at clip time 0.88 s, in a 3 m circle centred 1 m ahead.
- No steering meanwhile. A roll can cancel it only after the landing.
- It has no cooldown.

### Charge (Blazing Charge)

- 8 m at 24 m/s, 5 s cooldown. Damages each enemy it passes once, within 0.4 m of the body.
- Walls and blocking enemies stop it. It can cancel a primary attack.

### Aiming

- **Mouse:** the enemy under the cursor (0.4 m margin), else the floor under the cursor.
- **Gamepad:** an enemy within 4 m and 60° of the stick or facing, favouring the last target. For the charge the range is the charge distance.
- Aim is worked out on the client and sent as a direction, because the server has no camera.

### Hits

`AttackHits.HITS` lists, for each clip, time windows and a sector: `[start, end, from angle, to angle]`. Times are clip
seconds at speed 1; positive angles are to the player's left. Each window damages an enemy once. Heights are ignored on
purpose. Only the server applies damage.

Reach for primary attacks is 2.3 m to the enemy's edge. An enemy's size comes from `get_radius()`.

Hits also carry a "knockback" vector. **It doesn't move anyone.** Its direction and strength only decide staggers:

| Hit | Strength |
|---|---|
| Slash | 150 |
| Finisher | 300 |
| Special | 350 |
| Charge | 500 |

## Player animation

- `PlayerModel` follows the state `Player` sets and how the body really moves on screen. It never changes the simulation.
- The tree (`player_animation_tree.tres`) is a state machine: Locomotion, Dash, Attack, Special, Charge.
- Clips come from `characters/animations/sword_and_shield.res`, built by `build_sword_library.gd`. Don't edit the `.res`.
- The build stores clip metadata the game relies on: `root_velocity`, `root_motion`, `root_yaw`, `strike_end`. The **server needs these too**, although it doesn't animate players.
- Root motion runs one tick late on purpose, because the `AnimationTree` starts a clip one tick late.
- Running speed and foot speed are matched, so feet don't slide. Re-measure `run_stride_correction` for a new body.
- `HandGripModifier` closes the right hand on the sword during clips with an open hand.

If attack clips or wind-ups change, do this in order: rebuild the library, re-measure `AttackHits`, then run
`bake_sword_arcs.gd`.

## Enemies

### What every enemy must provide

Ravager and Temple Husk inherit `EnemyBody`. Dummy remains independent. The shared contract is:

| Member | Used by |
|---|---|
| Group `enemies`; origin on the floor, facing -Z | Targeting, hits, spawner |
| `take_damage(amount, push)` | Player hits |
| `get_radius()`, `get_height()` | Targeting, hits (defaults 0.5 and 2.0) |
| `health`, `max_health`, `health_changed`, `died`, `is_dead` | Health bar, spawner |
| `restore_health(value)` | Late joiners, for enemies placed in a level |
| `spawned`, `emerge_after`, `hears`, `send_health_to(peer)` | Only if `EnemySpawner` makes it |

`EnemyBody` checks `blocks_movement()` when assigning collision layers. Ravager blocks players while grounded, Husk does not.

### Temple Husk

Small undead guardian, about the player's height. "Small" means players run through it.

| Setting | Value |
|---|---|
| Health | 20 |
| Notices / gives up at | 15 m / 30 m |
| Walk / run | 0.46 / 3.6 m/s |
| Turns | 8 rad/s |
| Attack reach | 1.4 m, 120° |
| One-hand attack | 2–4 damage, 2 s cooldown, `attack_1` or `attack_2` |
| Two-hand attack | 5–8 damage, 4 s cooldown, `attack_3` |
| Stagger | 0.5 s light, 1.1 s heavy |

Behaviour, server only:

```
IDLE → player noticed → WALK → after 2–4 s → SCREAM → RUN (until it gives up)
        target in reach for 0.5 s and an attack ready → ATTACK → back to the chase
        hit during a wind-up, or a heavy hit from the front → STAGGER
```

- A hit during an attack's wind-up interrupts it. After `max_interrupts` (1) the husk is **unstoppable** until one of its attacks reaches its hit moment. This stops players from locking it.
- A hit of at least `heavy_impulse` (300) from the front staggers it harder, also outside an attack, but not during an unstoppable wind-up. "Front" is within 100° either side.
- An attack's cooldown starts when the attack ends or is interrupted.
- The hit moment is the clip's `hit_time` metadata. The server reads it from its own `AnimationPlayer`, so **husk animations must keep running on the headless server**.
- It finds its way on the level's navigation mesh. Re-bake after moving walls or props ([command](godot-and-ziva.md#tools)).
- F4 tints it: yellow = a hit would interrupt, red = unstoppable, blue = staggered.

### Training dummy

`enemies/dummy/dummy.tscn`: a capsule in small, medium, big or custom size. Small ones don't block movement. No AI. Useful
for tests, not placed in any level now.

### Ravager

Run `main.tscn` offline to fight one placed Ravager. The animation preview hotkeys are retired.
Stage 3 defaults are provisional. Tune the inherited inspector properties and the Swipe and Jump
`EnemyAttack` resources on `enemies/ravager/ravager.tscn`.

- Idle until a player comes within 15 m, retain the target to 30 m. Run at 5.5 m/s with playback
  matched to actual ground travel. Pivots over 70 degrees use a 90 degree turn at 3.5x.
- The 1.05 m radius, 3.7 m high capsule blocks players. Health is 60. No stagger yet.
- Plan two or three swipes with a 50% chance each. Pick either starting hand and alternate.
  A retreat can still end the sequence after one swipe.
  Each deals 3–5 once at frame 40 in a 120 degree sector reaching 2.6 m to the player's edge.
  All swings and recoveries use `swipe_speed` (1.45x). Check distance at frame 62
  and overlap the end of the returning step with the opposite clip's first nine
  frames. Hits are 1.45 s apart and the third lands about 3.85 s after the opener starts.
  A planned jump after the last swipe uses `chain_delay` (0.35 clip seconds).
  Beyond `attack_radius * chain_range_multiplier` (5.2 m centre to centre),
  cancel the remaining swipes and try a jump regardless of the finisher roll. If blocked,
  out of range or on cooldown, finish recovery and resume pursuit. Completed multi-swipe
  combos have a 75% chance of chaining a ready jump in melee. Pause 1 s between sequences.
- Each target acquisition starts `jump_aggro_delay` (2 s by default, 0 disables it).
  Ravager can run and swipe immediately. All jumps, including finishers, wait for both
  the delay and any existing jump cooldown to expire.
- Jump from 6 m away, or closer for a retreating target. The server locks aim at takeoff.
  It predicts 90% of movement directly away (`retreat_weight`) and 50% of sideways or
  approaching movement (`prediction_weight`) to limit overshoot on turns. Set both to 1
  for full prediction. Travel is capped at 14 m, leaving 0.25 m between capsule edges if possible.
  From takeoff (0.4 clip seconds) until impact, players can walk, roll or charge underneath.
  Walls and other enemies still stop the capsule. At impact, blocking resumes immediately
  except for players already inside the capsule. Each can move clear before blocking resumes
  for them. This exception affects movement only. The slam still hits players in range.
  After the apex the descent runs at 2x. The impact deals 6–9 to every player within 3 m
  of the landing (to player edge). The 4 s jump cooldown starts after recovery.
- At zero health, disable collision and targeting immediately and remove after Die finishes.
  Stage 4 should start the dissolve there. No Ravager VFX or wave spawning yet.

### Waves

`EnemySpawner` is disabled for Ravager review. When enabled the first wave starts after 6 s,
then every 18 s, 2 enemies each, at most 8 alive including placed enemies.
Points within 3 m of a player or enemy are skipped. Each enemy shows a rune circle for 1.5 s, then forms over 1.4 s.
While emerging it can't act, be hit or be targeted.

### Adding an enemy

1. Make a folder `enemies/<name>/` with scene, script, `model/` and `tools/`.
2. Provide the contract above. Use `EnemyAttack` resources for attacks.
3. Run the AI on the server only and sync as described in [multiplayer.md](multiplayer.md#enemies).
4. Reuse `EnemyBody` for compatible humanoids. Discuss changes to the Husk's behaviour first.

## Effects

Effects are visual only, run separately on every machine and switch themselves off on the headless server.

| Effect | Trigger |
|---|---|
| `SwordEmbers` along `SwordArcs` | Each swing and the slam's downswing |
| `ChargeFx`, `ChargeGhosts`, `DustPuffs` | During the charge |
| `GroundCracks`, `ImpactSparks`, `DustPuffs` | The slam landing |
| `IchorSpray` | A husk is hit (the server sends direction, height and strength) |
| `BodyDissolve` | Death (`ashen`, black ash) and spawning (glowing edge) |
| `SpawnRift` | A spawn's rune circle with closing rings |

Sword trails follow baked arcs, not the blade, so hand jitter doesn't show.

## HUD

- Player health, top left. The lost part turns white, then shrinks; enemy bars do the same.
- Abilities, bottom centre: charge, primary, special, roll. On cooldown the icon is greyed out with the seconds left.
- Tooltips fill in the player's current numbers, so add new numbers in `_numbers()` instead of typing them into text.
- Ability names, icons and texts live in `ABILITIES` in `ability_hud.gd`.
- Stats, bottom left: FPS, ping, resolution, F4 state.
