class_name PlayerNetworking
extends Node
## Replay held primary per tick. Only press edges survive a dropped input.
## Death stops prediction and interpolation. Ignore inputs and snapshots still in flight.
## Interpolate slash steering as a discrete flag alongside the attack clip.
## Sample existing Charge distance and cooldown with its flag so remote
## audio can distinguish a blocked rush from a full run, even between ticks.
## Runs a Player over the network. Each machine gives it one of three roles:
##
## SERVER (dedicated server, or this game offline): the real simulation. Takes
##   one input per tick from the owner's queue (or from the keyboard offline),
##   simulates, and publishes `snapshot`, which ServerSync sends to everyone.
## PREDICTED (the owner's client): simulates its own input right away so the
##   player responds instantly, sends the inputs to the server, and when a
##   snapshot arrives, restarts from the server's state and replays the
##   inputs the server hasn't used yet. Small differences are faded out
##   visually instead of snapping.
## INTERPOLATED (everyone else's clients): shows the server's snapshots
##   slightly in the past, smoothly (SnapshotInterpolator).
##
## For testing, `--fake-lag=<ms>` adds that much round-trip delay on a client.

enum Role { SERVER, PREDICTED, INTERPOLATED }

## Inputs sent per packet: the newest plus older unacknowledged ones, so one
## lost packet doesn't lose input.
const MAX_INPUTS_PER_PACKET := 8
## Server: inputs waiting to be used. More than this adds delay; drop the oldest.
const MAX_SERVER_QUEUE := 6
## Bits of the per-input button byte sent to the server.
const BUTTON_DASH := 1
const BUTTON_ATTACK := 2
const BUTTON_SPECIAL := 4
const BUTTON_CHARGE := 8
const BUTTON_ATTACK_HELD := 16
## Client: unacknowledged inputs kept for replay.
const MAX_HISTORY := 120
## A server correction bigger than this (metres) jumps instead of fading.
const SNAP_DISTANCE := 2.0
## How fast a correction fades out (per second; higher = faster).
const CORRECTION_FADE_SPEED := 12.0

## Latest server state, synced by ServerSync:
## [server tick, last input sequence used, ...Player.get_sim_state()].
@export var snapshot: Array = []:
	set(value):
		snapshot = value
		_on_snapshot_received(value)

## Debug: number of corrections and size of the last one (metres).
var correction_count := 0
var last_correction := 0.0

var role: Role = Role.INTERPOLATED

@onready var player: Player = get_parent()
@onready var player_input: PlayerInput = $"../PlayerInput"

# SERVER
var _input_queue: Array[Dictionary] = []  # {seq, dir, dash, attack, held, special, charge, aim}
var _last_received_seq := 0
var _last_dir := Vector3.ZERO
var _used_seq := 0

# PREDICTED
var _seq := 0
var _history: Array[Dictionary] = []  # {seq, dir, dash, attack, held, special, charge, aim}, not yet used by the server
var _pending_snapshot: Array = []
var _last_snapshot_tick := -1
var _visual_offset := Vector3.ZERO

# INTERPOLATED
var _interpolator := SnapshotInterpolator.new()

# Fake lag (testing)
var _one_way_lag := 0.0
var _delayed_snapshots: Array = []  # [release time, snapshot]


func _ready() -> void:
	if multiplayer.is_server():
		role = Role.SERVER
		_publish_snapshot()
	elif player.is_local():
		role = Role.PREDICTED
	else:
		role = Role.INTERPOLATED
		# Moved every rendered frame from the interpolator, not by physics.
		player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_one_way_lag = NetworkConfig.get_fake_lag_ms() / 2000.0


func _physics_process(delta: float) -> void:
	_release_delayed_snapshots()
	match role:
		Role.SERVER:
			_server_tick(delta)
		Role.PREDICTED:
			_predicted_tick(delta)


func _process(delta: float) -> void:
	if role != Role.INTERPOLATED:
		return
	_release_delayed_snapshots()
	if _interpolator.sample(delta):
		player.position = _interpolator.position
		player.set_yaw(_interpolator.yaw)
		player.is_dashing = _interpolator.dashing
		player.attack_index = _interpolator.attack_index
		player.attack_count = _interpolator.attack_count
		player.is_attacking = _interpolator.attacking
		player.steering_slash = _interpolator.extra.steering
		player.charge_travelled = _interpolator.extra.travelled
		player.charge_cooldown_left = _interpolator.extra.cooldown
		player.is_special_attacking = _interpolator.special_attacking
		player.is_charging = _interpolator.charging


#region SERVER

func _server_tick(delta: float) -> void:
	var frame: Dictionary
	if player.is_local():
		# Offline: our own keyboard, no network in between.
		var sample := player_input.sample()
		frame = {"seq": _used_seq + 1, "dir": sample.dir, "dash": sample.dash, "attack": sample.attack, "held": sample.held, "special": sample.special, "charge": sample.charge, "aim": sample.aim}
	elif not _input_queue.is_empty():
		frame = _input_queue.pop_front()
		_last_dir = frame.dir
	else:
		# Input is late: keep moving the way the player last moved.
		frame = {"seq": _used_seq, "dir": _last_dir, "dash": false, "attack": false, "held": false, "special": false, "charge": false, "aim": Vector3.ZERO}

	player.simulate(frame.dir, frame.dash, frame.attack, frame.special, frame.charge, frame.aim, delta, frame.held)
	_used_seq = frame.seq
	_publish_snapshot()


func _publish_snapshot() -> void:
	snapshot = [Engine.get_physics_frames(), _used_seq] + player.get_sim_state()


## Client → server: the newest inputs. `directions` are ground (x, z) vectors,
## oldest first; the last one has sequence number `newest_seq`. `buttons` has
## one byte per input: bit 0 = dash, bit 1 = attack, bit 2 = special attack,
## bit 3 = charge, bit 4 = primary held
## (see BUTTON_*). `aims`
## has one ground (x, z) attack direction per input (zero = none).
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_receive_inputs(newest_seq: int, directions: PackedVector2Array, buttons: PackedByteArray, aims: PackedVector2Array) -> void:
	if player.is_dead:
		return
	if role != Role.SERVER or multiplayer.get_remote_sender_id() != player.get_peer_id():
		return
	if directions.size() != buttons.size() or directions.size() != aims.size() or directions.size() > MAX_INPUTS_PER_PACKET:
		return
	var first_seq := newest_seq - directions.size() + 1
	for i in directions.size():
		var seq := first_seq + i
		if seq <= _last_received_seq:
			continue  # Already have it (inputs are sent several times).
		_input_queue.append({"seq": seq, "dir": Vector3(directions[i].x, 0, directions[i].y), "dash": (buttons[i] & BUTTON_DASH) != 0, "attack": (buttons[i] & BUTTON_ATTACK) != 0, "held": (buttons[i] & BUTTON_ATTACK_HELD) != 0, "special": (buttons[i] & BUTTON_SPECIAL) != 0, "charge": (buttons[i] & BUTTON_CHARGE) != 0, "aim": Vector3(aims[i].x, 0, aims[i].y)})
		_last_received_seq = seq
	while _input_queue.size() > MAX_SERVER_QUEUE:
		var dropped: Dictionary = _input_queue.pop_front()
		# Don't lose a button press.
		if dropped.dash:
			_input_queue[0].dash = true
		if dropped.attack and not _input_queue[0].attack:
			_input_queue[0].attack = true
			_input_queue[0].aim = dropped.aim
		if dropped.special and not _input_queue[0].special:
			_input_queue[0].special = true
			_input_queue[0].aim = dropped.aim
		if dropped.charge and not _input_queue[0].charge:
			_input_queue[0].charge = true
			_input_queue[0].aim = dropped.aim

#endregion


#region PREDICTED

func _predicted_tick(delta: float) -> void:
	if not _pending_snapshot.is_empty():
		_reconcile(_pending_snapshot)
		_pending_snapshot = []

	var sample := player_input.sample()
	_seq += 1
	_history.append({"seq": _seq, "dir": sample.dir, "dash": sample.dash, "attack": sample.attack, "held": sample.held, "special": sample.special, "charge": sample.charge, "aim": sample.aim})
	if _history.size() > MAX_HISTORY:
		_history.pop_front()
	_send_inputs()
	player.simulate(sample.dir, sample.dash, sample.attack, sample.special, sample.charge, sample.aim, delta, sample.held)

	# Fade out the difference left by the last correction.
	_visual_offset *= exp(-CORRECTION_FADE_SPEED * delta)
	player.pivot.position = _visual_offset


## Restart from the server's state and replay the inputs it hasn't used yet.
func _reconcile(server_snapshot: Array) -> void:
	var tick: int = server_snapshot[0]
	if tick <= _last_snapshot_tick:
		return
	_last_snapshot_tick = tick

	var used_seq: int = server_snapshot[1]
	while not _history.is_empty() and _history[0].seq <= used_seq:
		_history.pop_front()

	var predicted_position := player.position
	player.set_sim_state(server_snapshot.slice(2))
	var tick_delta := 1.0 / Engine.physics_ticks_per_second
	for frame in _history:
		player.simulate(frame.dir, frame.dash, frame.attack, frame.special, frame.charge, frame.aim, tick_delta, frame.held)

	var error := predicted_position - player.position
	last_correction = error.length()
	if last_correction > SNAP_DISTANCE:
		_visual_offset = Vector3.ZERO  # Too far off: jump.
	elif last_correction > 0.001:
		# Keep the capsule where it was drawn and fade towards the corrected spot.
		_visual_offset += error
		correction_count += 1


func _send_inputs() -> void:
	var count := mini(_history.size(), MAX_INPUTS_PER_PACKET)
	var directions := PackedVector2Array()
	var buttons := PackedByteArray()
	var aims := PackedVector2Array()
	for i in range(_history.size() - count, _history.size()):
		var frame: Dictionary = _history[i]
		directions.append(Vector2(frame.dir.x, frame.dir.z))
		buttons.append((BUTTON_DASH if frame.dash else 0) | (BUTTON_ATTACK if frame.attack else 0) | (BUTTON_SPECIAL if frame.special else 0) | (BUTTON_CHARGE if frame.charge else 0) | (BUTTON_ATTACK_HELD if frame.held else 0))
		aims.append(Vector2(frame.aim.x, frame.aim.z))
	var newest_seq: int = _history.back().seq

	if _one_way_lag > 0.0:
		get_tree().create_timer(_one_way_lag, true, true).timeout.connect(func() -> void:
			if is_inside_tree() and Network.is_online():
				_rpc_receive_inputs.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, newest_seq, directions, buttons, aims))
	else:
		_rpc_receive_inputs.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, newest_seq, directions, buttons, aims)

#endregion


#region Receiving snapshots (clients)

func _on_snapshot_received(value: Array) -> void:
	if is_node_ready() and player.is_dead:
		return
	# Also runs on the server when it publishes; and possibly before _ready
	# when the player is being spawned, so the role may not be known yet.
	if value.is_empty() or (is_inside_tree() and multiplayer.is_server()):
		return
	if _one_way_lag > 0.0:
		_delayed_snapshots.append([Time.get_ticks_msec() / 1000.0 + _one_way_lag, value])
	else:
		_apply_snapshot(value)


func _apply_snapshot(value: Array) -> void:
	_pending_snapshot = value
	# value = [tick, seq, ...Player.get_sim_state()]; state[3] is is_dashing,
	# state[8] is_attacking, state[11] attack_index, state[12] attack_count,
	# state[15] is_special_attacking, state[20] is_charging, state[25] steering_slash.
	# The two leading fields are tick and input sequence.
	var extra := {"steering": value[27], "travelled": value[24], "cooldown": value[25]}
	_interpolator.push(value[0], value[2], value[3], value[5], value[10], value[13], value[14], value[17], value[22], extra)


func _release_delayed_snapshots() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	while not _delayed_snapshots.is_empty() and _delayed_snapshots[0][0] <= now:
		_apply_snapshot(_delayed_snapshots.pop_front()[1])

#endregion
