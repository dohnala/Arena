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
| Enemy poise and stagger | F4 | | local debug display, off by default |
| Quit | Esc | | `quit_game` |

## Player

### The simulation

`Player.simulate()` advances a player by exactly one physics tick from one input. The server, the owner's prediction and
replays after a correction all run it, so it must give the same result each time. The rules are in
[multiplayer.md](multiplayer.md#changing-the-player-simulation).

Warriors can cross and occupy the same space. Each joining Warrior adds
mutual collision exceptions with existing teammates. Walls and grounded
Ravagers still block movement. Enemy attacks can still hit overlapping players.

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
| Roll | 0.42 s (26 physics ticks at 60 Hz), 6.5 m unobstructed, 2 s cooldown |
| Base damage | 2–3 before attack modifiers. See [combat feel](combat-feel.md) for per-target ranges. |

Roll scales the clip's movement curve to `dash_distance` at the final sampled
pose. `dash_duration` controls both playback and commitment. The server
ignores damage during the first 150 ms
(`dash_invulnerability`, ticks 1–9 at 60 Hz), even against a wall. A buffered
roll gains protection only when it starts. A dodged hit produces no contact
sound, blood, camera impact or damage vignette. Aggro and collision stay active.

On entry to the rendered Dash animation, PlayerModel plays one of the three
approved roll sounds (D1–D3). It independently adds R1 or R2 on 40% of rolls.
The two pools avoid immediate repeats. The 24 kHz mono breaths include the
audition's 40 ms lead-in and sit 4 dB below movement. Tune `roll_volume_db`,
`roll_exertion_volume_db` and `roll_exertion_chance` on PlayerModel. Each client
chooses locally, outside simulation and input replay. The server stays silent.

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

Warrior reactions use two approved takes each, randomized without immediate
repeats per Warrior. Husk one-hand attacks and Ravager swipes roll
`small_pain_chance` (65%) per viewer. The Husk two-hand strike and Ravager
jump set `EnemyAttack.heavy_reaction` and always play heavy pain. The physical
hit stays separate. PlayerModel adds `reaction_delay` (65 ms) after contact
and uses `pain_volume_db` or `death_volume_db`. A lethal hit skips pain.
A fresh death stops exertions and pain, suppresses queued grunts and plays
one death cry. Joining on an existing corpse is silent.

### Primary attack (Cinder Slash)

Each rendered Warrior plays one 3D blade sweep when the clip crosses its first
sword trail start, including on misses. The existing attack count guard prevents
prediction replay from restarting it. Headless runs create no audio player.
Tune `swing_volume_db` on PlayerModel. Each clip has its own randomizer that
avoids immediate repeats. Enemy contact plays separately on confirmed wounds.

PlayerModel rolls once per rendered primary wind-up, including misses. Forehand
and backhand share D1–D4 at 35% per swing. Both spins share F1 and F3 at 85%.
F2 was rejected. Each pool avoids consecutive repeats per Warrior. The voice
starts up to 80 ms before the blade sound, clamped to the start of the clip.
Tune `slash_exertion_chance`, `spin_exertion_chance`, `exertion_lead` and
`exertion_volume_db` on PlayerModel. Each client chooses locally for all
visible Warriors. Prediction replay uses the same count guard as blade audio.

The approved ElevenLabs takes in `assets/audio/warrior/` are 24 kHz mono WAVs.
Forehands 1–3 correspond to E, E2, E3. Backhands 1–3 correspond to auditions
**1, 4, 5** respectively. Both low and both high spins keep their audition numbers.
The source mix targets −28 dBFS RMS for slashes and −26 for spins, as auditioned.

- Combo: `attack_slash_1` → `attack_slash_2` → finisher, then from the start. Finishers are `attack_spin_low` and `attack_spin_high`, equally likely.
- The finisher is picked by hashing the player id and attack number, not by a random generator, so every machine agrees.
- Every clip is stretched to `attack_duration` (1 s).
- Hold primary to repeat the combo at the same cadence as timed taps. Each automatic swing uses current aim and locks it for that swing. Release finishes the current swing and preserves deliberate queued taps.
- Rolling during a primary swing saves the next step if the damage window
  finished, even on a miss. Otherwise it saves the interrupted step.
  Hold primary, buffer a new tap near the end of Roll, or tap within
  `roll_combo_window` (500 ms, 30 ticks at 60 Hz) after Roll to resume.
  Roll clears the old queued tap. Without input nothing fires.
  Expiry, Charge, Ground Slam and death clear the saved step.
- Holding resumes from the opener after Charge or Ground Slam landing. Buffered actions take priority. Disable `PlayerInput.hold_to_attack_enabled` locally for taps only.
- A press in the last `combo_input_window` (0.2 s) before the hit is done, or later, queues the next attack. Earlier presses are ignored.
- The base chain interval is 1 / `attack_speed` (1.5/s). Both slashes use
  `slash_chain_ratio` (0.85) of that interval. Both spins use the full interval.
  At 60 Hz sustained attacks take 34, 34 and 40 ticks (1.8 s per combo).
  Chaining waits for the strike to finish. Unchained attacks still last 1 s.
- All three combo steps can be steered at 60% of run speed (6 m/s, `slash_speed_ratio`). Movement can begin mid-swing.
  When primary is released with no queued tap, the speed limit rises linearly
  from 60% to 100% over 150 ms (`attack_movement_recovery_duration`) starting
  at the chain point. This uses attack elapsed time even if steering starts late.
  A new swing restores the 60% limit. Normal acceleration and braking still apply.
  The first two slashes use measured stride length and actual travel for leg cadence.
  The hit sector follows the player but keeps the aim supplied with the press. The next swing uses its own aim.
- Without movement input a primary attack uses the clip's own steps, stopping 0.3 m from enemies.
  Once steering takes over, releasing movement brakes without resuming the lunge. Each new slash checks input again.
  Both spins retain their full-body rotation. A roll after braking follows the last movement direction.
- Ready rolls, charges and Ground Slams immediately cancel any combo step and clear a queued
  follow-up. A cancelled swing loses any remaining damage window.

### Special attack (Ground Slam)

Cataclysm (audition 3) uses stereo 24 kHz WAVs in `assets/audio/warrior/`.
Every leap starts `slam_flight` and one of `slam_g1`, `slam_g2` or `slam_g3`
on the first rendered frame. Each Warrior avoids consecutive repeats locally.
G1 and G2 include 360 ms of lead-in and G3 includes 260 ms so all three
peak during the downswing. F1 remains a primary finisher. Both sounds follow the
Warrior. `slam_landing` plays at the floor cracks and stays there through
recovery cancels. Its boot contact leads the sword strike by 31 ms. If a
buffered action skips the contact frame, the pending landing plays on exit.
This layer includes both B and C, the blade, fractures and debris. Enemy hits
still use separate confirmed wounds. The three source files reproduce the
audition with the landing placed at 599 ms. Tune `slam_flight_volume_db`,
`slam_exertion_volume_db` and `slam_landing_volume_db` on PlayerModel.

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
- The server uses forward distance at first contact with each expanded enemy
  circle, including the fraction of the current physics step before contact.
  Five equal tiers start at 0, 1.6, 3.2, 4.8 and 6.4 m. They deal 120, 140,
  160, 180 and 200% respectively. Tune `charge_min_damage_percent`,
  `charge_damage_percent` and `charge_damage_tiers`. A blocked attempt still
  spends the full cooldown. Stagger strength is independent of distance.
- Charge sweeps straight ahead and stops at the first blocking contact,
  including angled walls and grounded Ravagers. Only the completed part of
  the last step can hit enemies. There is no slide or cooldown refund.
  Charge can cancel a primary attack.

Each rendered Charge plays one D1–D3 rush and one C1/C2 exertion, both
without immediate repeats. A short stop against a wall or Ravager fades the
rush over 20 ms and plays S2. The voice finishes naturally. The Husk lets the
Warrior through. Both enemies still play their own server-confirmed heavy
impact. Tune `charge_volume_db`, `charge_exertion_volume_db` and
`charge_stop_volume_db` on PlayerModel. The approved 24 kHz mono samples
use −23 dBFS RMS for the rush, −26 for the voice and −24 for the stop.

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

Player → Damage exposes percentages of base damage per target. The two slashes
share 100% (2–3), both spinning finishers use 160% (3–5), Blazing Charge uses
120–200% (2–6) and Ground Slam uses 300% (6–9). Charge's tooltip shows
the overall damage range and only the maximum percentage. `get_damage_range()` rounds the
scaled endpoints before the server rolls uniformly between them, inclusive.
Tooltips use the same bounds and omit the percentage at 100%. Keep client and
server builds matched as the Inspector defaults are local to each build.

Confirmed nonlethal hits on the server deal fixed poise damage independent of HP damage.
The impact vector selects wound effects and reaction intensity. It never moves the target.

| Hit | Strength | Poise damage |
|---|---|---|
| Slash | 150 | 10 |
| Finisher | 300 | 30 |
| Ground Slam | 350 | 50 |
| Charge (all distances) | 500 | 40 |

EnemyBody owns the meter. To opt in, set max_poise above zero, gate server AI
with _process_poise(delta) while continuing snapshots, and implement _on_poise_broken
and _on_stagger_finished for action cleanup and animation. Husk and Ravager opt in.
Override _can_break_poise to restrict the last point. F4 shows poise and blue stagger locally.

## Player animation

- `PlayerModel` follows the state `Player` sets and how the body really moves on screen. It never changes the simulation.
- The tree (`player_animation_tree.tres`) is a state machine: Locomotion, Dash, Attack, Special, Charge.
- Clips come from `characters/animations/sword_and_shield.res`, built by `build_sword_library.gd`. Don't edit the `.res`.
- The build stores clip metadata the game relies on: `root_velocity`, `root_motion`, `root_yaw`, `strike_end`. The **server needs these too**, although it doesn't animate players.
- Root motion runs one tick late on purpose, because the `AnimationTree` starts a clip one tick late.
- Running speed and foot speed are matched, so feet don't slide. Re-measure `run_stride_correction` for a new body.
- Temple footsteps draw from six worn stone takes (C through C6) without
  immediate repeats per Warrior.
  PlayerModel follows the lower ankle as weight shifts, including during
  steered slashes. A 130 ms guard filters quick reversals. Idle, stationary
  attacks, spins, rolls, Charge and Ground Slam suppress ordinary steps.
  `footstep_volume_db` defaults to −9 dB on the −32 dBFS RMS samples.
  Slight pitch and gain variation keep repeated steps quiet and varied.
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
| Health | 22 |
| Notices / gives up at | 15 m / 30 m |
| Walk / run | 0.46 / 3.6 m/s |
| Turns | 8 rad/s |
| Attack reach | 1.4 m, 120° |
| One-hand attack | 2–4 damage, 2 s cooldown, `attack_1` or `attack_2` |
| Two-hand attack | 5–8 damage, 4 s cooldown, `attack_3` |
| Poise | 30, regenerates 15/s after 1.5 s without poise damage |
| Stagger | 0.8 s, then full refill and 1.5 s immunity to poise damage |

Behaviour, server only:

```
IDLE → player noticed → SCREAM at once → RUN (until it gives up)
        target in reach for 0.5 s and an attack ready → ATTACK → back to the chase
        poise depleted from any direction → STAGGER → IDLE
```

- Face the target before committing and hold through recovery. All three attacks use
  the same fixed sector as the hit test. The two right-hand claws sweep a line across
  it (1.03 and 1.28 s). The two-handed overhand expands an arc outwards (1.47 s).
  The shared warning reads the clip's hit time and clears on hit, interruption or death.
- Only a poise break cancels an active attack. Strength ≥300 selects the heavy animation and grunt.
  Hits during stagger or immunity still damage health and cannot extend the stagger.
- An attack's cooldown starts when the attack ends or is interrupted.
- The hit moment is the clip's `hit_time` metadata. The server reads it from its own `AnimationPlayer`, so **husk animations must keep running on the headless server**.
- It finds its way on the level's navigation mesh. Re-bake after moving walls or props ([command](godot-and-ziva.md#tools)).
- F4 shows a white meter below health and a blue tint during stagger.
- The server decides on an optional scream at first contact. A nonzero
  `scream_delay` walks first. Starting or skipping consumes the opportunity.
  A stagger during the scream leads to combat without replaying it.
- Both species share a 12 s interval between opening cries per physics world
  (`intro_cooldown`). Suppressed cries never queue. Any living player within
  10 m (`intro_distance`), or closing at ≥7.5 m/s (`intro_rush_speed`) inside
  aggro range, skips or interrupts the clip. Damage or losing the target also
  ends it. Each enemy gets one opportunity even across reacquisition.
- Death: it falls with `die_backward` when the killing blow pushes it back (a hit from the
  front, or one without a direction) and `die_forward` when hit from behind. The clips keep
  their hips travel, about 1.6 m. Halfway through the fall the ash dissolve starts over
  the fallen body with the whoosh, like the Ravager. Every peer follows its own fall: the
  killing wound event arrives before the health that kills it, so all pick the same clip.

Voice (rendered machines only; the server creates no player). One 3D voice per Husk
at 85% of its height follows the rendered clip, so offline and clients behave alike:

- Scream: `scream_a3` or `scream_b3`, never the same twice in a row, when the scream
  clip starts. A viewer who first sees it more than 0.3 s in (a late join) stays silent.
- Idle groan: `idle_groan_2` every 7–15 s (`idle_groan_interval`) while an idle clip
  shows. It never cuts another line.
- Death cry: `death_cry_3`, cutting anything else, as the fall starts.
- Tune `voice_volume_db` under Voice. The approved ElevenLabs takes in
  `assets/audio/temple_husk/` are 24 kHz mono WAVs at −23 dBFS RMS for screams,
  −30 for the groan and −24 for the death cry. Scream B needed +3.7 dB after the
  mono fold-down.

Attack sounds, layered like the Warrior's (rendered machines only):

- Effort through the same voice: `effort_light_2` for `attack_1`/`attack_2`,
  `effort_heavy_1` for `attack_3`, peaking `effort_lead` (0.12 s) before hit_time.
  Subtle on purpose: −32 and −29 dBFS RMS.
- Arm swing at 60% of its height: `swing_light_1` / `swing_heavy_4` (−30 / −28),
  placed so the take's loudest 10 ms (0.10 / 0.22 s in) falls on hit_time. Misses
  play too; an interrupted wind-up changes clip first and stays silent. Seeks of
  0.25 s or more (a client catching up) skip layers instead of firing them late.
- Tune `effort_volume_db`,
  `swing_volume_db` and `effort_lead` under Attack sounds.
- Contact on the Warrior is `EnemyAttack.hit_sound` (one_hand `warrior_hit_light_1`,
  two_hand `warrior_hit_heavy_1`, −25 / −23). The server sends its path with the
  blood event; every viewer plays it at that Warrior's chest. Clients wait
  SYNC_DELAY_TICKS (≈117 ms) so it lands on the swing they see. Tune
  `enemy_hit_volume_db` on Player. Ravager swipes use this same contact path.
- Footsteps: the single wet take `step_wet_soft_2` (−32 dBFS RMS, 3 ms fade-in)
  plays at measured foot landings in the looping clips: walk 2.30 and 3.85 s of
  4.07 s (a slow, limping shuffle), run 0.17 and 0.60 s of 0.8 s. The clips play
  speed-matched, so clip time stays in step with the feet on every client. Bone
  height alone was too flat in the shuffle for the Warrior's lower-foot method.
  Tune `walk_step_volume_db` (−18), `run_step_volume_db` (−16) and the step times
  under Footsteps. Both sit below the Warrior's −9 dB stone steps.
- Stagger pain grunts on the voice: light takes `pain_light_dry_2`, `pain_light_wet_1`,
  `pain_light_wet_2` (−26 dBFS RMS) for hit_small, heavy `pain_heavy_2`, `pain_heavy_3`
  (−25) for hit_big, random without repeats, trimmed to start on the impact. They
  play when the rendered clip enters a stagger within 0.3 s of its CLIP_STARTS
  impact. Clients seek to the incoming reaction phase on entry. Tune `pain_volume_db`.
- Dissolve: at death a dark whoosh (`dissolve_whoosh_1` or `_3`, −28 dBFS RMS, about
  1.9 s, random without repeats) plays from its own player at mid-body as the ash
  crumble starts, halfway through the fall. Tune `dissolve_volume_db`.
- Variation: `pitch_variation` (random pitch 1/x..x) and `volume_variation_db` under
  Sound variation apply to every Husk sound, including the sword impacts on it;
  Player's `enemy_hit_pitch_variation` does the Warrior hit. Pitch is 1.025 (±2.5%,
  like the Warrior's steps) and volume ±1 dB on every Husk sound, chosen by the owner after
  hearing the raw takes; the earlier 1.06 (about a semitone) was too much. The sword
  impacts on the Husk and the kill layer use `impact_pitch_variation`, off (1):
  the owner heard the slash impact change too much even at 1.025.

### Training dummy

`enemies/dummy/dummy.tscn`: a capsule in small, medium, big or custom size. Small ones don't block movement. No AI. Useful
for tests, not placed in any level now.

### Ravager

Run `main.tscn` offline to fight one Temple Husk alongside one Ravager. The animation preview hotkeys are retired.
Stage 3 defaults are provisional. Tune the inherited inspector properties and the Swipe and Jump
`EnemyAttack` resources on `enemies/ravager/ravager.tscn`.

- A safe first contact can plant the Ravager for a roar under the Husk rules above.
  The full 5.4 s Mixamo roar plays at `roar_speed` (2×). Ancient Predator A1
  or A2 starts at `roar_cue` (1.5 clip seconds, 0.75 s at default speed).
  EnemyBody shares facing, spatial voice setup and clip timing with the Husk.
  Each viewer picks the take randomly. Retargeting and reacquisition stay
  silent. Skipping or interrupting preserves the jump delay. Death stops playback. Tune
  `roar_volume_db` under Voice. Both approved takes are −23 dBFS RMS.
- During continuous rendered idle each viewer schedules B2–B4 breaths every
  3–5 s and G1/G2 growls every 8–15 s. Each pool avoids immediate repeats.
  `breath_gain_db` (−14) and `growl_gain_db` (−8) are relative to the roar.
  Timers run from cue start. A busy voice delays a due cue until it finishes,
  with growls first on ties. Running uses the same pools with breaths at −11 dB
  every 2–3.5 s and growls at −8 dB every 4–8 s of running. Run timers pause
  between pursuits. Idle starts fresh. Leaving both clips stops these vocals.
  No network event or headless playback is needed.
- F1 lands at frames 10 and 23 of the 26-frame run loop (30 fps, speed matched).
  Pitch varies by about ±2.5%. M1 follows 60% of contacts by 35–80 ms.
  Both samples are −23 dBFS RMS. Under Footsteps, F1 defaults to −25 dB
  (about −48 dBFS like the running Husk) and M1 to −32 dB. Both vary ±0.6 dB.
  Leaving the run cancels pending armour cues. Large clip seeks skip contacts.
- Idle until a player comes within 15 m, retain the target to 30 m. Run at 5.5 m/s with playback
  matched to actual ground travel. Pivots over 70 degrees use a 90 degree turn at 3.5x.
- The 1.05 m radius, 3.7 m high capsule blocks players. Health is 50.
- Ravager has 140 poise. Two slashes and a finisher remove 50, Charge removes
  40 and Slam removes 50. Only Charge or Slam while the Ravager is grounded
  can take the last point. Flight continues through hits. Jumping never resets
  poise. Regeneration starts after 1.5 s without hits at 15 points per second.
- A break cancels the grounded action and its warning. The existing heavy hit
  and pain sounds accompany the stagger. The 1.2 s clip scales to the exported
  stagger duration (1.5 s at 0.8×). Recovery refills poise and protects it for
  1.5 s. Health damage continues throughout.
- Each viewer shows “Staggered” in light blue (24 px at 1080p) above the
  damage numbers once on entering zero poise. It fades over 1.1 s and clears
  on death or recovery. It works without F4. The Husk has no such label.
- Plan two or three swipes with a 50% chance each. Pick either starting hand and alternate.
  Each rendered swipe plays E1 or E2 (random first, then alternating) and S4,
  even on misses. The loudest 10 ms of E1/E2 (101/226 ms in) peaks 150 ms
  before contact. S4 (108 ms in) peaks at contact. Tune `swipe_effort_db` (−5),
  `swipe_swing_db` (−3) and `swipe_effort_lead` on Ravager.
  On successful swipes the server alternates two premixed hits per Ravager.
  Each has I1 at onset and I3 or I4 at 65% amplitude 12 ms later, normalized
  together to −25.3 dBFS RMS. Every Warrior hit by the same swipe gets the
  same take. Misses leave the sequence unchanged.
  A retreat can still end the sequence after one swipe.
  Stop at 3.4 m centre to centre (`Combos → Stopping Distance`) and wait 0.25 s
  before the first swipe. The Ravager holds position if the player comes closer.
  Each swipe deals 3–5 once at frame 40 in a 120 degree sector reaching 3.2 m
  to the player's edge (3.7 m centre to centre). Stopping distance is capped just inside reach.
  Each swipe draws the jump warning's crimson rim and fill over the forward sector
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
- Ravager pain follows the confirmed steel clash by 65 ms. Each viewer
  rolls 50% for L3 on light hits. Heavy hits alternate H1/H2 starting with
  H1 and take priority over L3. Pain stops breaths and growls, leaves
  attacks running and stops on death, including delayed cues. Tune
  `light_pain_chance`, `pain_delay`, `pain_pitch_variation` (1.025) and
  `pain_volume_db` under Pain. L3 is −26 dBFS RMS and H1/H2 are −24.
- The Ravager and Husk both detect stationary players within 15 m.
  The Ravager gets `jump_aggro_delay` (2 s by default, 0 disables it)
  after the opening roar so it can pursue on foot. Direct retargets
  still apply that delay immediately without replaying the roar.
  All jumps, including finishers, wait for both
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
- At takeoff, a translucent crimson disk marks the landing. A slim, low-glow outer ring shows
  `jump_radius` so the player's whole capsule must clear it. The inner ring expands
  over the flight time, accounting for the faster descent. The warning stays put
  unless an obstruction changes the landing, and clears on impact or death.
- Cataclysm (jump version 3) uses three mono 24 kHz mixes. `jump_flight`
  follows the body with the bellow, armour, push-off and rushing air. The
  descent rush is mixed for the default 2× descent and 1.35 s touchdown.
  Death interrupts flight. `jump_landing` plays once at the confirmed fracture
  point even on misses, with bass, cracks and debris. Tune `jump_flight_db`
  and `jump_landing_db` under Jump sounds. Only confirmed Warrior hits add
  `hit_jump` (crush with I4 13 ms later) and the existing heavy pain or death cue.
- On touchdown, `RavagerLanding` bursts dust and cold stone chips around the
  server's impact point. Dark branching fractures fade after 1.35 s and vanish
  by 2.2 s. The Landing group sets fracture radius (2.15 m) and rock count (16)
  independently of damage. The Warrior's glowing cracks stay separate.
- At zero health, disable collision and targeting immediately and play Die. Halfway
  through the clip (2.3 s of 4.6 s), the shared black ash
  dissolve starts. The body keeps settling as it crumbles over 1.4 s.
  The ash covers the prone mesh 2.1 m behind the feet, up to 1.2 m above the floor.
  Recheck these bounds if the model scale or Die clip changes. Wave spawning remains disabled.
- Each viewer picks the first Ravager death at random, then alternates across
  instances for the session. Fallen Beast pairs its cry and fall with whoosh 1,
  Shattered Obsidian with whoosh 3. Death stops the existing vocals. The new
  cry starts 70 ms into Die. The fall track starts at 705 ms with armour
  movement, then body contacts at about 2.0 and 2.27 s and crumbling stone.
  Tune `death_cry_db`, `death_fall_db` and inherited `dissolve_volume_db`.
- Fissure emission is disabled for review. In Fissures, restore ember energy to 1.5
  and pulse energy to 3.5 for the previous glow with its 2.4 s heartbeat.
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

## Camera impact

Tune Camera Impact on Main → Camera. Set `impact_intensity` to zero to disable.
Each preset sets peak displacement in the camera plane and time to settle.

| Trigger | Peak (m) | Duration (ms) |
|---|---:|---:|
| Slash contact, alternating sides | 0.022 | 50 |
| Spin contact | 0.055 | 80 |
| First charge hit | 0.075 | 100 |
| Damage received | 0.070 | 100 |
| Ground Slam landing, even on a miss | 0.115 | 150 |

The strongest active impulse wins. Offsets decay with a small rebound and leave
follow position and dead zones unchanged. Perspective cursor rays start at the
unshifted camera position. Only the local player's model triggers landing feedback.

## Effects

Effects are visual only, run separately on every machine and switch themselves off on the headless server.

| Effect | Trigger |
|---|---|
| `SwordFx` along `SwordArcs` | Swings and the slam's downswing default to Silver Edge |
| `ChargeFx`, `ChargeGhosts`, `DustPuffs` | During the charge |
| `GroundCracks`, `ImpactSparks`, `DustPuffs` | The slam landing |
| `IchorSpray` | A husk is hit (the server sends direction, height and strength) |
| `MoltenImpact` | Ravager hit. Reuses `ImpactSparks` and sends hot-tipped stone chips along the swing. Chips bounce at the height of the flat temple floor, ignore obstacles and disappear after 1.05 s. |
| `BodyDissolve` | Death (`ashen`, black ash) and spawning (glowing edge) |
| `SpawnRift` | A spawn's rune circle with closing rings |

Each confirmed wound plays a spatial impact at the wound height, even on a
killing blow. The Ravager uses steel clashes, chosen by the server's heavy flag at
300 kg·m/s (finishers, Ground Slam and Charge). The Temple Husk plays a gory impact
per attack. The signed sweep in a slash wound selects `husk_slash_1`
(forehand, sample C, +1) or `husk_slash_2` (backhand, sample 3, −1).
Both are 24 kHz mono at −24 dBFS RMS. The swing and effort remain separate.
`husk_finisher`, `husk_special` (Slam) and `husk_charge` remain at −22 dBFS RMS.
Untyped hits reuse the forehand for light hits and the finisher for heavy hits.
For both enemy types, `EnemyBody` layers `husk_kill` (1.2 s overkill burst, −21 dBFS RMS) at the
wound, on top of the hit's own impact and the death cry. Each viewer plays it at
death: the killing wound arrives just before the health that kills, so no extra
network message is needed. Misses play only the swing. Each contact
gets a separate voice that frees itself on completion. Tune `impact_volume_db`
under Hits per enemy. The four approved Round 4 mono WAVs in
`assets/audio/warrior/` use −25 dBFS RMS for light hits and −22 for heavy.

Enemy hit flashes use the existing confirmed wound event. Under Hits on either enemy,
adjust `hit_flash_duration` (0.1 s) and `hit_flash_intensity` (1.0, zero disables).
Both bodies flash dark red. Sword cuts stay lit independently of fissure emission.
Heavy hits raise the peak by 30%. Overlapping pulses share the strongest peak.
Death clears the flash before the dissolve. No flash runs on the headless server.

Sword trails use baked arcs to keep hand jitter out of the trail history. Silver Edge and
the tinted enchantment fit the leading edge to the posed sword just before drawing (tip at
1.14 m, not the 1.5 m flame extension). The correction fades into the baked curve
and holds on release. Both materials are procedural in `sword_air.gdshader`. The
blade quad sits 8.5 cm towards the camera to cover the steel while retaining depth
testing. Both surfaces use layered noise. SILVER keeps a bright rim only on the
ribbon. The blade has faint graphite wisps with noise-driven opacity, slightly
stronger on the charge wake.
`PlayerModel.trail_style` defaults to SILVER. ENCHANTED uses the configured tint.
EMBERS restores the original fire particles for swings, slam and charge. RIBBON
selects the older flame ribbon. Charge uses the same style and stretches the
blade effect along the thrust. Blade and charge noise travel from grip to tip
at 0.48 blade lengths/s (`flow_speed`). Ghosts and dust are independent.
Upgrade selection is still unimplemented.

## HUD

Main → CombatText → Numbers draws the local player's confirmed outgoing rolls
in ivory with a dark outline. Each target gets one number per hit, including
the full roll on a kill. The label starts above the bar at contact and stays
anchored in the world independently of the enemy. Slashes alternate drift.
At 1080p slashes rise 27 px and heavy hits rise 30 px.
Slashes use 36 px for 580 ms, spins and Charge 44 px for 700 ms,
and Slam 48 px for 700 ms. Scale peaks at 125% after 60 ms, settles by 150 ms
and shrinks to 75% during the fade. The pool reuses the oldest of 32 entries.
Older numbers reserve room for their peak size and drift. New hits try nearby
columns and then extra rows toward the screen interior. They keep their offset
when earlier numbers expire so they don't snap back.

Local health loss triggers a dark red damage vignette below the HUD. A new hit
restarts the smooth 267 ms fade at 88% opacity. Initial health and healing do
not trigger it. Tune PlayerHealthHud's vignette_duration and vignette_opacity.

Death cancels ability button shakes and bounces. Tooltips remain available.

- Player health, top left. The lost part turns white, then shrinks; enemy bars do the same.
- Abilities, bottom centre: charge, primary, special, roll. On cooldown the icon is greyed out with the seconds left.
- Tooltips fill in the player's current numbers, so add new numbers in `_numbers()` instead of typing them into text.
- Ability names, icons and texts live in `ABILITIES` in `ability_hud.gd`.
- Stats, bottom left: FPS, ping, resolution, F4 state.
