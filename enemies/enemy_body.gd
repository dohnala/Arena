class_name EnemyBody
extends CharacterBody3D
## Shared humanoid enemy body. Each subclass owns its decisions, attack sequence
## and death presentation. Only the server moves, chooses targets and hits.
## Clients interpolate the body and follow its clip, including late joins.
## Server-owned poise controls stagger, recovery, immunity and regeneration.
## Subclasses choose eligible breaking hits, reactions and action cleanup.
## Aggro clips share planted facing and a voice cue tied to rendered clip time.
## The server allows one opening cry per enemy, spaced across the arena.
## Any living Warrior can close the gap and force an immediate combat response.
## The attack selects the Warrior's pain tier, even on a silent impact.
## All targets of one strike receive the same contact take. Misses don't advance it.
## A protected roll counts as a miss for this strike without losing aggro.
## Confirmed wounds drive the flash and spatial contact sound. Each enemy
## supplies its own material response, independent of the Warrior's swing.
## A wound carries the Player.Impact that landed (protocol 37), so an enemy
## can sound each attack differently (the Husk does).
## Enemies can hold their pose or keep animating during the shared ash dissolve.
## The last confirmed wound anchors the shared kill sound. The ash cue plays
## once when the subclass starts its dissolve, independent of the death cry.
## Dead players remain network viewers but are excluded from aggro and strikes.
## Locked sector warnings count down independently of interpolated enemy poses.
## Strikes carry the attacking hand's travel for blood spray, never for movement.

## All enemies use layer 3. Blocking ones also use the player layer.
const ENEMY_LAYER := 1 << 2
## The level and other bodies on the default layer.
const WORLD_LAYER := 1 << 0
## Radius (m) of a player's body, for the attack's reach.
const PLAYER_RADIUS := 0.5
## Server → clients updates per second.
const SYNC_RATE := 20.0
## How far in the past (server ticks) clients show it, so they always blend
## between two updates they already have: two updates' worth, plus slack.
const SYNC_DELAY_TICKS := 7.0
## Refresh during scene loading, when the first warning can queue behind a slow frame.
const SWIPE_REFRESH := 0.15 # Seconds.
## How often (s) it re-plans its path to a target that keeps moving.
const REPATH_TIME := 0.25
## Cross-fade (s) into each kind of clip.
const BLEND_IDLE := 0.5
const BLEND_MOVE := 0.3
const BLEND_ACTION := 0.2
## Seconds to retain the body from the start of the dissolve, including drifting ash.
const DEATH_TIME := 2.2
const KILL_IMPACT := preload("res://assets/audio/warrior/husk_kill.wav")
const DISSOLVE_SOUNDS: Array[AudioStream] = [
	preload("res://assets/audio/temple_husk/dissolve_whoosh_1.wav"),
	preload("res://assets/audio/temple_husk/dissolve_whoosh_3.wav"),
]

signal health_changed(health: float, max_health: float)
signal died

## Body size (m), for targeting and hits: the attacks reach a body of this
## radius and height standing on the origin.
@export_range(0.1, 2.0, 0.05, "suffix:m") var radius := 0.4
@export_range(0.5, 5.0, 0.05, "suffix:m") var height := 2.6
## Health bar width (px on a 1080p screen) and height above the body (m).
@export var bar_width := 60.0
@export var bar_gap := 0.3
@export_group("Health")
## Health the enemy spawns with. Lowering it below the current health lowers
## the health too.
@export_range(1.0, 1000.0, 1.0, "or_greater") var max_health := 20.0:
	set(value):
		max_health = maxf(value, 1.0)
		health = health
@export_group("Behaviour")
## A player this close (m) gets noticed and chased.
@export_range(0.5, 50.0, 0.5, "suffix:m") var aggro_range := 10.0
## A chased player further than this (m) is given up on. Bigger than
## aggro_range, so it doesn't flicker between chasing and idling at the edge.
@export_range(0.5, 80.0, 0.5, "suffix:m") var leash_range := 16.0
## Skip or end the opening cry when a Warrior is this close.
@export_range(0.0, 30.0, 0.5, "suffix:m") var intro_distance := 10.0
## Only movement toward this enemy counts as rushing it.
@export_range(0.5, 20.0, 0.5, "suffix:m/s") var intro_rush_speed := 7.5
## Minimum interval between the starts of introductions in this world.
@export_range(0.0, 60.0, 0.5, "suffix:s") var intro_cooldown := 12.0
## Seconds its target must stay within attack reach before it attacks.
@export_range(0.0, 3.0, 0.05, "suffix:s") var attack_delay := 0.5
@export_group("Movement")
## Run speed (m/s). Match playback to the stride from the animation library.
@export_range(0.1, 15.0, 0.1, "suffix:m/s") var run_speed := 3.6
## How fast it turns to face where it goes or attacks (radians per second).
@export_range(0.5, 20.0, 0.1, "suffix:rad/s") var turn_speed := 4.0
@export_group("Attack")
## How far its attacks reach (m), from its centre to the edge of a player's
## body.
@export_range(0.1, 5.0, 0.05, "suffix:m") var attack_radius := 1.4
## Width (degrees) of the cone in front of it that its attacks hit.
@export_range(10.0, 360.0, 1.0, "suffix:°") var attack_arc := 120.0
@export_group("Poise")
## Zero disables poise. Enabled enemies lose it on each confirmed hit.
@export_range(0.0, 1000.0, 1.0, "or_greater") var max_poise := 0.0
## Uninterrupted time before lost poise starts returning.
@export_range(0.0, 10.0, 0.05, "suffix:s") var poise_regen_delay := 1.5
## Points regenerated per second.
@export_range(0.0, 500.0, 1.0, "suffix:/s") var poise_regen_rate := 15.0
## Time spent reeling after a break. Hits cannot prolong it.
@export_range(0.05, 5.0, 0.05, "suffix:s") var stagger_duration := 0.8
## After recovery, health damage still applies but poise cannot drop.
@export_range(0.0, 10.0, 0.05, "suffix:s") var stagger_immunity := 1.5

var poise := 0.0
var _regen_left := 0.0
var _stagger_left := 0.0
var _immunity_left := 0.0

@export_group("Hits")
## Impulse selects wound effects and the reaction clip, never the break itself.
@export_range(1.0, 5000.0, 5.0, "suffix:kg·m/s") var heavy_impulse := 300.0
## Time from the first rendered frame of a hit to the original material.
@export_range(0.02, 0.2, 0.005, "suffix:s") var hit_flash_duration := 0.1
## Local brightness multiplier. Zero disables the flash without hiding wounds.
@export_range(0.0, 2.0, 0.05) var hit_flash_intensity := 1.0
## Gain for confirmed light and heavy contacts (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var impact_volume_db := 0.0
## Gain for the shared whoosh as the body turns to ash (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var dissolve_volume_db := 0.0
var _last_wound := 0.0
var _kill_sound: AudioStream = KILL_IMPACT
var _dissolve_sound: AudioStream
@export_group("")

## Current health, 0..max_health. Set to max_health when the enemy spawns.
## Setting it updates the health bar and emits health_changed; at 0 the enemy
## dies. Damage happens on the server, which sends every change to the
## clients, so they remove the enemy too.
var health := 20.0:
	set(value):
		var previous := health
		health = clampf(value, 0.0, max_health)
		if is_node_ready():
			$HealthBar.set_health(health, max_health)
			if health != previous:
				health_changed.emit(health, max_health)
				_send_health()
			if health <= 0.0:
				_die()

var is_dead := false
## EnemySpawner owns removal of spawned enemies on the clients.
var spawned := false
## The player it is after (server); null when idle.
var target: Player = null
var _intro_decided := false
var _last_contact: AudioStream
@onready var _animation: AnimationPlayer = $Body/AnimationPlayer
@onready var _skeleton: Skeleton3D = $Body/Armature/GeneralSkeleton
@onready var _agent: NavigationAgent3D = $NavigationAgent3D
## Seconds until the path to the target is planned again.
var _repath_left := 0.0
## Seconds its target has been within attack reach without a break.
var _in_reach_time := 0.0
var _run_clip_speed := 1.0
## Server: seconds until the next update to the clients.
var _sync_left := 0.0
## Client: the server's updates (position, facing, clip, poise), shown
## a little in the past and blended between.
var _interpolator := SnapshotInterpolator.new()
var _showing_stagger := false
## Server, spawned: whether a peer may get its updates yet (it has the enemy).
var hears := Callable()

var _warning: LandingWarning
var _swipe_viewers := PackedInt32Array()
var _refresh_at := 0.0

var _flash_remaining := 0.0
var _flash_peak := 0.0
var _library: StringName
var _clips: Array[StringName]
var _voice: AudioStreamPlayer3D
var _aggro_takes: AudioStreamRandomizer
var _aggro_clip: StringName
var _aggro_time: float
var _aggro_volume_db: float
var _aggro_cued := false


func _setup_body(library: StringName, clips: Array[StringName]) -> void:
	if DisplayServer.get_name() != "headless":
		_warning = LandingWarning.new()
		add_child(_warning)
	_library = library
	_clips = clips
	collision_layer = ENEMY_LAYER
	collision_mask = WORLD_LAYER | ENEMY_LAYER
	if blocks_movement():
		# Player sweeps already test layer 2. Small enemies stay on layer 3 alone.
		collision_layer |= Player.PLAYER_LAYER
		collision_mask |= Player.PLAYER_LAYER
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = height
	$CollisionShape3D.shape = shape
	$CollisionShape3D.position = Vector3(0, height / 2.0, 0)
	$HealthBar.position = Vector3(0, height + bar_gap, 0)
	$HealthBar.bar_width = bar_width
	poise = max_poise
	health = max_health
	$HealthBar.set_health(health, max_health, false)
	if not multiplayer.is_server():
		# Moved every rendered frame from the server's updates.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_interpolator.delay_ticks = SYNC_DELAY_TICKS


func _process(delta: float) -> void:
	if is_dead:
		return
	if _flash_peak > 0.0:
		var strength := smoothstep(0.0, hit_flash_duration, _flash_remaining)
		_flash_remaining = maxf(0.0, _flash_remaining - delta)
		_set_hit_flash(_flash_peak * strength)
		if strength == 0.0:
			_flash_peak = 0.0
	if not multiplayer.is_server() and _interpolator.sample(delta):
		position = _interpolator.position
		rotation.y = _interpolator.yaw
		var shown: Array = _interpolator.extra
		_animation.speed_scale = shown[1]
		poise = shown[2] * max_poise
		var clip: int = shown[0]
		if clip >= 0 and clip < _clips.size():
			_follow_clip(_clips[clip], shown[3])
	if _voice:
		_update_aggro_voice()
	if max_poise > 0.0 and DisplayServer.get_name() != "headless":
		$HealthBar.set_debug_poise(poise / max_poise if EnemyDebug.enabled else -1.0)
		_show_stagger(EnemyDebug.enabled and poise <= 0.0)


func _setup_aggro_voice(clip: StringName, samples: Array[AudioStream], gain_db: float, cue := 0.0) -> void:
	_aggro_clip = _clip(clip)
	_aggro_time = cue
	_aggro_volume_db = gain_db
	_voice = AudioStreamPlayer3D.new()
	_voice.name = &"Voice"
	_voice.position.y = height * 0.85
	_voice.unit_size = 32.0
	_voice.max_db = 0.0
	add_child(_voice)
	_aggro_takes = AudioStreamRandomizer.new()
	_aggro_takes.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for sample in samples:
		_aggro_takes.add_stream(-1, sample)


func _update_aggro_voice() -> void:
	if _animation.current_animation != _aggro_clip:
		_aggro_cued = false
		return
	var elapsed := _animation.current_animation_position - _aggro_time
	if _aggro_cued or elapsed < 0.0:
		return
	_aggro_cued = true
	# Don't start mid-cry when joining or catching up after the cue.
	if elapsed < 0.3:
		_voice.stream = _aggro_takes
		_voice.volume_db = _aggro_volume_db
		_voice.play()


## Reserve only when the clip can start. Suppressed cries never queue behind
## a pack mate, and the world keeps the cooldown even if the caller dies.
func _try_intro() -> bool:
	if _intro_decided:
		return false
	_intro_decided = true
	var world := get_world_3d()
	var tick := Engine.get_physics_frames()
	if tick < int(world.get_meta(&"enemy_intro_ready_tick", 0)) or _intro_threatened():
		return false
	world.set_meta(&"enemy_intro_ready_tick", tick + ceili(intro_cooldown * Engine.physics_ticks_per_second))
	return true


func _intro_threatened() -> bool:
	if not target or health < max_health:
		return true
	for player: Player in get_tree().get_nodes_in_group(Player.GROUP):
		if player.is_dead:
			continue
		var offset := _flat_to(player)
		var distance := offset.length()
		if distance <= intro_distance:
			return true
		if distance <= aggro_range and player.velocity.dot(-offset.normalized()) >= intro_rush_speed:
			return true
	return false


func _face_during_aggro(delta: float) -> void:
	_stand()
	if target:
		_face(_flat_to(target).normalized(), delta)


func _follow_clip(clip: StringName, phase: float) -> void:
	# Two quarter turns can follow each other with no idle snapshot
	# between them. Also restart if we missed the change between actions.
	var changed := _animation.assigned_animation != _clip(clip)
	if changed or (not _animation.is_playing() and phase < 0.5):
		_start_clip(clip, BLEND_ACTION)
		_animation.seek(phase, true)
	elif _animation.is_playing():
		var error := absf(phase - _animation.current_animation_position)
		if _animation.get_animation(_clip(clip)).loop_mode != Animation.LOOP_NONE:
			error = minf(error, _animation.current_animation_length - error)
		if error > 0.35:
			_animation.seek(phase, true)


func _unhandled_input(event: InputEvent) -> void:
	EnemyDebug.handle_input(event, get_viewport())


func _show_stagger(active: bool) -> void:
	if active == _showing_stagger:
		return
	_showing_stagger = active
	var overlay := EnemyDebug.stagger_overlay() if active else null
	for mesh: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = overlay


## Only accepted hits arrive here. Multiple hits in one tick can break once.
func damage_poise(amount: float, impulse: float, kind: Player.Impact) -> void:
	if not multiplayer.is_server() or is_dead or max_poise <= 0.0 or amount <= 0.0:
		return
	if _stagger_left > 0.0 or _immunity_left > 0.0:
		return
	var floor_value := 0.0 if _can_break_poise(kind) else minf(poise, 1.0)
	poise = maxf(floor_value, poise - amount)
	_regen_left = poise_regen_delay
	_sync_left = 0.0
	if poise == 0.0:
		_stagger_left = stagger_duration
		_in_reach_time = 0.0
		_on_poise_broken(impulse >= heavy_impulse)


## Called by server AI before choosing an action. A break owns movement
## until recovery, then refills the meter and protects the next response.
func _process_poise(delta: float) -> bool:
	if max_poise <= 0.0:
		return false
	if _stagger_left > 0.0:
		_stagger_left -= delta
		if _stagger_left <= 0.000001:
			_stagger_left = 0.0
			poise = max_poise
			_regen_left = 0.0
			_immunity_left = stagger_immunity
			_sync_left = 0.0
			_on_stagger_finished()
		_stand()
		return true
	if _immunity_left > 0.0:
		_immunity_left = 0.0 if _immunity_left <= delta + 0.000001 else _immunity_left - delta
	elif _regen_left > 0.0:
		_regen_left = 0.0 if _regen_left <= delta + 0.000001 else _regen_left - delta
	elif poise < max_poise:
		poise = minf(max_poise, poise + poise_regen_rate * delta)
	return false


func _can_break_poise(_kind: Player.Impact) -> bool:
	return true


func _on_poise_broken(_heavy: bool) -> void:
	pass


func _on_stagger_finished() -> void:
	pass


## Body radius and height (m), for AttackTargeting.
func get_radius() -> float:
	return radius


func get_height() -> float:
	return height


func blocks_movement() -> bool:
	return false


## Signed hand direction, or zero for an outward overhand countdown.
func _update_swipe_warning(across: float, remaining: float, duration: float) -> void:
	if _warning:
		_warning.show_swipe(global_position, global_rotation.y, attack_radius, attack_arc, across, remaining, duration)
	if Network.is_online():
		var refresh := remaining <= _refresh_at
		if refresh or _swipe_viewers.is_empty():
			_refresh_at = remaining - SWIPE_REFRESH
		for peer in _audience():
			var first := peer not in _swipe_viewers
			if first or refresh:
				_rpc_swipe.rpc_id(peer, global_position, global_rotation.y, attack_radius,
						attack_arc, across, remaining, duration)
			if first:
				_swipe_viewers.append(peer)


@rpc("authority", "call_remote", "reliable")
func _rpc_swipe(at: Vector3, yaw: float, reach: float, arc: float, across: float, remaining: float, duration: float) -> void:
	if _warning and not is_dead:
		_warning.show_swipe(at, yaw, reach, arc, across, remaining, duration)


func _end_swipe_warning() -> void:
	if _warning:
		_warning.cancel()
	if multiplayer.is_server() and not _swipe_viewers.is_empty():
		for peer in _audience():
			if peer in _swipe_viewers:
				_rpc_clear_swipe.rpc_id(peer)
	_swipe_viewers.clear()
	_refresh_at = 0.0


@rpc("authority", "call_remote", "reliable")
func _rpc_clear_swipe() -> void:
	if _warning:
		_warning.cancel()


## The players its attack reaches now: within attack_radius (to their body's
## edge) and inside the attack_arc cone ahead.
func players_in_reach(reach := -1.0, arc := -1.0) -> Array[Node3D]:
	if reach < 0:
		reach = attack_radius
	if arc < 0:
		arc = attack_arc
	var result: Array[Node3D] = []
	for player: Player in get_tree().get_nodes_in_group(Player.GROUP):
		if not player.is_dead and not player.is_roll_invulnerable() and _in_reach(player, reach, arc):
			result.append(player)
	return result


## Local swing vectors follow the hand across the hit frame. Area hits radiate
## from the actual impact point, independently for each affected player.
func _strike(attack: EnemyAttack, local_swing := Vector3.ZERO, reach := -1.0, arc := -1.0) -> void:
	if not multiplayer.is_server() or is_dead:
		return
	var victims := players_in_reach(reach, arc)
	if victims.is_empty():
		return
	var sound := attack.hit_sound
	if attack.alternate_hit_sound:
		if _last_contact == sound:
			sound = attack.alternate_hit_sound
		_last_contact = sound
	for player in victims:
		var blow := global_basis * local_swing
		if blow.is_zero_approx():
			blow = _flat_to(player)
			if blow.is_zero_approx():
				blow = -global_basis.z
		player.take_damage(attack.roll_damage(), blow.normalized(), sound, attack.heavy_reaction)


## Keep a target to the leash. Only reacquire when it leaves or disconnects.
func _update_target() -> void:
	if is_instance_valid(target) and target.is_inside_tree() and not target.is_dead and _flat_to(target).length() <= leash_range:
		return
	target = null
	_in_reach_time = 0.0
	_repath_left = 0.0
	var best_distance := aggro_range
	for player: Player in get_tree().get_nodes_in_group(Player.GROUP):
		if player.is_dead:
			continue
		var distance := _flat_to(player).length()
		if distance <= best_distance:
			best_distance = distance
			target = player
	_target_changed()


func _target_changed() -> void:
	pass


## Which way (horizontal, normalised) to go now to reach `node`: along the
## path over the navigation mesh, planned again every REPATH_TIME; straight
## at it when there is no usable path.
func _way_to(node: Node3D, delta: float) -> Vector3:
	var straight := _flat_to(node).normalized()
	var map := _agent.get_navigation_map()
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return straight
	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath_left = REPATH_TIME
		_agent.target_position = node.global_position
	if _agent.is_navigation_finished():
		return straight
	var way := _agent.get_next_path_position() - global_position
	way.y = 0.0
	return way.normalized() if way.length_squared() > 0.0004 else straight


## Moves along `direction` (horizontal, normalised) at `speed`, turning to it.
func _go(direction: Vector3, speed: float, delta: float) -> void:
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	_fall(delta)
	move_and_slide()
	_face(direction, delta)


## Stands still (still falling if in the air).
func _stand() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_fall(get_physics_process_delta_time())
	move_and_slide()


func _fall(delta: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * delta


## Turns towards `direction` (horizontal, normalised) at turn_speed.
func _face(direction: Vector3, delta: float) -> void:
	if direction.length_squared() < 0.0001:
		return
	rotation.y = rotate_toward(rotation.y, atan2(-direction.x, -direction.z), turn_speed * delta)


## Whether `player`'s body is within `reach` (m) of the centre and inside the
## `arc` (degrees) cone ahead.
func _in_reach(player: Node3D, reach: float, arc: float) -> bool:
	var to := _flat_to(player)
	var distance := to.length()
	if distance - PLAYER_RADIUS > reach:
		return false
	if distance <= PLAYER_RADIUS or arc >= 360.0:
		return true
	var forward := -global_basis.z
	forward.y = 0.0
	var widen := asin(clampf(PLAYER_RADIUS / distance, 0.0, 1.0))
	return forward.angle_to(to) <= deg_to_rad(arc) / 2.0 + widen


## Horizontal offset from the enemy to `node`.
func _flat_to(node: Node3D) -> Vector3:
	var to := node.global_position - global_position
	to.y = 0.0
	return to

#region Animation and sync

func _clip(clip: StringName) -> StringName:
	return StringName("%s/%s" % [_library, clip])


## A clip's own ground speed on this body (m/s), from its "root_velocity".
func _clip_speed(clip: StringName) -> float:
	var root_velocity: Vector3 = _animation.get_animation(_clip(clip)).get_meta(&"root_velocity", Vector3.ZERO)
	return maxf(root_velocity.length() * _skeleton.motion_scale * $Body.scale.x, 0.01)


## Plays `clip`, cross-fading over `blend` seconds. Clients follow with the
## next update, sent right away.
func _play(clip: StringName, blend: float) -> void:
	_start_clip(clip, blend)
	_sync_left = 0.0


func _start_clip(clip: StringName, blend: float) -> void:
	_animation.play(_clip(clip), blend)


## Server: sends position, facing, clip and its playback speed to the clients
## of the players in the arena, SYNC_RATE times a second (and right after a
## clip changes).
func _send_state(delta: float) -> void:
	if not Network.is_online():
		return
	_sync_left -= delta
	if _sync_left > 0.0:
		return
	_sync_left = 1.0 / SYNC_RATE
	var clip := _clips.find(StringName(String(_animation.current_animation).get_slice("/", 1)))
	var tick := Engine.get_physics_frames()
	var fraction := poise / max_poise if max_poise > 0.0 else 0.0
	for peer in _audience():
		_rpc_state.rpc_id(peer, tick, position, rotation.y, clip, _animation.speed_scale, fraction, _animation.current_animation_position)


## The server's state at its physics tick `tick`; shown SYNC_DELAY_TICKS
## later (see _process()). Phase is in clip seconds for mid-action joins.
@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(tick: int, at: Vector3, yaw: float, clip: int, speed_scale: float, fraction: float, phase: float) -> void:
	_interpolator.push(tick, at, yaw, false, false, 0, 0, false, false, [clip, speed_scale, fraction, phase])

#endregion


## Server: one visual event per hit. Send direction in the body's frame so
## the wound follows the interpolated facing. Sweep is zero for a blunt hit.
## `kind`: the Player.Impact that landed (-1: unknown), for the hit sound.
func _wound(away: Vector3, level: float, heavy: bool, sweep := 0, kind := -1) -> void:
	_present_wound(away, level, heavy, sweep, kind)
	if Network.is_online():
		var local_away := global_basis.inverse() * away
		for peer in _audience():
			_rpc_wound.rpc_id(peer, local_away, level, heavy, sweep, kind)


# Unlike a movement snapshot, a later update can't replace a missed wound.
@rpc("authority", "call_remote", "reliable")
func _rpc_wound(local_away: Vector3, level: float, heavy: bool, sweep: int, kind: int) -> void:
	_present_wound(global_basis * local_away, level, heavy, sweep, kind)


func _present_wound(away: Vector3, level: float, heavy: bool, sweep: int, kind: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not is_dead and hit_flash_intensity > 0.0:
		# Simultaneous hits share one pulse, capped at the heavier hit.
		_flash_peak = maxf(_flash_peak, hit_flash_intensity * (1.3 if heavy else 1.0))
		_flash_remaining = hit_flash_duration
	_last_wound = level
	_show_wound(away, level, heavy, sweep, kind)


## One voice per wound so simultaneous attackers don't cut each other off.
## Called only from the rendered wound path, including lethal hits.
func _play_impact(sound: AudioStream, level: float) -> void:
	_play_one_shot(sound, Vector3.UP * level, impact_volume_db)


func _play_one_shot(sound: AudioStream, at: Vector3, gain_db: float) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = sound
	voice.position = at
	voice.unit_size = 32.0  # Match the Warrior's swing at the camera distance.
	voice.max_db = 0.0
	voice.volume_db = gain_db
	voice.finished.connect(voice.queue_free)
	add_child(voice)
	voice.play()


func _set_hit_flash(_strength: float) -> void:
	pass


func _show_wound(_away: Vector3, _level: float, _heavy: bool, _sweep: int, _kind := -1) -> void:
	pass


func _die() -> void:
	if is_dead:
		return
	if _flash_peak > 0.0:
		_set_hit_flash(0.0)
		_flash_remaining = 0.0
		_flash_peak = 0.0
	is_dead = true
	_show_stagger(false)
	remove_from_group(AttackTargeting.ENEMY_GROUP)
	died.emit()
	$CollisionShape3D.set_deferred(&"disabled", true)
	$HealthBar.hide()
	if DisplayServer.get_name() != "headless":
		_play_impact(_kill_sound, _last_wound if _last_wound > 0.0 else height * 0.55)
	_play_death()


func _play_death() -> void:
	_animation.pause()
	_dissolve_death(height)


## The particle box is local to the enemy, in metres. Leave time for both
## the ash and any remaining death animation before removing the body.
func _dissolve_death(body_height: float, centre := Vector3.ZERO, spread := Vector2(0.25, 0.25)) -> void:
	if DisplayServer.get_name() != "headless":
		if not _dissolve_sound:
			_dissolve_sound = DISSOLVE_SOUNDS.pick_random()
		_play_one_shot(_dissolve_sound, Vector3.UP * height * 0.5, dissolve_volume_db)
		var dissolve := BodyDissolve.new()
		dissolve.ashen = true
		dissolve.position = centre
		dissolve.emission_extents = spread
		add_child(dissolve)
		dissolve.run($Body, body_height)
	if multiplayer.is_server() or not spawned:
		var lifetime := DEATH_TIME
		if _animation.is_playing():
			lifetime = maxf(lifetime, _animation.current_animation_length - _animation.current_animation_position)
		get_tree().create_timer(lifetime).timeout.connect(queue_free)


## Server: the peers to send updates to: the clients of the players in the
## arena (for a spawned enemy, those that have it by now; see `hears`).
func _audience() -> PackedInt32Array:
	var peers := PackedInt32Array()
	for player: Player in get_tree().get_nodes_in_group(Player.GROUP):
		var peer := player.get_peer_id()
		if peer != multiplayer.get_unique_id() and (not hears.is_valid() or hears.call(peer)):
			peers.append(peer)
	return peers


## Server: shows the new health on the clients of the players in the arena.
func _send_health() -> void:
	if not Network.is_online() or not multiplayer.is_server():
		return
	for peer in _audience():
		_rpc_set_health.rpc_id(peer, health)


@rpc("authority", "call_remote", "reliable")
func _rpc_set_health(value: float) -> void:
	health = value


## Server: shows a joining peer the health it has by now.
func send_health_to(peer: int) -> void:
	_rpc_restore_health.rpc_id(peer, health)


@rpc("authority", "call_remote", "reliable")
func _rpc_restore_health(value: float) -> void:
	restore_health(value)


## Client: takes over the health it already had when this client joined: no
## damage trail or flash on the bar.
func restore_health(value: float) -> void:
	health = value
	$HealthBar.set_health(health, max_health, false)
