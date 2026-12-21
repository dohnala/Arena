class_name Ravager
extends EnemyBody
## Confirmed wounds pair stone chips and sparks with steel clashes at the same hit height.
## A delayed pain voice follows the same severity without changing the combat state.
## All hits wear down poise. A grounded Charge or Slam breaks it and cancels
## the current action. The shared recovery clock drives the whole stagger clip.
## Announce the opening once per viewer from the displayed poise transition.
## Only roar on safe first contact. A rush or damage cuts straight to pursuit.
## Breaths and growls share that voice during idle and pursuit. Rendered run
## contacts trigger quiet stone steps and optional delayed armour movement.
## Swipe effort and air movement follow the rendered clip even on a miss.
## The server sends layered contact separately through the Warrior blood event.
## Cataclysm follows the jump clip in flight. Its ground impact shares the
## confirmed fracture cue, independent of how many Warriors the slam hits.
## A blocking temple guardian. The server chooses a starting hand and
## two or three swipes with equal odds. Overlap the returning step with the next swipe's
## opening stance. Every swing and recovery uses swipe_speed.
## Face the target before each swipe, then hold through recovery. EnemyBody sends the fixed
## sector immediately so remote countdowns avoid the animation interpolation delay.
## The opening jump delay starts after the roar so pursuit begins on foot.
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
## Each viewer alternates complete Fallen Beast and Shattered Obsidian deaths
## across Ravagers. The cry, collapse and shared whoosh use the same index.

enum State { IDLE, RUN, TURN, SWIPE, JUMP, DEAD, ALIGN, ROAR, STAGGER }
const LIGHT_IMPACT := preload("res://assets/audio/warrior/ravager_light.wav")
const HEAVY_IMPACT := preload("res://assets/audio/warrior/ravager_heavy.wav")

const CLIPS: Array[StringName] = [
	&"idle", &"run", &"turn_left_90", &"turn_right_90",
	&"attack_swipe_left", &"attack_swipe_right", &"attack_jump", &"die", &"roar",
	&"stagger",
]
const TAKEOFF := 0.4 # Clip seconds, after the crouch.
## Wound sweep values ±1 are horizontal, 0 is a blunt hit.
const DOWNSTROKE := 2
## Start as the lunging foot steps back. The next clip holds its stance
## for nine frames, giving the foot time to settle before the new step.
const SWIPE_BLEND_START := 62.0 / 30.0
const STANCE_BLEND := 9.0 / 30.0

@export_group("Voice")
## Gain for the two Ancient Predator roars (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var roar_volume_db := 0.0
## Playback multiplier for the 5.4 s Mixamo roar.
@export_range(0.5, 3.0, 0.05) var roar_speed := 2.0
## Clip seconds when the raised head thrusts forward.
@export_range(0.0, 5.0, 0.05, "suffix:s") var roar_cue := 1.5
## Idle breath gain relative to the aggro roar (dB).
@export_range(-40.0, 0.0, 0.5, "suffix:dB") var breath_gain_db := -14.0
## Warning growl gain relative to the aggro roar (dB).
@export_range(-40.0, 0.0, 0.5, "suffix:dB") var growl_gain_db := -8.0
## Seconds between idle breath starts, minimum and maximum.
@export var breath_interval := Vector2(3.0, 5.0)
## Seconds between idle growl starts, minimum and maximum.
@export var growl_interval := Vector2(8.0, 15.0)
## Running breath gain relative to the roar (dB).
@export_range(-40.0, 0.0, 0.5, "suffix:dB") var run_breath_gain_db := -11.0
## Seconds of running between breaths and between warning growls.
@export var run_breath_interval := Vector2(2.0, 3.5)
@export var run_growl_interval := Vector2(4.0, 8.0)
var _breaths: AudioStreamRandomizer
var _growls: AudioStreamRandomizer
var _breath_left := 0.0
var _growl_left := 0.0
var _voice_clip: StringName
var _run_voice_left := Vector2.ZERO
var _engaged := false
var _roar_pending := false

@export_group("Pain")
const LIGHT_PAIN := preload("res://assets/audio/ravager/pain_l3.wav")
const HEAVY_PAIN: Array[AudioStream] = [
	preload("res://assets/audio/ravager/pain_h1.wav"),
	preload("res://assets/audio/ravager/pain_h2.wav"),
]
## Chance of a huff on light contact. Heavy wounds always get a voice.
@export_range(0, 100, 1, "suffix:%") var light_pain_chance := 50
## Delay from the steel clash to the vocal reaction (s).
@export_range(0.0, 0.25, 0.005, "suffix:s") var pain_delay := 0.065
## Pitch varies between 1/x and x for each reaction.
@export_range(1.0, 1.2, 0.005) var pain_pitch_variation := 1.025
## Gain on the approved light and heavy mixes (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var pain_volume_db := 0.0
var _pain: AudioStreamPlayer3D
var _next_heavy_pain := 0

@export_group("Death sounds")
## Gain for the final bellow (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var death_cry_db := 0.0
## Gain for armour movement, body impacts and crumbling stone (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var death_fall_db := 0.0
const DEATH_CRIES: Array[AudioStream] = [
	preload("res://assets/audio/ravager/death_fallen_cry.wav"),
	preload("res://assets/audio/ravager/death_shattered_cry.wav"),
]
const DEATH_FALLS: Array[AudioStream] = [
	preload("res://assets/audio/ravager/death_fallen_fall.wav"),
	preload("res://assets/audio/ravager/death_shattered_fall.wav"),
]
## The first armour shift starts at 705 ms. The two floor contacts follow
## at 2.0 and 2.27 s, and the rubble continues through the dissolve.
const CRY_AT := 0.070
const FALL_AT := 0.705
static var _last_death_take := -1
var _death_take := -1
var _death_time := 0.0

@export_group("Footsteps")
## Toe contacts in clip seconds. The 26-frame run loop plays at ground speed.
@export var run_step_times := PackedFloat32Array([10.0 / 30.0, 23.0 / 30.0])
## F1 is 9 dB louder than the Husk sample before gain.
@export_range(-60.0, 0.0, 0.5, "suffix:dB") var run_step_volume_db := -25.0
## Random pitch between 1/x and x per footfall.
@export_range(1.0, 1.2, 0.005) var step_pitch_variation := 1.025
## M1 gain and chance per planted foot.
@export_range(-60.0, 0.0, 0.5, "suffix:dB") var armour_volume_db := -32.0
@export_range(0, 100, 1, "suffix:%") var armour_chance := 60
## Plate movement follows contact by this many seconds.
@export var armour_delay := Vector2(0.035, 0.080)
var _step: AudioStreamPlayer3D
var _armour: AudioStreamPlayer3D
var _run_phase := -1.0
var _armour_left := -1.0

@export_group("Swipe sounds")
## Gain for E1 and E2 (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var swipe_effort_db := -5.0
## Gain for the S4 air sweep (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var swipe_swing_db := -3.0
## Real seconds from the voice peak to contact.
@export_range(0.0, 0.4, 0.005, "suffix:s") var swipe_effort_lead := 0.15
const EFFORTS: Array[AudioStream] = [
	preload("res://assets/audio/ravager/effort_e1.wav"),
	preload("res://assets/audio/ravager/effort_e2.wav"),
]
## Centre of the loudest 10 ms in each recording, in seconds.
const EFFORT_PEAKS := [0.101, 0.226]
const SWING_PEAK := 0.108
var _swing: AudioStreamPlayer3D
var _effort_index := -1
var _effort_at := -1.0
var _swing_at := -1.0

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
## Seconds after the opening roar or a direct retarget before any jump, including finishers.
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
@export_group("Jump sounds")
## Gain for the bellow, push-off and rushing air (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var jump_flight_db := 0.0
## Gain for the ground slam, fractures and stone debris (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var jump_landing_db := 0.0
var _jump_flight: AudioStreamPlayer3D
var _jump_ground: AudioStreamPlayer3D
var _jump_audio_pending := false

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
var _was_staggered := false
var _underfoot: Array[Player] = []
var _cuts: MoltenCuts


func _ready() -> void:
	_setup_body(&"ravager", CLIPS)
	if DisplayServer.get_name() != "headless":
		_setup_aggro_voice(&"roar", [
			preload("res://assets/audio/ravager/roar_a1.wav"),
			preload("res://assets/audio/ravager/roar_a2.wav"),
		], roar_volume_db, roar_cue)
		_breaths = _idle_pool([
			preload("res://assets/audio/ravager/breath_b2.wav"),
			preload("res://assets/audio/ravager/breath_b3.wav"),
			preload("res://assets/audio/ravager/breath_b4.wav"),
		])
		_growls = _idle_pool([
			preload("res://assets/audio/ravager/growl_g1.wav"),
			preload("res://assets/audio/ravager/growl_g2.wav"),
		])
		_pain = _movement_player(&"Pain", LIGHT_PAIN, height * 0.85)
		_step = _movement_player(&"StoneStep", preload("res://assets/audio/ravager/step_f1.wav"), 0.1)
		_armour = _movement_player(&"Armour", preload("res://assets/audio/ravager/armour_m1.wav"), height * 0.6)
		_swing = _movement_player(&"SwipeAir", preload("res://assets/audio/ravager/swing_s4.wav"), height * 0.6)
		_jump_flight = _movement_player(&"JumpFlight", preload("res://assets/audio/ravager/jump_flight.wav"), height * 0.6)
		_jump_ground = _movement_player(&"JumpGround", preload("res://assets/audio/ravager/jump_landing.wav"), 0.0)
		_jump_ground.top_level = true
		_setup_fissures()
		_landing = RavagerLanding.new()
		add_child(_landing)
	_run_clip_speed = _clip_speed(&"run")
	_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_animation.animation_finished.connect(_finished)
	_play(&"idle", 0.0)


func _idle_pool(samples: Array[AudioStream]) -> AudioStreamRandomizer:
	var pool := AudioStreamRandomizer.new()
	pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for sample in samples:
		pool.add_stream(-1, sample)
	return pool


func _movement_player(label: StringName, sample: AudioStream, elevation: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = label
	player.stream = sample
	player.unit_size = 32.0
	player.max_db = 0.0
	player.position.y = elevation
	add_child(player)
	return player


func _update_run_steps(delta: float) -> void:
	if _armour_left >= 0.0:
		_armour_left -= delta
		if _armour_left < 0.0:
			_armour.volume_db = armour_volume_db + randf_range(-0.6, 0.6)
			_armour.play()
	var phase := _animation.current_animation_position
	var previous := _run_phase
	_run_phase = phase
	if previous < 0.0:
		return
	var length := _animation.current_animation_length
	var elapsed := fposmod(phase - previous, length)
	# Ignore seeks during network catch-up, including backwards corrections.
	if elapsed <= 0.0 or elapsed >= 0.25:
		return
	for contact in run_step_times:
		if fposmod(phase - contact, length) < elapsed:
			_step.pitch_scale = randf_range(1.0 / step_pitch_variation, step_pitch_variation)
			_step.volume_db = run_step_volume_db + randf_range(-0.6, 0.6)
			_step.play()
			if randi_range(1, 100) <= armour_chance:
				_armour_left = randf_range(armour_delay.x, armour_delay.y)
			return


func _process(delta: float) -> void:
	super(delta)
	if not _voice or is_dead:
		return
	var staggered := max_poise > 0.0 and poise <= 0.0
	if staggered and not _was_staggered:
		get_tree().call_group(&"combat_text", &"show_stagger", self)
	_was_staggered = staggered
	var clip := _animation.current_animation
	if _jump_audio_pending:
		_jump_audio_pending = false
		_start_jump_audio()
	if _effort_at >= 0.0 or _swing_at >= 0.0:
		_update_swipe_audio()
	var running := clip == &"ravager/run"
	if running:
		_update_run_steps(delta)
	else:
		_run_phase = -1.0
		_armour_left = -1.0
	if not running and clip != &"ravager/idle":
		if not _voice_clip.is_empty() and (_voice.stream == _breaths or _voice.stream == _growls):
			_voice.stop()
		_voice_clip = &""
		return
	var breaths := run_breath_interval if running else breath_interval
	var growls := run_growl_interval if running else growl_interval
	if _voice_clip != clip:
		_voice_clip = clip
		_breath_left = randf_range(breaths.x, breaths.y)
		_growl_left = randf_range(growls.x, growls.y)
		# Short pursuits separated by swipes still build up to a growl.
		if running and _run_voice_left != Vector2.ZERO:
			_breath_left = _run_voice_left.x
			_growl_left = _run_voice_left.y
	_breath_left -= delta
	_growl_left -= delta
	_update_movement_voice(breaths, growls, running)
	if running:
		_run_voice_left = Vector2(_breath_left, _growl_left)


func _update_movement_voice(breaths: Vector2, growls: Vector2, running: bool) -> void:
	# A due cue waits for the current one to finish. Growls win ties.
	if _voice.playing or _pain.playing:
		return
	if _growl_left <= 0.0:
		_growl_left = randf_range(growls.x, growls.y)
		_voice.stream = _growls
		_voice.volume_db = roar_volume_db + growl_gain_db
	elif _breath_left <= 0.0:
		_breath_left = randf_range(breaths.x, breaths.y)
		_voice.stream = _breaths
		_voice.volume_db = roar_volume_db + (run_breath_gain_db if running else breath_gain_db)
	else:
		return
	_voice.play()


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
	if not is_dead and (heavy or randi_range(1, 100) <= light_pain_chance):
		get_tree().create_timer(pain_delay).timeout.connect(_play_pain.bind(heavy))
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


func _play_pain(heavy: bool) -> void:
	# Health can reach zero while this cue waits behind the impact.
	if is_dead or (not heavy and _pain.playing and _pain.stream != LIGHT_PAIN):
		return
	if _voice.stream == _breaths or _voice.stream == _growls:
		_voice.stop()
	if heavy:
		_pain.stream = HEAVY_PAIN[_next_heavy_pain]
		_next_heavy_pain = 1 - _next_heavy_pain
	else:
		_pain.stream = LIGHT_PAIN
	_pain.pitch_scale = randf_range(1.0 / pain_pitch_variation, pain_pitch_variation)
	_pain.volume_db = pain_volume_db
	_pain.play()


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
		_show_landing(_pending_landing)
		_pending_landing = Vector3.INF


## Wait for the client's initial animation seek. Join an active flight at
## its real elapsed time, without replaying takeoff during recovery.
func _start_jump_audio() -> void:
	var phase := _animation.current_animation_position
	var anim := _animation.get_animation(_clip(jump.clips[0]))
	var apex: float = anim.get_meta(&"apex")
	if phase >= float(anim.get_meta(&"hit_time")):
		return
	var elapsed := minf(phase, apex) + maxf(0.0, phase - apex) / descent_speed
	_jump_flight.volume_db = jump_flight_db
	_jump_flight.play(elapsed)


func _show_landing(at: Vector3) -> void:
	_landing.burst(at, fracture_radius, landing_rocks)
	_jump_ground.global_position = at
	_jump_ground.volume_db = jump_landing_db
	_jump_ground.play()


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
		if _death_take >= 0:
			_update_death_sounds(_animation.current_animation_position)
		if not _dissolving and _animation.current_animation_position >= _action.length * 0.5:
			_dissolving = true
			_dissolve_death(1.2, Vector3(0, 0, 2.1), Vector2(1.65, 1.5))
		return
	if not multiplayer.is_server():
		return
	_combo_left = maxf(0.0, _combo_left - delta)
	_jump_left = maxf(0.0, _jump_left - delta)
	if _process_poise(delta):
		_send_state(delta)
		return
	_update_target()
	match state:
		State.ROAR:
			if _intro_threatened():
				_jump_left = maxf(_jump_left, jump_aggro_delay)
				_idle()
				_pursue(delta)
			else:
				_face_during_aggro(delta)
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


func _can_break_poise(kind: Player.Impact) -> bool:
	return not _airborne and kind in [Player.Impact.CHARGE, Player.Impact.SLAM]


func _on_poise_broken(_heavy: bool) -> void:
	if state == State.SWIPE or state == State.ALIGN:
		_end_swipe_warning()
		_finish_combo()
	elif state == State.JUMP:
		_end_warning()
		_jump_left = maxf(_jump_left, jump.cooldown)
		_finish_combo()
	elif state == State.ROAR:
		_jump_left = maxf(_jump_left, jump_aggro_delay)
	_roar_pending = false
	_remaining = 0
	_finisher = false
	var duration := _animation.get_animation(_clip(&"stagger")).length
	_begin(State.STAGGER, &"stagger", duration / stagger_duration)


func _on_stagger_finished() -> void:
	_repath_left = 0.0
	_idle()


func _target_changed() -> void:
	if not target:
		_engaged = false
		_roar_pending = false
		return
	# Reacquiring a player must never shorten an existing jump cooldown.
	_jump_left = maxf(_jump_left, jump_aggro_delay)
	# Switching directly to another Warrior continues the same encounter.
	if _engaged:
		return
	_engaged = true
	# Finish committed movement before planting for a new encounter.
	_roar_pending = state != State.ROAR


func _pursue(delta: float) -> void:
	if _roar_pending and target:
		_roar_pending = false
		if _try_intro():
			_begin(State.ROAR, &"roar", roar_speed)
			_face_during_aggro(delta)
			return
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
	if clip == &"stagger" and _voice:
		# The breaking hit already plays its heavy impact and pain voice.
		_voice.stop()
		_swing.stop()
		_jump_flight.stop()
	_jump_audio_pending = clip == jump.clips[0] and _jump_flight != null
	_effort_at = -1.0
	_swing_at = -1.0
	if _swing and clip in swipe.clips:
		if _effort_index < 0:
			_effort_index = randi_range(0, 1)
		var hit: float = _animation.get_animation(_clip(clip)).get_meta(&"hit_time")
		var speed := _animation.speed_scale
		_effort_at = hit - (swipe_effort_lead + EFFORT_PEAKS[_effort_index]) * speed
		_swing_at = hit - SWING_PEAK * speed
	if clip in swipe.clips and _animation.assigned_animation.get_slice("/", 1) in swipe.clips:
		blend = STANCE_BLEND
	super(clip, blend)


## Consume each cue once, even if a client seeks backwards. Skip stale cues on a late join.
func _update_swipe_audio() -> void:
	var time := _animation.current_animation_position
	if _effort_at >= 0.0 and time >= _effort_at:
		if time - _effort_at < 0.25:
			_voice.stream = EFFORTS[_effort_index]
			_voice.volume_db = swipe_effort_db
			_voice.play()
			_effort_index = 1 - _effort_index
		_effort_at = -1.0
	if _swing_at >= 0.0 and time >= _swing_at:
		if time - _swing_at < 0.25:
			_swing.volume_db = swipe_swing_db
			_swing.play()
		_swing_at = -1.0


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
			_show_landing(global_position)
	if multiplayer.is_server() and Network.is_online():
		for peer in _audience():
			if peer in _warned_peers:
				_rpc_warning.rpc_id(peer, global_position, jump_radius, 0.0, 0.0, landed)
	_warned_peers.clear()


func _finished(_clip_name: StringName) -> void:
	if is_dead or not multiplayer.is_server() or state == State.STAGGER:
		return
	match state:
		State.ROAR:
			if target:
				_jump_left = maxf(_jump_left, jump_aggro_delay)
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
	if _voice:
		_voice.stop()
		_pain.stop()
		_swing.stop()
		_jump_flight.stop()
		_death_take = randi_range(0, 1) if _last_death_take < 0 else 1 - _last_death_take
		_last_death_take = _death_take
		_dissolve_sound = DISSOLVE_SOUNDS[_death_take]
	_end_swipe_warning()
	_end_warning()
	_begin(State.DEAD, &"die", 1.0)


func _update_death_sounds(time: float) -> void:
	if _death_time < CRY_AT and time >= CRY_AT:
		_voice.stream = DEATH_CRIES[_death_take]
		_voice.volume_db = death_cry_db
		_voice.play()
	if _death_time < FALL_AT and time >= FALL_AT:
		_play_one_shot(DEATH_FALLS[_death_take], Vector3(0, 0.6, 2.1), death_fall_db)
	_death_time = time
