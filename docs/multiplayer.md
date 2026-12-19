# Multiplayer

Implemented: client plus dedicated server, up to 3 players. There is no listen server and no peer-to-peer play.

## Authority

| Thing | Who decides | How others learn it |
|---|---|---|
| Player movement, attacks, cooldowns | Server; the owner's client predicts | `snapshot` through `ServerSync`, every network frame |
| Player input | The owning client | `_rpc_receive_inputs`, unreliable, newest 8 inputs each time |
| Player health, colour | Server | `ServerSync` |
| Warrior death | Server | Protocol 24 adds `is_dead` at simulation index 24 and reliable `death_pose` (position, yaw, clip number) on change and spawn. Late joiners start at the final pose. |
| Damage rolls and hits | Server only | Changed health |
| Enemy AI, movement, attacks | Server only | `_rpc_state`, 20 per second, unreliable |
| Enemy health and death | Server | `_rpc_set_health`, reliable; on joining, `_rpc_placed_enemies` and `_rpc_restore_health` |
| Wound effects and contact audio | Server | `EnemyBody._rpc_wound`, reliable. Protocol 37 adds the landing `Player.Impact`. Each viewer selects the enemy's sample locally (the Husk: one per attack, the Ravager: light or heavy). |
| Warrior blood | Server | Protocol 26 adds reliable `Player._rpc_blood` with the world-space direction of each confirmed hit. Current arena viewers draw the spray locally. Protocol 36 adds the attack's hit sound path, played at the Warrior after SYNC_DELAY_TICKS on clients. Late joiners skip past sprays. |
| Which enemies spawn, where | Server | `MultiplayerSpawner` inside `EnemySpawner` |
| Lobby membership | Server (`LobbyServer`) | Reliable RPCs on `/root/Network/Lobby` |
| Camera, HUD, effects, animation | Each machine itself | Not sent |

**Clients send only input and lobby requests.** A client never reports a hit, a position or health.

## Layers

```
game code (PlayerSpawner, PlayerNetworking, enemies)
Network autoload + LobbyService      state, signals, lobbies
NetworkTransport                     creates the MultiplayerPeer
ENetTransport                        the only implementation today
```

Game and UI code listen to `Network` signals and never touch the peer. A Steam version is meant to add a `SteamTransport`
and a `SteamLobbyService` without changing game code. Neither exists yet.

## Player networking

`PlayerNetworking` takes one role per machine:

| Role | Where | What it does |
|---|---|---|
| `SERVER` | Server, or offline | Takes one queued input per tick, simulates, publishes a snapshot. Missing input repeats the last direction without buttons |
| `PREDICTED` | The owner's client | Simulates at once, sends inputs. On a snapshot: set the server's state, replay unused inputs, fade the difference out on `Pivot` (over 2 m it jumps) |
| `INTERPOLATED` | Other clients | Shows snapshots 6 ticks in the past, blended |

A snapshot is `[server tick, last input used] + Player.get_sim_state()`.
Protocol 35 adds an unreliable, authority-only Player RPC for cosmetic impact
feedback. The server sends the kind and world direction to the affected owner
once per swing or charge on first contact, and to the victim on damage.
Loss skips the cue. Ground Slam uses the local model's landing effects instead.
No prediction or snapshot fields changed.

Protocol 34 adds primary held (bit 4) alongside primary pressed (bit 1). Replay the
held value and aim from each input. Never carry a dropped hold into a newer release.
Missing frames suppress automatic continuation until fresh input arrives.
The snapshot layout is unchanged.

Protocol 27 appends `steering_slash` at state index 25 (snapshot index 27). Restore it on
replay even when velocity is zero. Remote players use the interpolator's discrete `extra`
field to switch the leg animation on the same tick as the change of movement.
Protocol 28 keeps the snapshot layout and lowers the predicted slash speed from 8 to 6 m/s.
Protocol 29 uses the same flag for both spins. Predict their travel from movement input
while applying the baked turn to the pivot independently of the player's roll direction.
Protocol 30 appends `special_cooldown_left` at state index 26 (snapshot index 28) for
prediction and the owner's HUD. Former queued special slot 17 stays reserved as false.
The simulation resolves simultaneous buttons in roll, charge, slam, primary order.
The client uses the highest-priority ready aimed action to fill the existing aim field.
Protocol 31 appends pending action, remaining seconds, direction and landing point at state
indices 27–30. The server and prediction use the same fixed-tick resolver. The input
reader calls the same priority selector one tick ahead of the cooldown update to capture
aim for early presses. Remote players only need the resulting action flags. Input packets
and remote interpolation are unchanged.

### Changing the player simulation

`simulate()` runs several times for the same tick during a replay. Therefore:

1. **Deterministic:** no `randf()`, clock, timer, tween, `await`, device input or camera inside it. Random choices are hashed from synced values, like the finisher.
2. **All state in the snapshot:** every variable that affects later ticks goes into `get_sim_state()` and `set_sim_state()`.
3. **Append new fields at the end.** `PlayerNetworking._apply_snapshot()` reads fields by index, two further along than in the state. If other players must see the new field, also extend `SnapshotInterpolator`.
4. **Side effects only where they are safe:** damage sits behind `multiplayer.is_server()`. Effects start from `PlayerModel`, which ignores replayed attack counts.
5. **Count down in ticks with `delta`**, like `dash_cooldown_left`.
6. New buttons need a `BUTTON_*` bit, the history and queue dictionaries, and the rule that keeps a press from a dropped input.
7. Clean every value from the network on the server, as `_clean_direction()` does.

## Enemies

- The server runs enemy AI, movement and damage. Clients use the interpolated Ravager jump
  clip and phase to suspend player blocking in flight. Each side checks local overlap at
  impact so a player already underneath can move clear during prediction or simulation.
- Protocol 19 `EnemyBody` updates carry server tick, position, yaw, clip, speed, debug tint and clip time. Ravager uses the time to join mid-action. Husk retains its own blend and reaction starts. Clients show them 7 ticks in the past.
- Protocol 21 combines Husk and Ravager wounds in one reliable event for current viewers. It sends the blow direction in the enemy's frame, height, heavy flag and signed sword sweep (zero for no cut). A missed burst cannot be reconstructed from a later snapshot. Each machine draws its own debris. Health sync stays independent and late joiners skip past wounds.
- Protocol 22 uses sweep 2 for Ground Slam's downward cut. Primary swings keep ±1.
- Protocol 23 adds Ravager's reliable `_rpc_warning`. The server sends the landing
  point, radius, remaining and total flight seconds at takeoff, on obstruction
  corrections and to new viewers mid-flight. Clients start immediately to avoid
  interpolation delay. Zero remaining time clears the warning. Death also clears it.
- Protocol 25 adds a landing flag to `_rpc_warning`. Only a confirmed impact
  carries the actual contact point and triggers debris. Clients wait for the
  interpolated jump to reach the ground. Cancelling on death leaves no mark.
- Protocol 33 shares reliable `EnemyBody._rpc_swipe` between Ravager and Temple Husk with origin, yaw, reach, arc,
  hand direction and remaining/total windup seconds. Start immediately, including
  mid-swing joins. Refresh every 150 ms to catch up after loading without rewinding.
  The server sends `_rpc_clear_swipe` on the strike tick, interruption or death.
  A zero sweep direction indicates the Husk's two-handed overhand.
- Send updates only to peers that have the arena loaded: those with a `Player` in the tree (`_audience()`).
- **Placed enemies** are part of the level scene on every machine. Each client plays and removes a dead one itself.
- **Spawned enemies** come from the spawner and the server removes them. Late joiners get them in their current place.
- `hears` delays updates by 400 ms after a peer could first have the enemy, so no RPC arrives before its node does.
- **Late joiners catch up through `EnemySpawner`.** When a player joins, it sends the health of every living placed enemy; the client removes those not listed, because they died earlier. Spawned enemies send their health once the peer has them (`send_health_to()`). `restore_health()` applies it without a damage animation.

## Joining and leaving

1. The client connects. Godot's authentication step compares game version **and** protocol version; a mismatch or a full server is refused with a reason.
2. The client lists lobbies, then creates or joins one, and loads `main.tscn`.
3. Its `PlayerSpawner` sends `_rpc_client_ready`. Only then does the server spawn its player and make others visible to it.
4. On leaving, the server removes the player everywhere. A silent peer counts as gone after 3–8 s.
5. A client that loses the connection returns to the connection screen and tries again: up to 5 attempts with growing delays.

Spawned objects use a visibility filter so nothing is sent to a client whose arena isn't loaded. Keep that for anything new.

## Versions

- Game version: `application/config/version`. Raise it for each shared release.
- **`GameInfo.PROTOCOL_VERSION`: raise it whenever an RPC signature, the snapshot, the input packet or synced properties change**, or when a changed rule would make old clients predict wrongly.
- A "Version mismatch" that shows equal game versions means an old server is still running.

## Configuration

- Settings: `arena/network/server_address`, `server_port`, `max_players`.
- Launch options: `--server`, `--address=`, `--port=`, `--max-players=`, `--fake-lag=<ms>` (client, round trip).
- Release exports use the address in `network_local.cfg`. That file is git-ignored: **never print, commit or document its contents.**

## Testing

Phase 4C.7 used a headless server and two rendered clients. The second joined
late with 100 ms simulated lag. Each Warrior performed two Ground Slams.
Each client completed four flights, four G1–G3 pool exertions and four landings.
Each client selects takes locally, with separate repeat history per Warrior.
The server created no Ground Slam audio players.

Phase 4C.6 reads existing Charge distance and cooldown (state 22 and 23)
alongside the interpolated charging flag. A cooldown reset catches a Charge
that stops between samples. No wire fields changed. In a two-client test
with a late join and 100 ms simulated lag, each client played four rushes,
four exertions and two blocked stops. The dedicated server created no audio.

Phase 4C.5 used a headless server and two rendered clients. The second joined
late with 100 ms simulated lag. Each Warrior rolled three times. Both clients
completed three movement sounds per Warrior. The server created no roll players.

Phase 4C.4 used a headless server and two rendered clients with held primary
input, one joining late. Both clients played exertions for both Warriors.
Selections are local and can differ between clients. The server created no voices.

Death sound selection is local to each viewer. A two-client test with a
delayed join played different complete Ravager variations for the same kill,
each with one kill layer and its matching dissolve. The server played none.
Existing wound and health messages suffice.

Ravager pain uses the existing confirmed wound severity. Pitch and light
playback rolls are local. Two clients including a delayed join each played
H1, H2, H1, H2 on four heavy hits. Headless created no pain player.

Ravager jump audio follows the rendered clip, seeking into flight for a
midair join. The reliable landed warning cues ground audio with the fractures.
The existing Warrior blood event adds a crush per victim. A two-client test
with a late join and simulated lag played two landings per viewer across a
miss and a two-Warrior hit. The headless server played no audio.

Ravager swipes reuse clip playback for effort and air, and the existing
Warrior blood event for contact. The server chooses one mix per successful
swipe. In a two-client test with a late join and simulated lag, both viewers
played four swings and the same three hit choices for both Warriors. One
deliberate miss produced no contact. No packet change was needed.

Protocol 40 replaces the dedicated roar RPC with the appended `roar` clip in
Ravager state updates. Each viewer follows the interpolated clip and skips
the cue if first seen at least 0.3 clip seconds late, as for the Husk scream.

Protocol 39 added reliable `Ravager._rpc_roar` for current viewers when the
server transitions from no target to a target. A two-client test confirmed
that a late joiner skipped the initial roar, a direct target switch stayed
silent and both clients heard reacquisition. Headless creates no voice.

Protocol 38 adds `Player.Pain` to reliable `Player._rpc_blood`. The server
sends NONE on lethal hits. Only a fresh death pose triggers the death cry.
Two rendered clients (one joining late with 100 ms simulated lag) each
finished two heavy reactions and one death in a controlled damage test.
The headless server created no reaction players.

Protocol 37 adds the landing Player.Impact to `EnemyBody._rpc_wound`. A headless
server and two rendered clients, the second late with 100 ms lag, played
`husk_slash`, `husk_finisher`, `husk_special` and `husk_charge` for forced hits of
each kind; the server played nothing. Real Warrior attacks were not exercised.

Phase 4D.2, protocol 36, adds the attack's hit sound path to the reliable
`Player._rpc_blood`. A headless server and two rendered clients, the second 15 s
late with 100 ms lag, both played effort, swing and the light or heavy Warrior
hit for both Warriors. Without a delay the hit arrived up to 230 ms before the
swing peak on clients; waiting SYNC_DELAY_TICKS brought it to 13–61 ms early.

Phase 4D.1 used a headless server and two rendered clients, the second joining
22 s late with 100 ms simulated lag. A test hook forced a scream and death.
Both clients played the natural and forced screams and the death cry for the
same events. The server created no voice. Voice lines follow the synced clip;
no network messages changed.

Phase 4C.3 used a headless server and two rendered clients. One light Husk hit
preceded the second join. Both clients then played light and heavy contacts on
each enemy. Five and four voices completed respectively, zero on the server.

Phase 4A used a dedicated server and two headless clients, the second joining late.
Each slash, spin and charge hit both enemies in a controlled test. The attacker
received one cue per attack and the other client received only its own damage cue.

Phase 3B, protocol 34, used a local dedicated server and three staggered headless
clients with 0, 100 and 180 ms of added round-trip lag. Players held primary through
movement, Ground Slam, roll and buffered charge, then released during a second roll.
Final attack counts (11, 10, 7), health and positions to 0.01 m agreed everywhere.
Peak recorded correction was 0.20 m during charge. One charge stopped after 0.10 m
on collision in its first tick and spent its cooldown, as observed in Phase 2C.
A separate run held primary for 39, 41 and 2 physics ticks with pauses between.
All peers recorded four attacks per player and no position corrections.

Phase 3A used a local dedicated server and two headless clients. The second joined
late with 100 ms simulated round-trip lag. Both held primary, rolled and released.
Both clients ended with five swings per player and no active attacks.

Offline play is the server role, so it hides prediction, sync and late-join problems. For anything networked, also run a
server and two clients, with the second joining late and once with `--fake-lag=100`.
Commands: [godot-and-ziva.md](godot-and-ziva.md#running).

Protocol 33 Husk check used two rendered local clients, the second joining mid-swipe.
With Ravager paused and both players in reach, all three clips reached full warning
progress and cleared on the health-change frame on both clients.

Protocol 32 swipe check used a dedicated server and two rendered local clients.
The second joined during the first windup with --fake-lag=100. Both players spawned
in reach, with jumps delayed and the opener delayed to time the join. Across six
shared hits both clients saw full line progress and a hidden cone on the same
render frame as both health changes. Fake lag applies to player networking only.

Phase 2C, protocol 31: one local dedicated server and three staggered headless clients
with 0, 100 and 180 ms of added round-trip lag. Interrupt a slash with Ground Slam,
queue a slash just before landing, roll, request charge near roll end and finish a combo.
Server and clients agreed on final attack counts and health. Peak local correction was
0.13 m with players spread out. With all three converging at the same wall, the 100 ms
client needed a 1.76–1.82 m correction around charge end across two runs. Below the
2 m snap threshold, this still warrants a visual check with real players. A charge
blocked on its first tick can spend its cooldown without a visible travel state.

## Limits

No encryption, accounts or cheat detection beyond server authority. One server process hosts one match.
