class_name Ravager
extends EnemyBody
## Confirmed wounds pair stone chips and sparks with steel clashes at the same hit height.
## A blocking temple guardian. The server chooses a starting hand and
## two or three swipes with equal odds. Overlap the returning step with the next swipe's
## opening stance. Every swing and recovery uses swipe_speed.
## Face the target before each swipe, then hold through recovery. EnemyBody sends the fixed
## sector immediately so remote countdowns avoid the animation interpolation delay.
## A retreat can replace a follow-up swipe with a jump after the aggro delay.
## Approach distance and combo cutoff are centre distances independent of swipe reach.
## A jump leads a retreat more than a sidestep and locks at takeoff.
## Warn players of the locked impact area until the slam hits or is cancelled.
## Only a confirmed landing scatters loose stone and fractures the floor.
## The ground capsule passes over players in flight, but still stops at walls.
## Clients use the synchronized jump phase for local movement collision.
## Fissure emission is off by default. The separate pass still draws flashes and cuts.
## The red hit flash briefly suppresses fissure light while cuts remain visible.
## Hits shed sparks and stone. Ground Slam cuts downwards, primary hits across.
## Swipe spray follows the active hand across the body. Jump spray is radial.
## Start the ash dissolve halfway through Die while the body settles.

enum State { IDLE, RUN, TURN, SWIPE, JUMP, DEAD, ALIGN }
const LIGHT_IMPACT := preload("res://assets/audio/warrior/ravager_light.wav")
const HEAVY_IMPACT := preload("res://assets/audio/warrior/ravager_heavy.wav")

const CLIPS: Array[StringName] = [
	&"idle", &"run", &"turn_left_90", &"turn_right_90",
	&"attack_swipe_left", &"attack_swipe_right", &"attack_jump", &"die",
]
const TAKEOFF := 0.4 # Clip seconds, after the crouch.
## Wound sweep values ±1 are horizontal, 0 is a blunt hit.
const DOWNSTROKE := 2
## Start as the lunging foot steps back. The next clip holds its stance
## for nine frames, giving the foot time to settle before the new step.
const SWIPE_BLEND_START := 62.0 / 30.0
const STANCE_BLEND := 9.0 / 30.0

@export_group("Combos")
## Two clips in left, right order. Cooldown is the pause after a whole combo.
@export var swipe: EnemyAttack
## One slam clip. Its cooldown is independent of the combo pause.
@export var jump: EnemyAttack
## Stop running this far from the player's centre, capped at swipe reach.
@export_range(0.5, 6.0, 0.05, "suffix:m") var stopping_distance := 3.4
## Maximum centre distance for starting another swipe in the same combo.
@export_range(0.5, 12.0, 0.05, "suffix:m") var chain_distance := 5.2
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
@export_range(0, 3, 0.05, "suffix:m") var landing_gap := 1.45
## Multiplier from the highest hip position until the slam hits.
@export_range(1, 4, 0.1) var descent_speed := 2.0
## Max target speed used to lead a leap. Don't chase a dash across the room.
@export_range(0, 12, 0.5, "suffix:m/s") var lead_speed := 10.0
## Fraction of predicted travel to follow when crossing or approaching.
@export_range(0.0, 1.0, 0.05) var prediction_weight := 0.5
## Fraction along the line directly away from us, to keep closing the gap.
@export_range(0.0, 1.0, 0.05) var retreat_weight := 0.9
@export_group("Fissures")
## Resting emission between beats (HDR).
@export_range(0.0, 10.0, 0.1) var ember_energy := 0.0
## Extra emission at the peak of each beat. Set to zero for a steady glow.
@export_range(0.0, 15.0, 0.1) var pulse_energy := 0.0
## Seconds between heartbeats.
@export_range(0.5, 6.0, 0.1, "suffix:s") var pulse_period := 2.4
@export_group("Sword cuts")
## Seconds from first contact until the cut cools completely.
@export_range(0.2, 3.0, 0.05, "suffix:s") var cut_duration := 0.85
## Full length across the body and width of the glowing centre.
@export_range(0.3, 3.0, 0.05, "suffix:m") var cut_length := 1.65
@export_range(0.01, 0.2, 0.005, "suffix:m") var cut_width := 0.065
@export_group("Impact")
## Counts for a heavy strike. Light hits shed about half as much.
@export_range(0, 80) var spark_count := 32
@export_range(0, 20) var chip_count := 10
@export_group("Landing")
## Visual fracture radius in metres, independent of the damage radius.
@export_range(0.5, 3.0, 0.1, "suffix:m") var fracture_radius := 2.15
@export_range(0, 40) var landing_rocks := 16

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
var _landing: RavagerLanding
var _pending_landing := Vector3.INF
var _warning_point := Vector3.ZERO
var _warned_peers := PackedInt32Array()
var _launched := false
var _action: Animation
var _dissolving := false
var _glow: ShaderMaterial
var _airborne := false
var _underfoot: Array[Player] = []
var _cuts: MoltenCuts


func _ready() -> void:
	_setup_body(&"ravager", CLIPS)
	if DisplayServer.get_name() != "headless":
		_setup_fissures()
		_landing = RavagerLanding.new()
		add_child(_landing)
	_run_clip_speed = _clip_speed(&"run")
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_animation.animation_finished.connect(_finished)
	_play(&"idle", 0.0)


func _setup_fissures() -> void:
	_glow = ShaderMaterial.new()
	_glow.shader = preload("res://assets/shaders/ravager_fissures.gdshader")
	_glow.set_shader_parameter(&"ember_energy", ember_energy)
	_glow.set_shader_parameter(&"pulse_energy", pulse_energy)
	_glow.set_shader_parameter(&"period", pulse_period)
	# Stagger multiple Ravagers without consuming gameplay randomness.
	_glow.set_shader_parameter(&"phase", float(get_instance_id() % 997) / 997.0)
	var mesh := $Body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var stone := mesh.get_active_material(0).duplicate() as BaseMaterial3D
	_glow.set_shader_parameter(&"paint", stone.albedo_texture)
	stone.next_pass = _glow
	mesh.set_surface_override_material(0, stone)
	_cuts = MoltenCuts.new(_skeleton, _glow)
	add_child(_cuts)


## Sector hits have no mesh contact point. Use the baked trail height and
## sweep, independent of the attack's knockback settings.
func take_slash(amount: float, away: Vector3, impulse: float, player_y: float, clip: StringName, hit: int) -> void:
	if not multiplayer.is_server() or is_dead or amount <= 0.0:
		return
	var arcs: Array = SwordArcs.ARCS.get(clip, [])
	if hit >= arcs.size():
		take_damage(amount, away * impulse)
		return
	var arc: Dictionary = arcs[hit]
	var angles: Array = arc.angles
	var level: float = player_y + arc.centre.y - global_position.y
	var sweep := -1 if angles.back() > angles.front() else 1
	if clip == &"attack_jump":
		sweep = DOWNSTROKE
	_wound(away, level, impulse >= heavy_impulse, sweep)
	health -= amount


func _set_hit_flash(strength: float) -> void:
	_glow.set_shader_parameter(&"hit_flash", strength)


func _show_wound(away: Vector3, level: float, heavy: bool, sweep: int, _kind := -1) -> void:
	_play_impact(HEAVY_IMPACT if heavy else LIGHT_IMPACT, level)
	if not _cuts:
		return
	var normal := -away
	var along := Vector3.DOWN if sweep == DOWNSTROKE else normal.cross(Vector3.UP) * sweep
	var at := global_position + Vector3.UP * level
	if sweep != 0:
		at = _cuts.add_cut(at, normal, along, cut_duration, cut_length, cut_width)
	var burst := MoltenImpact.new()
	add_child(burst)
	# The slam still throws chips outwards from the impact centre.
	var scatter := normal if sweep == DOWNSTROKE else normal + along
	burst.launch(at + normal * radius * 0.8, scatter, global_position.y, heavy, spark_count, chip_count)


func blocks_movement() -> bool:
	return not _airborne


func _follow_clip(clip: StringName, phase: float) -> void:
	super(clip, phase)
	var flying := false
	if clip == jump.clips[0] and phase >= TAKEOFF:
		var hit: float = _animation.get_animation(_clip(clip)).get_meta(&"hit_time")
		flying = phase < hit
	_set_airborne(flying)
	# The reliable impact can arrive before the interpolated jump touches down.
	if not flying and _pending_landing.is_finite():
		_landing.burst(_pending_landing, fracture_radius, landing_rocks)
		_pending_landing = Vector3.INF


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


func take_damage(amount: float, push := Vector3.ZERO, _kind := -1) -> void:
	if multiplayer.is_server() and not is_dead and amount > 0.0:
		push.y = 0.0
		var away := push.normalized() if not push.is_zero_approx() else global_basis.z
		_wound(away, height * 0.52, push.length() >= heavy_impulse)
		health -= amount


func _physics_process(delta: float) -> void:
	if not _underfoot.is_empty():
		_clear_landing_exceptions()
	if is_dead:
		# Both server and clients follow their own Die playback.
		if not _dissolving and _animation.current_animation_position >= _action.length * 0.5:
			_dissolving = true
			_dissolve_death(1.2, Vector3(0, 0, 2.1), Vector2(1.65, 1.5))
		return
	if not multiplayer.is_server():
		return
	_combo_left = maxf(0.0, _combo_left - delta)
	_jump_left = maxf(0.0, _jump_left - delta)
	_update_target()
	match state:
		State.SWIPE:
			_update_swipe()
		State.ALIGN:
			_stand()
			if not target or _flat_to(target).length() > chain_distance:
				_finish_combo()
				_idle()
			elif _aim_swipe(delta):
				_next_swipe()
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
	# Keep a small margin inside hit range even if the Inspector setting is larger.
	var stop_at := minf(stopping_distance, attack_radius + PLAYER_RADIUS - 0.01)
	var close := distance <= stop_at + 0.001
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
		var aligned := _aim_swipe(delta)
		_in_reach_time += delta
		if aligned and _combo_left <= 0 and _in_reach_time >= attack_delay:
			_start_combo()
		else:
			_idle()
		return
	_in_reach_time = 0.0
	# Don't strafe across a planted foot while rounding a corner.
	_face(direction, delta)
	# Shorten the final stride instead of overshooting the stop by a physics tick.
	_go(-global_basis.z, minf(run_speed, (distance - stop_at) / delta), delta)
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


func _aim_swipe(delta: float) -> bool:
	var direction := _flat_to(target).normalized()
	if delta > 0.0:
		_face(direction, delta)
	return (-global_basis.z).is_equal_approx(direction)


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


func _update_swipe() -> void:
	_stand()
	var time := _animation.current_animation_position
	var hit: float = _action.get_meta(&"hit_time")
	if not _landed:
		# Left swings towards local +X. Read the active clip, not the queued hand.
		var across := 1.0 if _animation.assigned_animation == _clip(&"attack_swipe_left") else -1.0
		if time < hit and not is_equal_approx(time, hit):
			_update_swipe_warning(across, (hit - time) / swipe_speed, hit / swipe_speed)
			return
		_landed = true
		_end_swipe_warning()
		_strike(swipe, Vector3(across, -0.55, -0.32))
	if time < (SWIPE_BLEND_START if _remaining > 0 else hit + chain_delay):
		return
	if _remaining > 0:
		if target and _flat_to(target).length() <= chain_distance:
			# Preserve the direct blend if still aligned. Otherwise leave the
			# committed clip before turning, with no warning until the next swing.
			if _aim_swipe(0.0):
				_next_swipe()
			else:
				_begin(State.ALIGN, &"idle", 1.0)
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
		_warning_point = _preview_landing()
		_warned_peers.clear()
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
		_correct_warning(global_position)
	elif _warning_point.distance_to(_takeoff_position + _flight) > 0.02:
		# A body that blocked the initial sweep may have moved clear.
		_correct_warning(_preview_landing())
	if time >= hit:
		_landed = true
		_set_airborne(false)
		_end_warning(true)
		_animation.speed_scale = 1.0
		_strike(jump, Vector3.ZERO, jump_radius, 360.0)
	else:
		_update_warning(duration - elapsed, duration)


## Preview the same capsule sweep without moving or changing the attack.
func _preview_landing() -> Vector3:
	var goal := _takeoff_position + _flight
	var remaining := goal - global_position
	if not remaining.is_zero_approx():
		var obstacle := move_and_collide(remaining, true)
		if obstacle:
			return global_position + obstacle.get_travel()
	return goal


func _correct_warning(point: Vector3) -> void:
	if _warning_point.distance_to(point) > 0.02:
		_warning_point = point
		_warned_peers.clear()


func _update_warning(remaining: float, duration: float) -> void:
	if _warning:
		_warning.update_warning(_warning_point, jump_radius, remaining, duration)
	if Network.is_online():
		# A player joining in flight gets the remaining time on their first tick.
		for peer in _audience():
			if peer not in _warned_peers:
				_rpc_warning.rpc_id(peer, _warning_point, jump_radius, remaining, duration, false)
				_warned_peers.append(peer)


@rpc("authority", "call_remote", "reliable")
func _rpc_warning(at: Vector3, reach: float, remaining: float, duration: float, landed: bool) -> void:
	if _warning and not is_dead:
		_warning.update_warning(at, reach, remaining, duration)
		if landed:
			_pending_landing = at


func _end_warning(landed := false) -> void:
	if _warning:
		_warning.cancel()
		if landed:
			_landing.burst(global_position, fracture_radius, landing_rocks)
	if multiplayer.is_server() and Network.is_online():
		for peer in _audience():
			if peer in _warned_peers:
				_rpc_warning.rpc_id(peer, global_position, jump_radius, 0.0, 0.0, landed)
	_warned_peers.clear()


func _finished(_clip_name: StringName) -> void:
	if is_dead or not multiplayer.is_server():
		return
	match state:
		State.TURN:
			rotation.y = _turn_start + float(_action.get_meta(&"turn_angle"))
		State.SWIPE, State.JUMP:
			if state == State.JUMP:
				_jump_left = maxf(_jump_left, jump.cooldown)
			_finish_combo()
	_repath_left = 0.0
	_idle()


func _finish_combo() -> void:
	_combo_left = swipe.cooldown
	_in_reach_time = 0.0


func _play_death() -> void:
	_end_swipe_warning()
	_end_warning()
	_begin(State.DEAD, &"die", 1.0)
