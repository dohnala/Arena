class_name TempleHusk
extends EnemyBody
## Confirmed wounds pair ichor with wet cuts at the same hit height.
## EnemyBody supplies targeting, navigation, combat geometry, health and wound sync.
## A per-body emission pulse leaves the debug overlay and death dissolve independent.
## Face the target before committing. Keep the cone fixed until impact,
## interruption or death. Overhands count outwards and claws sweep across.
## The selected attack clip determines the direction of the Warrior's blood spray.
## Temple Husk: a small undead temple guardian, about the player's height.
## Small, so it doesn't block the player: the player runs (and charges)
## straight through it. Its own collision keeps it on the level and apart
## from other husks (it is on the ENEMY_LAYER, which players don't collide
## with). At zero health it immediately crumbles using EnemyBody's ash dissolve.
##
## Behaviour (State):
##   IDLE: stands in one of two idles, switching now and then, until a player
##     comes within aggro_range.
##   WALK: walks after the nearest such player (its target).
##   SCREAM: a random time in scream_delay after it notices its target (once
##     it isn't attacking), it stands and screams at it, turning to face it;
##     from then on it is enraged and runs instead of walking, until it gives
##     up the chase.
##   RUN: like WALK, at run_speed.
##   ATTACK: once its target has been within attack_radius for attack_delay
##     (so a player passing through doesn't get swung at after they're gone),
##     it stops, turns to it and attacks with `attacks`: a random one of those
##     off cooldown, a random clip of it, landing at the clip's "hit_time" on
##     every player within attack_radius in front of it. An attack's
##     cooldown starts when it ends (its clip, cut short after the hit, is
##     over, or it is interrupted). Then it goes straight on: chases the
##     target if it is out of reach, attacks again if one is off cooldown,
##     else stands and faces it.
##   STAGGER: a hit during an attack's wind-up (before it lands) interrupts
##     it: the attack is lost (its cooldown starts) and the husk reels
##     back (hit_small) for stagger_time. Only max_interrupts times in a row:
##     then it is unstoppable (hits don't interrupt) until one of its attacks
##     lands (reaches its hit moment, whether or not it connects), which
##     gives the interrupts back. So players can stop it, but not lock it.
##     A heavy hit (heavy_impulse) from the front staggers it harder (hit_big,
##     heavy_stagger_time), also when it isn't attacking or is recovering
##     from an attack that landed; not during an unstoppable wind-up.
## A target that gets further than leash_range is dropped; with no other
## player within aggro_range it calms down (no longer enraged) and idles.
## Debug view (EnemyDebug, F4): tinted yellow in an attack wind-up a hit
## would interrupt, red while unstoppable, blue while staggered.
## The walk and run clips play at the speed it moves, so the feet don't
## slide. It finds its way to its target over the level's navigation mesh
## (a NavigationRegion3D baked with tools/navigation/bake_navigation.gd), so
## walls and props don't stop it; without one (or before the map is ready)
## it heads straight for the target.
##
## The server runs it. Clients get its position, facing and clip SYNC_RATE
## times a second (only the clients of players in the arena, as for health),
## stamped with the server's tick, and show them SYNC_DELAY_TICKS in the
## past, blending evenly between two (SnapshotInterpolator): no surges as
## each update lands.
##
## Model: model/temple_husk.glb (Tripo, from characters/concept_art/
## temple_husk.png; humanoid skeleton, like the warrior's). Animations:
## temple_husk_animations.res (Mixamo zombie clips, built by
## tools/build_husk_library.gd). Faces -Z, like the player. In the "enemies"
## group; stands on its origin.

enum State { IDLE, WALK, SCREAM, RUN, ATTACK, STAGGER }

## The animation library's name in the AnimationPlayer.
const LIBRARY := &"husk"
const LIGHT_IMPACT := preload("res://assets/audio/warrior/husk_light.wav")
const HEAVY_IMPACT := preload("res://assets/audio/warrior/husk_heavy.wav")

## Every clip it plays; clients are told the index.
const CLIPS: Array[StringName] = [
	&"idle_1", &"idle_2", &"walk", &"run", &"scream",
	&"attack_1", &"attack_2", &"attack_3", &"hit_small", &"hit_big",
]
const IDLES: Array[StringName] = [&"idle_1", &"idle_2"]
const WALK := &"walk"
const RUN := &"run"
const SCREAM := &"scream"
## Stagger clips: a light one (an interrupted attack) and a heavy one (a
## heavy hit from the front). Both react to a hit from the front.
const STAGGER := &"hit_small"
const STAGGER_HEAVY := &"hit_big"
## Where each clip starts (clip seconds): the reactions skip their idle
## lead-in and start at the impact (hit_small's recoil starts at 0.28 s,
## hit_big's at 0.45 s), so they react the moment the hit lands.
const CLIP_STARTS := {&"hit_small": 0.28, &"hit_big": 0.45}
## Clips cross-faded in quickly (BLEND_ACTION).
const ACTIONS: Array[StringName] = [&"scream", &"attack_1", &"attack_2", &"attack_3", &"hit_small", &"hit_big"]
## A heavy hit counts as from the front within this angle (degrees) either
## side of where it faces: hit_big only fits those.
const FRONT_ANGLE := 100.0
## How long (s) a spawned husk takes to form once its rift has burned.
const EMERGE_TIME := 1.4

## Radius (m) of the rune circle it rises out of when spawned (SpawnRift;
## its closing rings start 1.6 × further out).
@export_range(0.2, 3.0, 0.05, "suffix:m") var rift_radius := 0.7
@export_group("Husk behaviour")
## Seconds from noticing a player until it screams and starts running: a
## random time in this range.
@export var scream_delay := Vector2(3.0, 6.0)
## Attacks in a row a player's hits can interrupt (during the wind-up) before
## it turns unstoppable until one of its attacks lands.
@export_range(0, 10, 1) var max_interrupts := 2
## Seconds an interrupted attack leaves it reeling (hit_small).
@export_range(0.0, 3.0, 0.05, "suffix:s") var stagger_time := 0.7
## Seconds a heavy hit leaves it reeling (hit_big: thrown back a step, then
## doubled over).
@export_range(0.0, 3.0, 0.05, "suffix:s") var heavy_stagger_time := 1.1
## Walking speed (m/s). The walk clip plays faster or slower to match, so its
## steps keep up with the ground (it walks 0.46 m/s at its own speed).
@export_range(0.1, 5.0, 0.01, "suffix:m/s") var walk_speed := 0.46
## Seconds between switches from one idle to the other (a random time in
## this range).
@export var idle_switch_time := Vector2(8.0, 16.0)
## Its attacks. A random one of those off cooldown is used.
@export var attacks: Array[EnemyAttack] = []
@export_group("Hits")
## Whether hits stagger it: interrupt its attacks (see max_interrupts) and,
## when heavy, throw it back (hit_big). Off: hits never stop it.
@export var stagger := true
@export_group("")
## What it is doing (server).
var state := State.IDLE
## Whether it has screamed and runs instead of walking (server).
var enraged := false

## Seconds left on each attack's cooldown (by index in `attacks`).
var _cooldowns: PackedFloat32Array = []
## The attack being made (index in `attacks`) and its clip, while attacking.
var _attack := -1
var _attack_clip := &""
## Whether the current attack has landed yet.
var _attack_landed := false
## Seconds until it screams (counting from when it noticed its target).
var _scream_left := 0.0
## Interrupts left before it turns unstoppable.
var _interrupts_left := 0
## Seconds of stagger left.
var _stagger_left := 0.0
var _idle := &""
var _idle_left := 0.0
## Walk speed (m/s) on this body. EnemyBody also stores run speed.
var _walk_clip_speed := 1.0
## The debug tint on the model now.
var _shown_tint := EnemyDebug.Tint.NONE
## Sprays ichor out of its wounds; null on a headless server.
var _ichor: IchorSpray
var _skin: BaseMaterial3D = null

## Set by EnemySpawner before entering the tree. A spawned husk rises
## out of a rift (SpawnRift) after `emerge_after` s and forms over
## EMERGE_TIME before it acts. The server counts emerge_after down (a late
## joiner gets what is left); below 0: risen.
var emerge_after := -1.0
## Rising out of its rift: hidden, then forming; it doesn't act or take
## damage, and attacks and targeting ignore it.
var _emerging := false


func _ready() -> void:
	_setup_body(LIBRARY, CLIPS)
	_cooldowns.resize(attacks.size())
	_cooldowns.fill(0.0)
	_interrupts_left = max_interrupts
	if DisplayServer.get_name() != "headless":
		var mesh := $Body.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_skin = mesh.get_active_material(0).duplicate() as BaseMaterial3D
		_skin.emission_enabled = true
		_skin.emission = Color(0.245, 0.045, 0.035)
		_skin.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		_skin.emission_texture = _skin.albedo_texture
		_skin.emission_energy_multiplier = 0.0
		mesh.set_surface_override_material(0, _skin)
		_ichor = IchorSpray.new()
		add_child(_ichor)
	_animation.animation_finished.connect(_on_animation_finished)
	_walk_clip_speed = _clip_speed(WALK)
	_run_clip_speed = _clip_speed(RUN)
	# A random idle, from a random point in it, so a group doesn't move in
	# step.
	_start_idle(IDLES.pick_random())
	_animation.seek(randf() * _animation.current_animation_length, true)
	if spawned and emerge_after >= 0.0:
		_emerge()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or is_dead or _emerging:
		return
	for i in _cooldowns.size():
		_cooldowns[i] = maxf(_cooldowns[i] - delta, 0.0)
	_think(delta)
	_send_state(delta)


func _process(delta: float) -> void:
	if is_dead:
		return
	if _emerging and multiplayer.is_server():
		emerge_after = maxf(emerge_after - delta, 0.0)
	super(delta)
	_show_tint()


func _follow_clip(clip: StringName, _phase: float) -> void:
	if _animation.current_animation != _clip(clip):
		_start_clip(clip, BLEND_IDLE if clip in IDLES else BLEND_ACTION if clip in ACTIONS else BLEND_MOVE)


func _unhandled_input(event: InputEvent) -> void:
	EnemyDebug.handle_input(event, get_viewport())


## Its combat state for the debug view (server; see EnemyDebug.Tint).
func debug_tint() -> EnemyDebug.Tint:
	if state == State.STAGGER:
		return EnemyDebug.Tint.STAGGERED
	if stagger and _interrupts_left <= 0:
		return EnemyDebug.Tint.UNSTOPPABLE
	if is_interruptible():
		return EnemyDebug.Tint.INTERRUPTIBLE
	return EnemyDebug.Tint.NONE


## Tints the model by debug_tint() (the server's, on clients) while the
## debug view is on.
func _show_tint() -> void:
	var tint := EnemyDebug.Tint.NONE
	if EnemyDebug.enabled:
		tint = debug_tint() if multiplayer.is_server() else _synced_tint as EnemyDebug.Tint
	if tint == _shown_tint:
		return
	_shown_tint = tint
	var overlay := EnemyDebug.overlay_for(tint)
	for mesh: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = overlay


## Damage the husk takes (never below 0). `push`: the hit's knockback
## (direction × impulse, kg·m/s): which way it was hit and how hard (see
## heavy_impulse). On the server, every hit sprays ichor from the wound
## (IchorSpray, on every machine), and may stagger it (see STAGGER).
func take_damage(amount: float, push := Vector3.ZERO) -> void:
	if not multiplayer.is_server() or amount <= 0.0 or is_dead or _emerging:
		return
	push.y = 0.0
	var heavy := push.length() >= heavy_impulse
	# Away from the blow; a hit without a direction comes from the front.
	var away := push.normalized() if push.length_squared() > 0.0001 else global_basis.z
	var wound := randf_range(0.45, 0.65) * height
	_wound(away, wound, heavy)
	health -= amount
	if is_dead or not stagger:
		return
	if state == State.ATTACK:
		_try_interrupt(heavy and _from_front(push))
	elif heavy and _from_front(push):
		_stagger(true)


## Whether a hit pushing along `push` came from in front of it (within
## FRONT_ANGLE), i.e. pushes it backwards.
func _from_front(push: Vector3) -> bool:
	if push.length_squared() < 0.0001:
		return false
	var forward := -global_basis.z
	forward.y = 0.0
	return forward.normalized().dot(-push.normalized()) >= cos(deg_to_rad(FRONT_ANGLE))


## Whether a hit now would interrupt it.
func is_interruptible() -> bool:
	return stagger and state == State.ATTACK and not _attack_landed and _interrupts_left > 0


#region Behaviour (server)

func _think(delta: float) -> void:
	_update_target()
	if target and not enraged:
		_scream_left -= delta
	match state:
		State.ATTACK:
			_stand()
			_update_attack()
			return
		State.SCREAM:
			_stand()
			if target:
				_face(_flat_to(target).normalized(), delta)
			return
		State.STAGGER:
			_stand()
			_stagger_left -= delta
			if _stagger_left <= 0.0:
				# Straight on from here, like after an attack (no idle first).
				_set_state(State.IDLE)
			return
	if target == null:
		_stand()
		_set_state(State.IDLE)
		_update_idle(delta)
		return
	if not enraged and _scream_left <= 0.0:
		_stand()
		_set_state(State.SCREAM)
		_play(SCREAM, BLEND_ACTION)
		return
	var to_target := _flat_to(target)
	# Close enough: stop and attack once it has been for attack_delay and
	# can, else wait facing the target.
	if to_target.length() - PLAYER_RADIUS <= attack_radius * 0.9:
		_in_reach_time += delta
		_stand()
		var direction := to_target.normalized()
		_face(direction, delta)
		if _in_reach_time >= attack_delay and _can_attack() and (-global_basis.z).is_equal_approx(direction):
			_start_attack()
		elif state != State.IDLE:
			_set_state(State.IDLE)
			_start_idle(IDLES.pick_random())
		else:
			_update_idle(delta)
		return
	_in_reach_time = 0.0
	var running := enraged
	_go(_way_to(target, delta), run_speed if running else walk_speed, delta)
	var next := State.RUN if running else State.WALK
	if state != next:
		_set_state(next)
		_play(RUN if running else WALK, BLEND_MOVE)
	_animation.speed_scale = (run_speed / _run_clip_speed) if running else (walk_speed / _walk_clip_speed)


func _target_changed() -> void:
	if target == null:
		enraged = false
	elif not enraged:
		_scream_left = randf_range(scream_delay.x, scream_delay.y)


func _set_state(value: State) -> void:
	state = value
	if value != State.WALK and value != State.RUN:
		_animation.speed_scale = 1.0


func _start_attack() -> void:
	var available: Array[int] = []
	for i in attacks.size():
		if _cooldowns[i] <= 0.0 and not attacks[i].clips.is_empty():
			available.append(i)
	_attack = available.pick_random()
	_attack_clip = attacks[_attack].clips.pick_random()
	_attack_landed = false
	_set_state(State.ATTACK)
	_play(_attack_clip, BLEND_ACTION)


## The attack is over (finished or interrupted): its cooldown starts now.
func _end_attack() -> void:
	if not _attack_landed:
		_end_swipe_warning()
	if _attack >= 0:
		_cooldowns[_attack] = attacks[_attack].cooldown
	_attack = -1
	_attack_clip = &""


func _can_attack() -> bool:
	for i in attacks.size():
		if _cooldowns[i] <= 0.0 and not attacks[i].clips.is_empty():
			return true
	return false


func _update_attack() -> void:
	if _attack_landed:
		return
	var hit_time: float = _animation.get_animation(_clip(_attack_clip)).get_meta(&"hit_time", 0.0)
	var time := _animation.current_animation_position
	if time < hit_time:
		var across := 0.0 if _attack_clip == &"attack_3" else -1.0
		_update_swipe_warning(across, hit_time - time, hit_time)
		return
	_end_swipe_warning()
	_attack_landed = true
	_interrupts_left = max_interrupts
	# Right-hand sweep, descending claw, or two-handed downward slam.
	var swing := Vector3(0, -1.0, -0.65)
	if _attack_clip == &"attack_1":
		swing = Vector3(-1.0, -0.25, -0.45)
	elif _attack_clip == &"attack_2":
		swing = Vector3(-0.7, -1.0, -0.35)
	_strike(attacks[_attack], swing)


## A hit during an attack. In the wind-up it interrupts it while it has
## interrupts left (`heavy`: a heavy hit from the front, staggering it
## harder). In the recovery, after the attack landed, only a heavy hit does
## (without using an interrupt).
func _try_interrupt(heavy: bool) -> void:
	if _attack_landed:
		if heavy:
			_end_attack()
			_stagger(true)
		return
	if not is_interruptible():
		return
	_interrupts_left -= 1
	_end_attack()
	_stagger(heavy)


## Reels from a hit: hit_small for stagger_time, or (`heavy`) hit_big for
## heavy_stagger_time, each from its impact (CLIP_STARTS).
func _stagger(heavy: bool) -> void:
	_in_reach_time = 0.0
	_stagger_left = heavy_stagger_time if heavy else stagger_time
	_set_state(State.STAGGER)
	_play(STAGGER_HEAVY if heavy else STAGGER, 0.08)


func _update_idle(delta: float) -> void:
	if not _animation.current_animation in [_clip(IDLES[0]), _clip(IDLES[1])]:
		_start_idle(IDLES.pick_random())
		return
	_idle_left -= delta
	if _idle_left <= 0.0:
		_start_idle(IDLES[1] if _idle == IDLES[0] else IDLES[0])


func _start_idle(idle: StringName) -> void:
	_idle = idle
	_idle_left = randf_range(idle_switch_time.x, idle_switch_time.y)
	_play(idle, BLEND_IDLE)


func _on_animation_finished(_name: StringName) -> void:
	if not multiplayer.is_server():
		return
	match state:
		State.ATTACK:
			# No idle clip here: the next _think blends straight from the
			# attack's last pose into the chase (or an idle, if it stays).
			_end_attack()
			_set_state(State.IDLE)
		State.SCREAM:
			enraged = true
			_set_state(State.IDLE)
			_start_idle(IDLES.pick_random())


#endregion


## Starts `clip` (from its CLIP_STARTS time, else the start; again from
## there if it is already playing), cross-fading over `blend` seconds.
func _start_clip(clip: StringName, blend: float) -> void:
	_animation.play(_clip(clip), blend)
	if CLIP_STARTS.has(clip):
		_animation.seek(CLIP_STARTS[clip], false)


func _play_death() -> void:
	_end_swipe_warning()
	_shown_tint = EnemyDebug.Tint.NONE
	for mesh: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = null
	super()


## Spawned: hidden while its rift burns for emerge_after s, then forms from
## the feet up over EMERGE_TIME, then joins the fight.
func _emerge() -> void:
	_emerging = true
	remove_from_group(AttackTargeting.ENEMY_GROUP)
	$CollisionShape3D.disabled = true
	$Body.hide()
	$HealthBar.hide()
	# In the world, not on the husk (it outlives the husk if that dies).
	var rift := SpawnRift.new()
	rift.radius = rift_radius
	rift.top_level = true
	rift.position = global_position
	get_tree().current_scene.add_child.call_deferred(rift)
	rift.run.call_deferred(emerge_after, EMERGE_TIME)
	await get_tree().create_timer(emerge_after).timeout
	if is_dead:
		return
	$Body.show()
	var dissolve := BodyDissolve.new()
	dissolve.duration = EMERGE_TIME
	add_child(dissolve)
	dissolve.run($Body, height, true)
	await dissolve.finished
	# Once its last embers are out.
	get_tree().create_timer(1.5).timeout.connect(dissolve.queue_free)
	if is_dead:
		return
	_emerging = false
	emerge_after = -1.0
	add_to_group(AttackTargeting.ENEMY_GROUP)
	$CollisionShape3D.disabled = false
	$HealthBar.show()


## A hit's wound: ichor sprays out of the body's side facing the blow, at
## `wound` (m) up, flung along `away` (away from the blow).
func _set_hit_flash(strength: float) -> void:
	_skin.emission_energy_multiplier = 0.55 * strength


func _show_wound(away: Vector3, wound: float, heavy: bool, _sweep: int) -> void:
	_play_impact(HEAVY_IMPACT if heavy else LIGHT_IMPACT, wound)
	if _ichor:
		_ichor.burst(global_position + Vector3.UP * wound - away * radius * 0.8, away, heavy)
