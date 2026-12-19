class_name TempleHusk
extends EnemyBody
## Confirmed wounds pair ichor with wet cuts at the same hit height.
## One voice per husk follows the rendered clip: a scream (A3 or B3, no
## repeats) as the scream clip starts, occasional groans in idle clips, and a
## death cry that cuts anything else. Viewers choose locally; the server is silent.
## Each attack layers a subtle effort (same mouth) and an arm swing that peaks
## on the clip's hit_time, misses included. The hit on the Warrior is its
## EnemyAttack.hit_sound, played by Player on the confirmed blood event.
## Wet steps land at measured clip times in the looping walk and run clips,
## below the Warrior's steps. Every sound varies pitch slightly (±2.5%, like
## the Warrior's steps; Sound variation), except the sword impacts on it,
## which keep their pitch. Volume varies ±1 dB.
## Staggers grunt in pain from their impact frame: light takes for hit_small,
## heavy for hit_big, cutting off an effort or groan on the voice.
## Death: the cry and a gory killing-blow layer (over the hit's own impact)
## with the fall, the dark whoosh as the ash crumble starts.
## EnemyBody supplies targeting, navigation, combat geometry, health and wound sync.
## A per-body emission pulse leaves the debug overlay and death dissolve independent.
## Face the target before committing. Keep the cone fixed until impact,
## interruption or death. Overhands count outwards and claws sweep across.
## The selected attack clip determines the direction of the Warrior's blood spray.
## Temple Husk: a small undead temple guardian, about the player's height.
## Small, so it doesn't block the player: the player runs (and charges)
## straight through it. Its own collision keeps it on the level and apart
## from other husks (it is on the ENEMY_LAYER, which players don't collide
## with). At zero health it falls (die_backward when knocked back from the
## front, die_forward when hit from behind) with its death cry, and halfway
## through the fall crumbles in EnemyBody's ash dissolve with a dark whoosh,
## like the Ravager. Every peer follows its own fall: the killing blow's
## direction reaches each one (wound event) before the health that kills it.
##
## Behaviour (State):
##   IDLE: stands in one of two idles, switching now and then, until a player
##     comes within aggro_range.
##   WALK: walks after the nearest such player (its target). Unused with the
##     default scream_delay of 0: kept for a non-zero delay.
##   SCREAM: scream_delay after it notices its target (by default at once,
##     once it isn't attacking), it stands and screams at it, turning to face
##     it; from then on it is enraged and runs instead of walking, until it
##     gives up the chase.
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
## The sword's impact on it, one take per Warrior attack (Player.Impact):
## gory bone-and-flesh hits, each played at a slightly varied pitch. Any
## other hit falls back to the light or heavy wet cut.
const SLASH_IMPACT := preload("res://assets/audio/warrior/husk_slash.wav")
const FINISHER_IMPACT := preload("res://assets/audio/warrior/husk_finisher.wav")
const SLAM_IMPACT := preload("res://assets/audio/warrior/husk_special.wav")
const CHARGE_IMPACT := preload("res://assets/audio/warrior/husk_charge.wav")
const LIGHT_IMPACT := preload("res://assets/audio/warrior/husk_light.wav")
## Layered on top of the killing blow's own impact (and the death cry): a
## big, gory overkill burst at the wound, so a kill stands out.
const KILL_IMPACT := preload("res://assets/audio/warrior/husk_kill.wav")
const HEAVY_IMPACT := preload("res://assets/audio/warrior/husk_heavy.wav")
## Approved Round 1 voice takes (ElevenLabs), 24 kHz mono.
const SCREAM_SAMPLES: Array[AudioStream] = [
	preload("res://assets/audio/temple_husk/scream_a3.wav"),
	preload("res://assets/audio/temple_husk/scream_b3.wav"),
]
const IDLE_GROAN := preload("res://assets/audio/temple_husk/idle_groan_2.wav")
const DEATH_CRY := preload("res://assets/audio/temple_husk/death_cry_3.wav")
## A viewer who first sees the scream later than this (s of clip time, e.g.
## a late join) stays silent rather than starting the voice mid-shriek.
const SCREAM_LATE := 0.3
## Attack layers, light (one-hand claws) and heavy (two-hand overhand).
const EFFORT_LIGHT := preload("res://assets/audio/temple_husk/effort_light_2.wav")
const EFFORT_HEAVY := preload("res://assets/audio/temple_husk/effort_heavy_1.wav")
const SWING_LIGHT := preload("res://assets/audio/temple_husk/swing_light_1.wav")
const SWING_HEAVY := preload("res://assets/audio/temple_husk/swing_heavy_4.wav")
## Pain grunts, picked at random without repeats: light for hit_small,
## heavy for hit_big. Trimmed to start on the impact.
const PAIN_LIGHT: Array[AudioStream] = [
	preload("res://assets/audio/temple_husk/pain_light_dry_2.wav"),
	preload("res://assets/audio/temple_husk/pain_light_wet_1.wav"),
	preload("res://assets/audio/temple_husk/pain_light_wet_2.wav"),
]
const PAIN_HEAVY: Array[AudioStream] = [
	preload("res://assets/audio/temple_husk/pain_heavy_2.wav"),
	preload("res://assets/audio/temple_husk/pain_heavy_3.wav"),
]
## A stagger seen this long (s) after its impact frame (a late join) stays
## silent. A jump back by more than PAIN_RESTART in the same clip is a new
## stagger (the server restarts hit_small on a repeat hit).
const PAIN_LATE := 0.3
const PAIN_RESTART := 0.2
## The ash crumble, halfway through the death fall: two dark whooshes, random
## without repeats, trimmed to start at once (each about 1.9 s, inside the
## body's DEATH_TIME).
const DISSOLVE_SOUNDS: Array[AudioStream] = [
	preload("res://assets/audio/temple_husk/dissolve_whoosh_1.wav"),
	preload("res://assets/audio/temple_husk/dissolve_whoosh_3.wav"),
]
## Death falls (clips keep their hips travel: about 1.6 m on the husk).
const DIE_FORWARD := &"die_forward"
const DIE_BACKWARD := &"die_backward"
## Fraction of the fall after which the ash dissolve starts (the Ravager's).
const DISSOLVE_AT := 0.5
## Ash dissolve for the fallen body: burn height (m), how far along the fall
## the emitter sits (m), and its half-size across and along the body (m).
const DEATH_BURN_HEIGHT := 0.8
const DEATH_ASH_OFFSET := 0.8
const DEATH_ASH_SPREAD := Vector2(0.35, 0.8)
## The approved wet step, for walking and running alike.
const STEP := preload("res://assets/audio/temple_husk/step_wet_soft_2.wav")
const HEAVY_ATTACK := &"attack_3"
const ATTACK_CLIPS: Array[StringName] = [&"attack_1", &"attack_2", &"attack_3"]
## Seconds from the start of each take to its loudest 10 ms (measured), so
## the swing peaks on the clip's hit_time and the effort just before it.
const SWING_PEAK_LIGHT := 0.10
const SWING_PEAK_HEAVY := 0.22
const EFFORT_PEAK_LIGHT := 0.21
const EFFORT_PEAK_HEAVY := 0.28
## Larger playback jumps are seeks (a client catching up), not playback:
## don't fire attack sounds the jump skips over.
const MAX_CLIP_STEP := 0.25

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
## random time in this range. 0: it screams the moment it notices a player
## and never walks (the owner's choice); above 0 it walks until then.
@export var scream_delay := Vector2.ZERO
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
@export_group("Sound variation")
## Random pitch for every Husk sound (its voice, steps, attack layers, pain,
## dissolve and the sword impacts on it): 1/x..x per play, so repeated
## single takes don't sound identical. 1 = off (raw takes). 1.06 is about a
## semitone either way; the Warrior's footsteps use 1.025. Read at spawn.
@export_range(1.0, 1.2, 0.005) var pitch_variation := 1.025
## Random pitch for the sword impacts on the Husk and the killing-blow layer,
## apart from the rest: short sharp hits change character audibly even at
## 1.025, so these play raw (1 = off).
@export_range(1.0, 1.2, 0.005) var impact_pitch_variation := 1.0
## Random volume offset (dB, ±) for every Husk sound, sword impacts included.
## 0 = off.
@export_range(0.0, 6.0, 0.25, "suffix:dB") var volume_variation_db := 1.0
@export_group("Voice")
## Gain for the scream, idle groans and death cry (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var voice_volume_db := 0.0
## Seconds between idle groans while an idle clip shows (a random time in
## this range). Each husk starts at a random point, so a group doesn't groan
## together.
@export var idle_groan_interval := Vector2(7.0, 15.0)
## Gain for the dissolve whoosh at death (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var dissolve_volume_db := 0.0
## Gain for the stagger pain grunts (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var pain_volume_db := 0.0
@export_group("Attack sounds")
## Gain for the effort breath on each attack (dB). Kept subtle by the samples.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var effort_volume_db := 0.0
## Gain for the arms moving through the air (dB). Plays on misses too.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var swing_volume_db := 0.0
## How long the effort peaks before the hit (s of clip time).
@export_range(0.0, 0.5, 0.01, "suffix:s") var effort_lead := 0.12
@export_group("Footsteps")
## Gain for walking steps (dB). Below the Warrior's −14 dB stone steps.
@export_range(-60.0, 0.0, 0.5, "suffix:dB") var walk_step_volume_db := -18.0
## Gain for running steps (dB): a little more weight while enraged.
@export_range(-60.0, 0.0, 0.5, "suffix:dB") var run_step_volume_db := -16.0
## Where a foot lands in the walk clip (s of clip time, 4.07 s loop): the
## right foot, then the left, measured from the foot bones.
@export var walk_step_times := PackedFloat32Array([2.30, 3.85])
## Where a foot lands in the run clip (s of clip time, 0.8 s loop).
@export var run_step_times := PackedFloat32Array([0.17, 0.60])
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
## One mouth: a new line (death above all) cuts the previous one. Null on a
## headless server.
var _voice: AudioStreamPlayer3D
var _screams: AudioStreamRandomizer
var _groan: AudioStreamRandomizer
## The clip last seen on this machine, to catch the scream as it starts.
var _shown_clip := &""
## Playback position of _shown_clip on the previous frame (s of clip time).
var _shown_time := 0.0
var _groan_left := 0.0
var _swing: AudioStreamPlayer3D
var _efforts: Array[AudioStreamRandomizer] = []
var _swings: Array[AudioStreamRandomizer] = []
var _step: AudioStreamPlayer3D
var _steps: AudioStreamRandomizer
var _death_cry: AudioStreamRandomizer
var _pains: Array[AudioStreamRandomizer] = []
var _dissolve: AudioStreamPlayer3D
## Which way the last hit pushed it (world, flat): picks the death fall.
var _last_away := Vector3.ZERO
## Height (m) of the last wound: where the killing-blow layer plays.
var _last_wound := 0.0
var _dissolving := false
## The per-attack impacts (rendered machines; see SLASH_IMPACT).
var _impacts: Array[AudioStreamRandomizer] = []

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
		_setup_voice()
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
		# Server and clients follow their own fall, like the Ravager.
		if not _dissolving and _animation.current_animation_position >= _animation.current_animation_length * DISSOLVE_AT:
			_start_dissolve()
		return
	if _emerging and multiplayer.is_server():
		emerge_after = maxf(emerge_after - delta, 0.0)
	super(delta)
	_show_tint()
	if _voice and not _emerging:
		_update_voice(delta)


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
func take_damage(amount: float, push := Vector3.ZERO, kind := -1) -> void:
	if not multiplayer.is_server() or amount <= 0.0 or is_dead or _emerging:
		return
	push.y = 0.0
	var heavy := push.length() >= heavy_impulse
	# Away from the blow; a hit without a direction comes from the front.
	var away := push.normalized() if push.length_squared() > 0.0001 else global_basis.z
	var wound := randf_range(0.45, 0.65) * height
	_wound(away, wound, heavy, 0, kind)
	_last_away = away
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
	if _voice:
		_say(_death_cry)
		# The killing wound arrived just before the health that kills it
		# (same reliable channel), so this lands with that hit's impact.
		_play_impact(_varied(KILL_IMPACT, impact_pitch_variation), _last_wound if _last_wound > 0.0 else height * 0.55)
	_animation.speed_scale = 1.0
	# Away from the blow: pushed back (a hit from the front, or no direction)
	# falls backward, pushed forward falls forward.
	var forward := _last_away.dot(-global_basis.z) > 0.0
	_play(DIE_FORWARD if forward else DIE_BACKWARD, BLEND_ACTION)


## Halfway through the fall: the ash dissolve over the fallen body, and the
## whoosh. The emitter sits along the fall, ahead or behind.
func _start_dissolve() -> void:
	_dissolving = true
	var forward := String(_animation.current_animation).ends_with(String(DIE_FORWARD))
	_dissolve_death(DEATH_BURN_HEIGHT, Vector3(0, 0, -DEATH_ASH_OFFSET if forward else DEATH_ASH_OFFSET), DEATH_ASH_SPREAD)
	if _dissolve:
		_dissolve.volume_db = dissolve_volume_db
		_dissolve.play()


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


func _show_wound(away: Vector3, wound: float, heavy: bool, _sweep: int, kind := -1) -> void:
	_last_away = away
	_last_wound = wound
	if _impacts.is_empty():
		for sample: AudioStream in [SLASH_IMPACT, FINISHER_IMPACT, SLAM_IMPACT, CHARGE_IMPACT]:
			_impacts.append(_varied(sample, impact_pitch_variation))
	var sound: AudioStream = HEAVY_IMPACT if heavy else LIGHT_IMPACT
	match kind:
		Player.Impact.SLASH: sound = _impacts[0]
		Player.Impact.FINISHER: sound = _impacts[1]
		Player.Impact.SLAM: sound = _impacts[2]
		Player.Impact.CHARGE: sound = _impacts[3]
	_play_impact(sound, wound)
	if _ichor:
		_ichor.burst(global_position + Vector3.UP * wound - away * radius * 0.8, away, heavy)


#region Voice (rendered machines only)

func _setup_voice() -> void:
	_voice = AudioStreamPlayer3D.new()
	_voice.name = &"Voice"
	_voice.position.y = height * 0.85  # About mouth height.
	_voice.unit_size = 32.0  # Match the Warrior's sounds at the camera distance.
	_voice.max_db = 0.0
	add_child(_voice)
	_screams = AudioStreamRandomizer.new()
	_screams.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for sample in SCREAM_SAMPLES:
		_screams.add_stream(-1, sample)
	_screams.random_pitch = pitch_variation
	_screams.random_volume_offset_db = volume_variation_db
	_death_cry = _varied(DEATH_CRY)
	# Index 0 light, 1 heavy, like the attack layers.
	for takes: Array[AudioStream] in [PAIN_LIGHT, PAIN_HEAVY]:
		var pains := AudioStreamRandomizer.new()
		pains.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		for sample in takes:
			pains.add_stream(-1, sample)
		pains.random_pitch = pitch_variation
		pains.random_volume_offset_db = volume_variation_db
		_pains.append(pains)
	# A single take: small pitch and level changes keep repeats from sounding identical.
	_groan = AudioStreamRandomizer.new()
	_groan.add_stream(0, IDLE_GROAN)
	_groan.random_pitch = pitch_variation
	_groan.random_volume_offset_db = volume_variation_db
	_groan_left = randf_range(idle_groan_interval.x, idle_groan_interval.y)
	_swing = AudioStreamPlayer3D.new()
	_swing.name = &"Swing"
	_swing.position.y = height * 0.6  # About the arms' sweep.
	_swing.unit_size = 32.0
	_swing.max_db = 0.0
	add_child(_swing)
	# Index 0 light, 1 heavy. One take each: vary pitch so repeats differ.
	for sample in [EFFORT_LIGHT, EFFORT_HEAVY]:
		_efforts.append(_varied(sample))
	for sample in [SWING_LIGHT, SWING_HEAVY]:
		_swings.append(_varied(sample))
	_step = AudioStreamPlayer3D.new()
	_step.name = &"Step"
	_step.position.y = 0.1
	_step.unit_size = 32.0
	_step.max_db = 0.0
	add_child(_step)
	_steps = _varied(STEP)
	_dissolve = AudioStreamPlayer3D.new()
	_dissolve.name = &"Dissolve"
	_dissolve.position.y = height * 0.5
	_dissolve.unit_size = 32.0
	_dissolve.max_db = 0.0
	var whooshes := AudioStreamRandomizer.new()
	whooshes.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for sample in DISSOLVE_SOUNDS:
		whooshes.add_stream(-1, sample)
	whooshes.random_pitch = pitch_variation
	whooshes.random_volume_offset_db = volume_variation_db
	_dissolve.stream = whooshes
	add_child(_dissolve)


func _varied(sample: AudioStream, pitch := -1.0) -> AudioStreamRandomizer:
	var sounds := AudioStreamRandomizer.new()
	sounds.add_stream(0, sample)
	sounds.random_pitch = pitch if pitch >= 1.0 else pitch_variation
	sounds.random_volume_offset_db = volume_variation_db
	return sounds


## Follows the rendered clip, so it works the same offline, on the server's
## own view and on clients (which follow the server's clip one snapshot late).
func _update_voice(delta: float) -> void:
	var clip := StringName(String(_animation.current_animation).get_slice("/", 1))
	var time := _animation.current_animation_position
	if CLIP_STARTS.has(clip) and (clip != _shown_clip or time < _shown_time - PAIN_RESTART):
		if time - CLIP_STARTS[clip] < PAIN_LATE:
			_say(_pains[1 if clip == STAGGER_HEAVY else 0], pain_volume_db)
	if clip != _shown_clip:
		_shown_clip = clip
		_shown_time = time
		if clip == SCREAM and time < SCREAM_LATE:
			_say(_screams)
	if clip in ATTACK_CLIPS and time - _shown_time >= 0.0 and time - _shown_time < MAX_CLIP_STEP:
		_update_attack_sounds(clip, _shown_time, time)
	elif clip == WALK or clip == RUN:
		_update_steps(clip, _shown_time, time)
	_shown_time = time
	if clip in IDLES:
		_groan_left -= delta
		if _groan_left <= 0.0:
			_groan_left = randf_range(idle_groan_interval.x, idle_groan_interval.y)
			if not _voice.playing:
				_say(_groan)


## Fires each layer once as the rendered clip passes its moment, between the
## previous frame's time (`from`) and now (`to`). An interrupted wind-up
## changes the clip first, so its swing never plays.
func _update_attack_sounds(clip: StringName, from: float, to: float) -> void:
	var heavy := 1 if clip == HEAVY_ATTACK else 0
	var hit: float = _animation.get_animation(_clip(clip)).get_meta(&"hit_time", 0.0)
	var swing_at := hit - (SWING_PEAK_HEAVY if heavy else SWING_PEAK_LIGHT)
	var effort_at := hit - effort_lead - (EFFORT_PEAK_HEAVY if heavy else EFFORT_PEAK_LIGHT)
	if from < effort_at and effort_at <= to:
		_say(_efforts[heavy], effort_volume_db)
	if from < swing_at and swing_at <= to:
		_swing.stream = _swings[heavy]
		_swing.volume_db = swing_volume_db
		_swing.play()


## Plays a step as the looping walk or run clip passes a foot landing,
## including across the loop point. Seeks (a client catching up) are skipped.
func _update_steps(clip: StringName, from: float, to: float) -> void:
	var length := _animation.current_animation_length
	var step := to - from if to >= from else to + length - from
	if step <= 0.0 or step >= MAX_CLIP_STEP:
		return
	for at in (walk_step_times if clip == WALK else run_step_times):
		if (from < at and at <= to) if to >= from else (from < at or at <= to):
			_step.stream = _steps
			_step.volume_db = walk_step_volume_db if clip == WALK else run_step_volume_db
			_step.play()
			return


func _say(sound: AudioStream, volume_db := voice_volume_db) -> void:
	_voice.stream = sound
	_voice.volume_db = volume_db
	_voice.play()

#endregion
