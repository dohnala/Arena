class_name Ravager
extends EnemyBody
## A blocking temple guardian. The server chooses a starting hand and
## two or three swipes with equal odds. Overlap the returning step with the next swipe's
## opening stance. Every swing and recovery uses swipe_speed.
## A retreat can replace a follow-up swipe with a jump after the aggro delay.
## A jump leads a retreat more than a sidestep and locks at takeoff.
## The ground capsule passes over players in flight, but still stops at walls.
## Clients use the synchronized jump phase for local movement collision.

enum State { IDLE, RUN, TURN, SWIPE, JUMP, DEAD }
const CLIPS: Array[StringName] = [
	&"idle", &"run", &"turn_left_90", &"turn_right_90",
	&"attack_swipe_left", &"attack_swipe_right", &"attack_jump", &"die",
]
const TAKEOFF := 0.4 # Clip seconds, after the crouch.
## Start as the lunging foot steps back. The next clip holds its stance
## for nine frames, giving the foot time to settle before the new step.
const SWIPE_BLEND_START := 62.0 / 30.0
const STANCE_BLEND := 9.0 / 30.0

@export_group("Combos")
## Two clips in left, right order. Cooldown is the pause after a whole combo.
@export var swipe: EnemyAttack
## One slam clip. Its cooldown is independent of the combo pause.
@export var jump: EnemyAttack
## Maximum centre distance for another swipe, as a multiple of attack_radius.
@export_range(1.0, 4.0, 0.1) var chain_range_multiplier := 2.0
## Chance of a ready jump following a multi-swipe combo.
@export_range(0, 1, 0.05) var finisher_chance := 0.5
## Playback multiplier for every swipe, including its recovery.
@export_range(0.5, 3, 0.05) var swipe_speed := 1.45
## Playback multiplier for quarter turns.
@export_range(1, 6, 0.1) var turn_playback := 3.5
## Clip seconds of follow-through before a jump finisher.
@export_range(0.1, 1.2, 0.05, "suffix:s") var chain_delay := 0.35
@export_group("Leap")
## Seconds after acquiring a target before any jump can start, including finishers.
@export_range(0.0, 15.0, 0.1, "or_greater", "suffix:s") var jump_aggro_delay := 2.0
## Minimum target distance for a normal gap closer. Retreats and finishers can start closer.
@export_range(1, 20, 0.5, "suffix:m") var jump_min_range := 6.0
## Maximum horizontal travel per jump.
@export_range(2, 20, 0.5, "suffix:m") var jump_range := 14.0
## Impact radius from the actual landing point to the player's edge.
@export_range(1, 8, 0.1, "suffix:m") var jump_radius := 3.0
## Extra gap between body edges at the predicted landing.
@export_range(0, 1, 0.05, "suffix:m") var landing_gap := 0.25
## Multiplier from the highest hip position until the slam hits.
@export_range(1, 4, 0.1) var descent_speed := 2.0
## Max target speed used to lead a leap. Don't chase a dash across the room.
@export_range(0, 12, 0.5, "suffix:m/s") var lead_speed := 10.0
## Fraction of predicted travel to follow when crossing or approaching.
@export_range(0.0, 1.0, 0.05) var prediction_weight := 0.5
## Fraction along the line directly away from us, to keep closing the gap.
@export_range(0.0, 1.0, 0.05) var retreat_weight := 0.9

var state := State.IDLE
var _combo_left := 0.0
var _jump_left := 0.0
var _remaining := 0
var _hand := 0
var _finisher := false
var _landed := false
var _turn_start := 0.0
var _takeoff_position := Vector3.ZERO
var _flight := Vector3.ZERO
var _launched := false
var _action: Animation
var _airborne := false
var _underfoot: Array[Player] = []


func _ready() -> void:
	_setup_body(&"ravager", CLIPS)
	_run_clip_speed = _clip_speed(&"run")
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_animation.animation_finished.connect(_finished)
	_play(&"idle", 0.0)


func blocks_movement() -> bool:
	return not _airborne


func _follow_clip(clip: StringName, phase: float) -> void:
	super(clip, phase)
	var flying := false
	if clip == jump.clips[0] and phase >= TAKEOFF:
		var hit: float = _animation.get_animation(_clip(clip)).get_meta(&"hit_time")
		flying = phase < hit
	_set_airborne(flying)


func _set_airborne(flying: bool) -> void:
	if _airborne == flying:
		return
	_airborne = flying
	if flying:
		collision_layer &= ~Player.PLAYER_LAYER
		collision_mask &= ~Player.PLAYER_LAYER
		return
	# Don't let physics recovery shove a player out of the landing capsule.
	# Everyone else is blocked immediately, even in a crowded landing.
	for player: Player in get_tree().get_nodes_in_group(Player.GROUP):
		if _flat_to(player).length() < radius + PLAYER_RADIUS and player not in _underfoot:
			add_collision_exception_with(player)
			player.add_collision_exception_with(self)
			_underfoot.append(player)
	collision_layer |= Player.PLAYER_LAYER
	collision_mask |= Player.PLAYER_LAYER


func _clear_landing_exceptions() -> void:
	for i in range(_underfoot.size() - 1, -1, -1):
		var player := _underfoot[i]
		if is_instance_valid(player):
			if not is_dead and _flat_to(player).length() < radius + PLAYER_RADIUS:
				continue
			remove_collision_exception_with(player)
			player.remove_collision_exception_with(self)
		_underfoot.remove_at(i)


func take_damage(amount: float, _push := Vector3.ZERO) -> void:
	if multiplayer.is_server() and not is_dead and amount > 0.0:
		health -= amount


func _physics_process(delta: float) -> void:
	if not _underfoot.is_empty():
		_clear_landing_exceptions()
	if not multiplayer.is_server() or is_dead:
		return
	_combo_left = maxf(0.0, _combo_left - delta)
	_jump_left = maxf(0.0, _jump_left - delta)
	_update_target()
	match state:
		State.SWIPE:
			_update_swipe(delta)
		State.JUMP:
			_update_jump(delta)
		State.TURN:
			_stand()
			var pivot: Vector2 = _action.get_meta(&"pivot")
			var fraction := smoothstep(pivot.x, pivot.y, _animation.current_animation_position)
			rotation.y = _turn_start + float(_action.get_meta(&"turn_angle")) * fraction
		_:
			_pursue(delta)
	_send_state(delta)


func _target_changed() -> void:
	if target:
		# Reacquiring a player must never shorten an existing jump cooldown.
		_jump_left = maxf(_jump_left, jump_aggro_delay)


func _pursue(delta: float) -> void:
	if not target:
		_stand()
		_idle()
		return
	var offset := _flat_to(target)
	var distance := offset.length()
	var close := distance <= attack_radius * 0.9 + PLAYER_RADIUS
	var direction := offset.normalized() if close else _way_to(target, delta)
	var angle := (-global_basis.z).signed_angle_to(direction, Vector3.UP)
	if absf(angle) > deg_to_rad(70):
		_stand()
		_turn_start = rotation.y
		_begin(State.TURN, &"turn_left_90" if angle > 0 else &"turn_right_90", turn_playback)
		return
	if _combo_left <= 0 and _can_jump(false) and _in_reach(target, jump_range + jump_radius, 70):
		_stand()
		_start_jump()
		return
	if close:
		_stand()
		_face(direction, delta)
		_in_reach_time += delta
		if _combo_left <= 0 and _in_reach_time >= attack_delay and _in_reach(target, attack_radius, attack_arc * 0.5):
			_start_combo()
		else:
			_idle()
		return
	_in_reach_time = 0.0
	# Don't strafe across a planted foot while rounding a corner.
	_face(direction, delta)
	_go(-global_basis.z, run_speed, delta)
	var moved := get_position_delta()
	var speed := Vector2(moved.x, moved.z).length() / delta
	if speed < 0.05:
		_idle()
		return
	if state != State.RUN:
		_begin(State.RUN, &"run", 1.0)
	_animation.speed_scale = speed / _run_clip_speed


func _begin(next: State, clip: StringName, speed: float) -> void:
	state = next
	_action = _animation.get_animation(_clip(clip))
	_animation.speed_scale = speed
	_play(clip, 0.12)


## Both the server and remote playback enter clips here.
func _start_clip(clip: StringName, blend: float) -> void:
	if clip in swipe.clips and _animation.assigned_animation.get_slice("/", 1) in swipe.clips:
		blend = STANCE_BLEND
	super(clip, blend)


func _idle() -> void:
	if state != State.IDLE:
		_begin(State.IDLE, &"idle", 1.0)


func _start_combo() -> void:
	_remaining = randi_range(2, 3)
	_hand = randi_range(0, 1)
	_finisher = randf() < finisher_chance
	_next_swipe()


func _next_swipe() -> void:
	_remaining -= 1
	_landed = false
	_begin(State.SWIPE, swipe.clips[_hand], swipe_speed)
	_hand = 1 - _hand


func _update_swipe(delta: float) -> void:
	_stand()
	var time := _animation.current_animation_position
	var hit: float = _action.get_meta(&"hit_time")
	if target and time < hit - 0.32:
		_face(_flat_to(target).normalized(), delta)
	if not _landed and (time >= hit or is_equal_approx(time, hit)):
		_landed = true
		_strike(swipe)
	if time < (SWIPE_BLEND_START if _remaining > 0 else hit + chain_delay):
		return
	if _remaining > 0:
		if target and _flat_to(target).length() <= attack_radius * chain_range_multiplier:
			_next_swipe()
			return
		# Commit once. If the leap is blocked, finish this swipe's recovery
		# and take the normal combo cooldown, even if the player comes back.
		_remaining = 0
		_finisher = false
		if _can_jump(true):
			_start_jump()
	elif _finisher and _can_jump(true):
		_start_jump()


func _can_jump(finisher: bool) -> bool:
	if _jump_left > 0 or not target:
		return false
	var offset := _flat_to(target)
	var distance := offset.length()
	if distance > jump_range + jump_radius:
		return false
	var fleeing := _target_velocity().dot(offset.normalized()) > 1.0
	if not finisher and distance < jump_min_range and not fleeing:
		return false
	# Pursue around walls rather than spending the leap against one.
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, target.global_position, WORLD_LAYER)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _target_velocity() -> Vector3:
	var body := target as CharacterBody3D
	if not body:
		return Vector3.ZERO
	return Vector3(body.velocity.x, 0, body.velocity.z).limit_length(lead_speed)


func _start_jump() -> void:
	_launched = false
	_landed = false
	_begin(State.JUMP, jump.clips[0], 1.0)


func _update_jump(delta: float) -> void:
	var time := _animation.current_animation_position
	var hit: float = _action.get_meta(&"hit_time")
	var apex: float = _action.get_meta(&"apex")
	if time < TAKEOFF:
		_stand()
		if target:
			_face(_flat_to(target).normalized(), delta)
		return
	if not _launched:
		_launched = true
		_set_airborne(true)
		_takeoff_position = global_position
		_flight = Vector3.ZERO
		if target:
			var eta := maxf(apex - time, 0.0) + (hit - apex) / descent_speed
			var offset := _flat_to(target)
			var direction := offset.normalized()
			var motion := _target_velocity()
			var retreat := direction * maxf(motion.dot(direction), 0.0)
			var lead := retreat * retreat_weight + (motion - retreat) * prediction_weight
			var aim := offset + lead * eta
			var travel := clampf(aim.length() - radius - PLAYER_RADIUS - landing_gap, 0.0, jump_range)
			_flight = aim.normalized() * travel
			if travel > 0.0:
				rotation.y = atan2(-aim.x, -aim.z)
	if _landed:
		_stand()
		return
	_animation.speed_scale = descent_speed if time >= apex else 1.0
	# Horizontal motion uses real flight time. Speeding the descent must
	# not double the horizontal speed at the apex.
	var duration := apex - TAKEOFF + (hit - apex) / descent_speed
	var elapsed := minf(time, apex) - TAKEOFF + maxf(time - apex, 0.0) / descent_speed
	var fraction := smoothstep(0.0, duration, elapsed)
	var step := _takeoff_position + _flight * fraction - global_position
	step.y = 0.0
	if not step.is_zero_approx() and move_and_collide(step):
		# Stop at walls, props or other enemies.
		_takeoff_position = global_position
		_flight = Vector3.ZERO
	if time >= hit:
		_landed = true
		_set_airborne(false)
		_animation.speed_scale = 1.0
		_strike(jump, jump_radius, 360.0)


func _finished(clip: StringName) -> void:
	if is_dead:
		if clip == _clip(&"die"):
			queue_free()
		return
	if not multiplayer.is_server():
		return
	match state:
		State.TURN:
			rotation.y = _turn_start + float(_action.get_meta(&"turn_angle"))
		State.SWIPE, State.JUMP:
			if state == State.JUMP:
				_jump_left = maxf(_jump_left, jump.cooldown)
			_combo_left = swipe.cooldown
			_in_reach_time = 0.0
	_repath_left = 0.0
	_idle()


func _play_death() -> void:
	_begin(State.DEAD, &"die", 1.0)
