class_name TempleHusk
extends CharacterBody3D
## Temple Husk: a small undead temple guardian, about the player's height.
## Small, so it doesn't block the player: the player runs (and charges)
## straight through it. Its own collision keeps it on the level and apart
## from other husks (it is on the ENEMY_LAYER, which players don't collide
## with). Has health, shown by an EnemyHealthBar above it; dies (is removed)
## when its health reaches 0.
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

## Physics layer of enemies that don't block players (bit 3).
const ENEMY_LAYER := 1 << 2
## The level (and anything else on the default layer). Players are on their
## own layer (Player.PLAYER_LAYER), so a player overlapping the husk doesn't
## shove it aside.
const WORLD_LAYER := 1 << 0
## The animation library's name in the AnimationPlayer.
const LIBRARY := &"husk"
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
## Radius (m) of a player's body, for the attack's reach.
const PLAYER_RADIUS := 0.5
## Server → clients updates per second.
const SYNC_RATE := 20.0
## How far in the past (server ticks) clients show it, so they always blend
## between two updates they already have: two updates' worth, plus slack.
const SYNC_DELAY_TICKS := 7.0
## How often (s) it re-plans its path to a target that keeps moving.
const REPATH_TIME := 0.25
## Cross-fade (s) into each kind of clip.
const BLEND_IDLE := 0.5
const BLEND_MOVE := 0.3
const BLEND_ACTION := 0.2
## How long (s) a dead husk stays in the tree: its dissolve (BodyDissolve)
## plays out, embers included, before it is removed (on the server, which
## removes a spawned husk from the clients too).
const DEATH_TIME := 2.2
## How long (s) a spawned husk takes to form once its rift has burned.
const EMERGE_TIME := 1.4

signal health_changed(health: float, max_health: float)
## Health reached 0; the husk is removed at the end of the frame.
signal died

## Body size (m), for targeting and hits: the attacks reach a body of this
## radius and height standing on the origin.
@export_range(0.1, 2.0, 0.05, "suffix:m") var radius := 0.4
@export_range(0.5, 5.0, 0.05, "suffix:m") var height := 2.6
## Radius (m) of the rune circle it rises out of when spawned (SpawnRift;
## its closing rings start 1.6 × further out).
@export_range(0.2, 3.0, 0.05, "suffix:m") var rift_radius := 0.7
## Health bar width (px on a 1080p screen) and height above the body (m).
@export var bar_width := 60.0
@export var bar_gap := 0.3
@export_group("Health")
## Health the husk spawns with. Lowering it below the current health lowers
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
## Seconds from noticing a player until it screams and starts running: a
## random time in this range.
@export var scream_delay := Vector2(3.0, 6.0)
## Seconds its target must stay within attack reach before it attacks.
@export_range(0.0, 3.0, 0.05, "suffix:s") var attack_delay := 0.5
## Attacks in a row a player's hits can interrupt (during the wind-up) before
## it turns unstoppable until one of its attacks lands.
@export_range(0, 10, 1) var max_interrupts := 2
## Seconds an interrupted attack leaves it reeling (hit_small).
@export_range(0.0, 3.0, 0.05, "suffix:s") var stagger_time := 0.7
## Seconds a heavy hit leaves it reeling (hit_big: thrown back a step, then
## doubled over).
@export_range(0.0, 3.0, 0.05, "suffix:s") var heavy_stagger_time := 1.1
@export_group("Movement")
## Walking speed (m/s). The walk clip plays faster or slower to match, so its
## steps keep up with the ground (it walks 0.46 m/s at its own speed).
@export_range(0.1, 5.0, 0.01, "suffix:m/s") var walk_speed := 0.46
## Running speed (m/s), once enraged. The run clip is matched the same way
## (it runs 3.6 m/s at its own speed).
@export_range(0.1, 15.0, 0.1, "suffix:m/s") var run_speed := 3.6
## How fast it turns to face where it goes or attacks (radians per second).
@export_range(0.5, 20.0, 0.1, "suffix:rad/s") var turn_speed := 4.0
## Seconds between switches from one idle to the other (a random time in
## this range).
@export var idle_switch_time := Vector2(8.0, 16.0)
@export_group("Attack")
## How far its attacks reach (m), from its centre to the edge of a player's
## body.
@export_range(0.1, 5.0, 0.05, "suffix:m") var attack_radius := 1.4
## Width (degrees) of the cone in front of it that its attacks hit.
@export_range(10.0, 360.0, 1.0, "suffix:°") var attack_arc := 120.0
## Its attacks. A random one of those off cooldown is used.
@export var attacks: Array[EnemyAttack] = []
@export_group("Hits")
## Whether hits stagger it: interrupt its attacks (see max_interrupts) and,
## when heavy, throw it back (hit_big). Off: hits never stop it.
@export var stagger := true
## Hits with at least this knockback (kg·m/s, the player's Knockback
## settings) are heavy: from the front they
## stagger it (hit_big, heavy_stagger_time) whatever it is doing, except
## during an attack it can't be interrupted in (see max_interrupts). By
## default the finisher, the special attack and the charge.
@export_range(1.0, 5000.0, 5.0, "suffix:kg·m/s") var heavy_impulse := 300.0
@export_group("")

## Current health, 0..max_health. Set to max_health when the husk spawns.
## Setting it updates the health bar and emits health_changed; at 0 the husk
## dies. Damage happens on the server, which sends every change to the
## clients, so they remove the husk too.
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

## True once the husk has died (it may still be in the tree until the end of
## the frame).
var is_dead := false
## What it is doing (server).
var state := State.IDLE
## The player it is after (server); null when idle.
var target: Node3D = null
## Whether it has screamed and runs instead of walking (server).
var enraged := false

@onready var _animation: AnimationPlayer = $Body/AnimationPlayer
@onready var _skeleton: Skeleton3D = $Body/Armature/GeneralSkeleton
@onready var _agent: NavigationAgent3D = $NavigationAgent3D
## Seconds until the path to the target is planned again.
var _repath_left := 0.0
## Seconds left on each attack's cooldown (by index in `attacks`).
var _cooldowns: PackedFloat32Array = []
## The attack being made (index in `attacks`) and its clip, while attacking.
var _attack := -1
var _attack_clip := &""
## Whether the current attack has landed yet.
var _attack_landed := false
## Seconds until it screams (counting from when it noticed its target).
var _scream_left := 0.0
## Seconds its target has been within attack reach without a break.
var _in_reach_time := 0.0
## Interrupts left before it turns unstoppable.
var _interrupts_left := 0
## Seconds of stagger left.
var _stagger_left := 0.0
var _idle := &""
var _idle_left := 0.0
## The walk and run clips' own speeds (m/s on this body).
var _walk_clip_speed := 1.0
var _run_clip_speed := 1.0
## Server: seconds until the next update to the clients.
var _sync_left := 0.0
## Client: the server's updates (position, facing, clip, debug tint), shown
## a little in the past and blended between.
var _interpolator := SnapshotInterpolator.new()
## Client: the debug tint the server sent (see debug_tint()).
var _synced_tint := 0
## The debug tint on the model now.
var _shown_tint := EnemyDebug.Tint.NONE
## Sprays ichor out of its wounds; null on a headless server.
var _ichor: IchorSpray = null

## Set by EnemySpawner (on every machine) before it enters the tree: it was
## spawned during the fight, so the server removes it from the clients, and
## it rises out of a rift (SpawnRift) after `emerge_after` s and forms over
## EMERGE_TIME before it acts. The server counts emerge_after down (a late
## joiner gets what is left); below 0: risen.
var spawned := false
var emerge_after := -1.0
## Server, spawned: whether a peer may get its updates yet (it has the husk).
var hears := Callable()
## Rising out of its rift: hidden, then forming; it doesn't act or take
## damage, and attacks and targeting ignore it.
var _emerging := false


func _ready() -> void:
	collision_layer = ENEMY_LAYER
	collision_mask = WORLD_LAYER | ENEMY_LAYER
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = height
	$CollisionShape3D.shape = shape
	$CollisionShape3D.position = Vector3(0, height / 2.0, 0)
	$HealthBar.position = Vector3(0, height + bar_gap, 0)
	$HealthBar.bar_width = bar_width
	health = max_health
	$HealthBar.set_health(health, max_health, false)
	_cooldowns.resize(attacks.size())
	_cooldowns.fill(0.0)
	_interrupts_left = max_interrupts
	if DisplayServer.get_name() != "headless":
		_ichor = IchorSpray.new()
		add_child(_ichor)
	_animation.animation_finished.connect(_on_animation_finished)
	_walk_clip_speed = _clip_speed(WALK)
	_run_clip_speed = _clip_speed(RUN)
	# A random idle, from a random point in it, so a group doesn't move in
	# step.
	_start_idle(IDLES.pick_random())
	_animation.seek(randf() * _animation.current_animation_length, true)
	if not multiplayer.is_server():
		# Moved every rendered frame from the server's updates.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_interpolator.delay_ticks = SYNC_DELAY_TICKS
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
	if not multiplayer.is_server() and _interpolator.sample(delta):
		position = _interpolator.position
		rotation.y = _interpolator.yaw
		var shown: Array = _interpolator.extra
		_animation.speed_scale = shown[1]
		_synced_tint = shown[2]
		var clip: int = shown[0]
		if clip >= 0 and clip < CLIPS.size() and _animation.current_animation != _clip(CLIPS[clip]):
			var name := CLIPS[clip]
			_start_clip(name, BLEND_IDLE if name in IDLES else BLEND_ACTION if name in ACTIONS else BLEND_MOVE)
	_show_tint()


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
	if amount <= 0.0 or is_dead or _emerging:
		return
	push.y = 0.0
	var heavy := push.length() >= heavy_impulse
	if multiplayer.is_server():
		# Away from the blow; a hit without a direction comes from the front.
		var away := push.normalized() if push.length_squared() > 0.0001 else global_basis.z
		var wound := randf_range(0.45, 0.65) * height
		_show_wound(away, wound, heavy)
		_send_wound(away, wound, heavy)
	health -= amount
	if is_dead or not multiplayer.is_server():
		return
	if not stagger:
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


## Body radius and height (m), for AttackTargeting.
func get_radius() -> float:
	return radius


func get_height() -> float:
	return height


## Never blocks the player.
func blocks_movement() -> bool:
	return false


## The players its attack reaches now: within attack_radius (to their body's
## edge) and inside the attack_arc cone ahead.
func players_in_reach() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for player: Node3D in get_tree().get_nodes_in_group(Player.GROUP):
		if _in_reach(player, attack_radius, attack_arc):
			result.append(player)
	return result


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
		_face(to_target.normalized(), delta)
		if _in_reach_time >= attack_delay and _can_attack() and _in_reach(target, attack_radius, attack_arc * 0.5):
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


## Keeps or drops the target and, when it has none, picks the nearest player
## within aggro_range. Losing every player calms it down.
func _update_target() -> void:
	if target and (not is_instance_valid(target) or not target.is_inside_tree() or _flat_to(target).length() > leash_range):
		target = null
	if target:
		return
	_in_reach_time = 0.0
	_repath_left = 0.0
	var best_distance := aggro_range
	for player: Node3D in get_tree().get_nodes_in_group(Player.GROUP):
		var distance := _flat_to(player).length()
		if distance <= best_distance:
			best_distance = distance
			target = player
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
	if _animation.current_animation_position < hit_time:
		return
	_attack_landed = true
	_interrupts_left = max_interrupts
	var attack_used := attacks[_attack]
	for player in players_in_reach():
		if player.has_method(&"take_damage"):
			player.take_damage(attack_used.roll_damage())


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


## Horizontal offset from the husk to `node`.
func _flat_to(node: Node3D) -> Vector3:
	var to := node.global_position - global_position
	to.y = 0.0
	return to

#endregion


#region Animation and sync

func _clip(clip: StringName) -> StringName:
	return StringName("%s/%s" % [LIBRARY, clip])


## A clip's own ground speed on this body (m/s), from its "root_velocity".
func _clip_speed(clip: StringName) -> float:
	var root_velocity: Vector3 = _animation.get_animation(_clip(clip)).get_meta(&"root_velocity", Vector3.ZERO)
	return maxf(root_velocity.length() * _skeleton.motion_scale * $Body.scale.x, 0.01)


## Plays `clip`, cross-fading over `blend` seconds. Clients follow with the
## next update, sent right away.
func _play(clip: StringName, blend: float) -> void:
	_start_clip(clip, blend)
	_sync_left = 0.0


## Starts `clip` (from its CLIP_STARTS time, else the start; again from
## there if it is already playing), cross-fading over `blend` seconds.
func _start_clip(clip: StringName, blend: float) -> void:
	_animation.play(_clip(clip), blend)
	if CLIP_STARTS.has(clip):
		_animation.seek(CLIP_STARTS[clip], false)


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
	var clip := CLIPS.find(StringName(String(_animation.current_animation).get_slice("/", 1)))
	var tick := Engine.get_physics_frames()
	var tint: int = debug_tint()
	for peer in _audience():
		_rpc_state.rpc_id(peer, tick, position, rotation.y, clip, _animation.speed_scale, tint)


## The server's state at its physics tick `tick`; shown SYNC_DELAY_TICKS
## later (see _process()). `tint`: debug_tint(), for the debug view.
@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(tick: int, at: Vector3, yaw: float, clip: int, speed_scale: float, tint: int) -> void:
	_interpolator.push(tick, at, yaw, false, false, 0, 0, false, false, [clip, speed_scale, tint])

#endregion


## Leaves the "enemies" group at once, so attacks and targeting ignore it
## for the rest of the frame, stops (its AI, collision and animation: it
## freezes in its last pose) and crumbles into dark ash where it stands
## (BodyDissolve, ashen), then is removed after DEATH_TIME. Every machine
## runs this itself: clients when the server's health update reaches 0.
func _die() -> void:
	if is_dead:
		return
	is_dead = true
	remove_from_group(AttackTargeting.ENEMY_GROUP)
	died.emit()
	$CollisionShape3D.set_deferred(&"disabled", true)
	$HealthBar.hide()
	_animation.pause()
	_shown_tint = EnemyDebug.Tint.NONE
	for mesh: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		mesh.material_overlay = null
	var dissolve := BodyDissolve.new()
	dissolve.ashen = true
	add_child(dissolve)
	dissolve.run($Body, height)
	# A spawned husk is removed from the clients by the server.
	if multiplayer.is_server() or not spawned:
		get_tree().create_timer(DEATH_TIME).timeout.connect(queue_free)


## Server: the peers to send updates to: the clients of the players in the
## arena (for a spawned husk, those that have it by now; see `hears`).
func _audience() -> PackedInt32Array:
	var peers := PackedInt32Array()
	for player: Player in get_tree().get_nodes_in_group(Player.GROUP):
		var peer := player.get_peer_id()
		if peer != multiplayer.get_unique_id() and (not hears.is_valid() or hears.call(peer)):
			peers.append(peer)
	return peers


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


## A hit's wound: ichor sprays out of the body's side facing the blow, at
## `wound` (m) up, flung along `away` (away from the blow).
func _show_wound(away: Vector3, wound: float, heavy: bool) -> void:
	if _ichor:
		_ichor.burst(global_position + Vector3.UP * wound - away * radius * 0.8, away, heavy)


## Server: shows a hit's wound on the clients of the players in the arena.
func _send_wound(away: Vector3, wound: float, heavy: bool) -> void:
	if not Network.is_online():
		return
	for peer in _audience():
		_rpc_wound.rpc_id(peer, away, wound, heavy)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_wound(away: Vector3, wound: float, heavy: bool) -> void:
	_show_wound(away, wound, heavy)
