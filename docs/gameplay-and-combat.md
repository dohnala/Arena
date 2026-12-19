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

Each tick updates cooldowns and facing, then starts at most one action. A ready roll takes
priority over charge, then Ground Slam, then primary. Unavailable actions yield to the next
eligible press. Rolls, charge travel and airborne leaps remain committed.

### Input buffering

- One pending action can wait up to `input_buffer_duration` (0.15 s, nine ticks at 60 Hz)
  for roll, charge, landing or a cooldown. Both the action lock and cooldown must clear
  within that same window. Zero disables early presses. Movement always uses current input.
- A newer eligible press replaces the pending action, except primary cannot overwrite a
  pending roll. Execution, expiry and death clear the slot. The primary combo still uses
  its own acceptance window. An early combo press cannot enter the general buffer.
- Primary and charge keep the requested direction. Aimed slams remember the ground point
  and recompute travel from takeoff, capped by the clip. Rolls use the current movement
  direction or the heading saved on press if movement has stopped.
- The charge pose waits one physics tick before fading to locomotion so the next action
  can play directly. This does not extend the movement lock.

| Setting | Value |
|---|---|
| Health | 50 |
| Speed, acceleration, deceleration | 10 m/s, 70, 80 m/s² |
| Roll | 0.55 s (`player.tscn` overrides the script's 0.18), about 8.8 m from the clip, 2 s cooldown |
| Damage | 2–3 per hit, all attacks |

A roll has **no invulnerability**: `take_damage()` doesn't check it.

Nonlethal damage layers the upper-body rotation changes from `reaction_hit_small`
over the current action. PlayerModel's `hit_reaction_speed` defaults to 1.35×
(about 0.52 s). `hit_reaction_strength` scales the rotation to 115% while idle
or moving. Attacks, rolls and charges use `hit_reaction_action_strength` (70%).
Movement, damage windows and input timing stay unchanged.

Enemy hits, including lethal ones, throw 20 dark red, black-edged drops from
the Warrior's chest. Adjust **Health → Blood Drop Count** on Player. Zero
disables the spray. The shared `IchorSpray` uses a short 0.53 s burst without
floor stains. Swipe and claw directions approximate hand travel around each
clip's hit frame. The Husk's two-handed slam drives blood down and forward.
The Ravager's jump sprays away from the landing point for each victim.

At zero HP the server picks one of two deaths. The Warrior stops acting, loses
collision and holds the last frame. Both enemy types skip dead players when
choosing targets and applying hits. Surviving players can still draw aggro.

### Primary attack (Cinder Slash)

- Combo: `attack_slash_1` → `attack_slash_2` → finisher, then from the start. Finishers are `attack_spin_low` and `attack_spin_high`, equally likely.
- The finisher is picked by hashing the player id and attack number, not by a random generator, so every machine agrees.
- Every clip is stretched to `attack_duration` (1 s).
- Hold primary to repeat the combo at the same cadence as timed taps. Each automatic swing uses current aim and locks it for that swing. Release finishes the current swing and preserves deliberate queued taps.
- Holding resumes from the opener after a roll, charge or Ground Slam landing. Buffered actions take priority. Disable `PlayerInput.hold_to_attack_enabled` locally for taps only.
- A press in the last `combo_input_window` (0.2 s) before the hit is done, or later, queues the next attack. Earlier presses are ignored.
- `attack_speed` (1.5 per second) sets when a queued attack starts. It never cuts off a hit, which caps it near 3 per second.
- All three combo steps can be steered at 60% of run speed (6 m/s, `slash_speed_ratio`). Movement can begin mid-swing.
  The first two slashes use measured stride length and actual travel for leg cadence.
  The hit sector follows the player but keeps the aim supplied with the press. The next swing uses its own aim.
- Without movement input a primary attack uses the clip's own steps, stopping 0.3 m from enemies.
  Once steering takes over, releasing movement brakes without resuming the lunge. Each new slash checks input again.
  Both spins retain their full-body rotation. A roll after braking follows the last movement direction.
- Ready rolls, charges and Ground Slams immediately cancel any combo step and clear a queued
  follow-up. A cancelled swing loses any remaining damage window.

### Special attack (Ground Slam)

- `attack_jump` at 1.5× speed. The leap lands where it was aimed, up to the clip's full distance.
- Enemies in the way don't stop it, so the player can land in a pack.
- It hits once, at clip time 0.88 s, in a 3 m circle centred 1 m ahead.
- No steering or cancellation in flight. At landing (about 0.63 s after takeoff), held movement,
  a primary press, a ready charge or a ready roll can interrupt recovery. With no input the
  animation finishes naturally at about 1.34 s.
- The 5 s cooldown starts at takeoff (`special_cooldown`). The icon and tooltip use the same
  cooldown display as Blazing Charge. Cancelling recovery does not reset the timer.

### Charge (Blazing Charge)

- 8 m at 24 m/s, 5 s cooldown. Damages each enemy it passes once, within 0.4 m of the body.
- Walls and blocking enemies stop it. It can cancel a primary attack.

### Aiming

- **Mouse:** the enemy under the cursor (0.4 m margin), else the floor under the cursor.
- **Gamepad:** an enemy within 4 m and 60° of the stick or facing, favouring the last target. For the charge the range is the charge distance.
  A queued primary retains the previous in-range enemy if the movement stick points away and finds no new target.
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

- Face the target before committing and hold through recovery. All three attacks use
  the same fixed sector as the hit test. The two right-hand claws sweep a line across
  it (1.03 and 1.28 s). The two-handed overhand expands an arc outwards (1.47 s).
  The shared warning reads the clip's hit time and clears on hit, interruption or death.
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

Run `main.tscn` offline to fight one Ravager and one Temple Husk. The animation preview hotkeys are retired.
Stage 3 defaults are provisional. Tune the inherited inspector properties and the Swipe and Jump
`EnemyAttack` resources on `enemies/ravager/ravager.tscn`.

- Idle until a player comes within 15 m, retain the target to 30 m. Run at 5.5 m/s with playback
  matched to actual ground travel. Pivots over 70 degrees use a 90 degree turn at 3.5x.
- The 1.05 m radius, 3.7 m high capsule blocks players. Health is 60. No stagger yet.
- Plan two or three swipes with a 50% chance each. Pick either starting hand and alternate.
  A retreat can still end the sequence after one swipe.
  Stop at 3.4 m centre to centre (`Combos → Stopping Distance`) and wait 0.25 s
  before the first swipe. The Ravager holds position if the player comes closer.
  Each swipe deals 3–5 once at frame 40 in a 120 degree sector reaching 3.2 m
  to the player's edge (3.7 m centre to centre). Stopping distance is capped just inside reach.
  Each swipe draws the jump warning's red rim and fill over the forward sector
  defined by attack_radius and attack_arc. Face the target before committing each
  swing. Hold facing through recovery so a sidestep can clear the fixed cone. A line
  sweeps from the active hand to the opposite edge over the clip's windup,
  using playback position divided by hit_time. The entire sector hits at once.
  Remote players receive the countdown directly from the server.
  All swings and recoveries use `swipe_speed` (1.45x). Check distance at frame 62
  and overlap the end of the returning step with the opposite clip's first nine
  frames if still aligned. Otherwise switch to idle and face the target at turn_speed
  before starting the next swipe. Losing the target or exceeding chain_distance while
  turning ends the combo. Hits are 1.45 s apart plus any realignment time.
  A planned jump after the last swipe uses `chain_delay` (0.35 clip seconds).
  Beyond `chain_distance` (5.2 m centre to centre),
  cancel the remaining swipes and try a jump regardless of the finisher roll. If blocked,
  out of range or on cooldown, finish recovery and resume pursuit. Completed multi-swipe
  combos have a 75% chance of chaining a ready jump in melee. Pause 1 s between sequences.
- Each target acquisition starts `jump_aggro_delay` (2 s by default, 0 disables it).
  Ravager can run and swipe immediately. All jumps, including finishers, wait for both
  the delay and any existing jump cooldown to expire.
- Jump from 6 m away, or closer for a retreating target. The server locks aim at takeoff.
  It predicts 90% of movement directly away (`retreat_weight`) and 50% of sideways or
  approaching movement (`prediction_weight`) to limit overshoot on turns. Set both to 1
  for full prediction. Travel is capped at 14 m, leaving 1.45 m between capsule edges
  when possible (3 m centre to centre against a stationary target).
  From takeoff (0.4 clip seconds) until impact, players can walk, roll or charge underneath.
  Walls and other enemies still stop the capsule. At impact, blocking resumes immediately
  except for players already inside the capsule. Each can move clear before blocking resumes
  for them. This exception affects movement only. The slam still hits players in range.
  After the apex the descent runs at 2x. The impact deals 6–9 to every player within 3 m
  of the landing (to player edge). The 4 s jump cooldown starts after recovery.
- At takeoff, a translucent red disk marks the landing. A thick, low-glow outer ring shows
  `jump_radius` so the player's whole capsule must clear it. The inner ring expands
  over the flight time, accounting for the faster descent. The warning stays put
  unless an obstruction changes the landing, and clears on impact or death.
- On touchdown, `RavagerLanding` bursts dust and cold stone chips around the
  server's impact point. Dark branching fractures fade after 1.35 s and vanish
  by 2.2 s. The Landing group sets fracture radius (2.15 m) and rock count (16)
  independently of damage. The Warrior's glowing cracks stay separate.
- At zero health, disable collision and targeting immediately and play Die. Halfway
  through the clip (2.3 s of 4.6 s), the fissures go dark and the shared black ash
  dissolve starts. The body keeps settling as it crumbles over 1.4 s.
  The ash covers the prone mesh 2.1 m behind the feet, up to 1.2 m above the floor.
  Recheck these bounds if the model scale or Die clip changes. Wave spawning remains disabled.
- On rendered clients and offline, the Fissures group controls resting energy (1.5), extra
  pulse energy (3.5, or zero for steady light) and the 2.4 s heartbeat period.
  Settings apply when Ravager spawns. The additive pass uses the orange paint
  in the existing albedo. It stays on the base material so BodyDissolve can replace
  and restore the whole surface override. No gameplay timing depends on the pulse.
- Primary sword hits draw a temporary molten cut on the attacker's side. Ground sectors
  have no exact surface contact. `MoltenCuts` uses the baked sword arc height and direction,
  tilts the mark across the waist and tracks the animated spine. Up to four marks share
  the fissure shader. The Sword Cuts group controls duration (0.85 s), length and width.
  Ground Slam draws a vertical cut from top to bottom on the side facing the slam's
  centre, using the same fade and dimensions. Charge leaves no cut.
- Every hit also throws sparks and tumbling rock chips. The Impact group sets counts
  for heavy hits (32 sparks, 10 chips). Light hits use 55%, rounded up. Both enemies
  use `EnemyBody.heavy_impulse` (300 kg·m/s) and the same wound event. Husk still
  sprays ichor. Only the Husk uses this threshold for stagger.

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
| `MoltenImpact` | Ravager hit. Reuses `ImpactSparks` and sends hot-tipped stone chips along the swing. Chips bounce at the height of the flat temple floor, ignore obstacles and disappear after 1.05 s. |
| `BodyDissolve` | Death (`ashen`, black ash) and spawning (glowing edge) |
| `SpawnRift` | A spawn's rune circle with closing rings |

Sword trails follow baked arcs, not the blade, so hand jitter doesn't show.

## HUD

Death cancels ability button shakes and bounces. Tooltips remain available.

- Player health, top left. The lost part turns white, then shrinks; enemy bars do the same.
- Abilities, bottom centre: charge, primary, special, roll. On cooldown the icon is greyed out with the seconds left.
- Tooltips fill in the player's current numbers, so add new numbers in `_numbers()` instead of typing them into text.
- Ability names, icons and texts live in `ABILITIES` in `ability_hud.gd`.
- Stats, bottom left: FPS, ping, resolution, F4 state.
