class_name PlayerModel
extends Node3D
## Silver Edge is the neutral default for swings, slam and charge.
## Six temple steps follow rendered foot plants without immediate repeats, even during steered slashes.
## Play one blade sweep as the rendered primary swing enters its trail window,
## even on misses. Replay protection comes from set_attack's count guard.
## Roll for a separate exertion once per rendered wind-up, independent of contact.
## Confirmed pain follows the impact. Death cancels pending pain and all exertions.
## Entering the rendered Dash animation triggers roll movement and optional
## breath once, even when prediction replays the dash during reconciliation.
## Charge uses the rendered cooldown and travel distance. A point-blank block
## can start and finish between frames without ever showing the Charge pose.
## Signal the rendered slam contact so the local camera can follow its timing.
## Every Cataclysm pairs the leap with one non-repeating G1–G3 exertion.
## Both follow the Warrior. The landing stays at the
## strike point so a follow-up action doesn't move or silence the debris.
## Death holds a terminal tree state. Nonlethal hits add a brief pose over normal playback.
## The player's visible body: the warrior model and its animations.
##
## Animations are retargeted at import: the clip libraries and the warrior all
## use a BoneMap to Godot's humanoid profile (characters/animations/
## *_bone_map.tres), so every clip addresses %GeneralSkeleton with standard
## bone names and plays on any mapped character. Two libraries are loaded:
##   ""      Universal Animation Library (Quaternius), used for the hand grip.
##   "sword" Mixamo Sword And Shield pack + rolls, in place
##           (characters/animations/sword_and_shield.res, see its build script).
##
## It looks at how the player moves on screen, not at the simulation, so it
## behaves the same on the server, for the owner's prediction and for
## interpolated remote players. Only dashing and attacking come from Player.
##
## AnimationTree (player_animation_tree.tres):
##   StateMachine
##     Locomotion: BlendSpace1D on sprint weight
##       0 → Idle: Transition "Select" over idle_1..4, cycled at random
##       1 → Sprint: run → TimeScale "Rate"
##     Dash: roll_quick → TimeScale "Rate"
##     Attack: Transition "Select" over the single attacks → TimeScale "Rate"
##       Steered slashes overlay directional hips and legs after Rate so
##       foot cadence follows ground travel and the player's slash speed limit.
##       SlashTwist restores the swing's hip turn above the running legs.
##       Both spins keep their full-body footwork even when steered.
##     Special: attack_jump → TimeScale "Rate". After landing, transition
##       directly to the chosen action so its first frames remain visible.
##     Dash and Charge also exit directly into buffered follow-ups.
## The sprint weight reaches 1 at `run_speed` (the player's top speed). The
## Rate nodes make a clip's own ground speed match how fast the player really
## moves, so feet don't slide: each clip's travel speed is stored in its
## "root_velocity" metadata by the library build script.
##
## To resize the character, scale the Body node (uniformly); the stride
## calibration follows. Keep the Player's collision capsule in step.

## Ground speed at which the model is fully in the Sprint pose. Player sets it
## to its own top speed.
@export var run_speed := 10.0
## Set by Player alongside run_speed so both animation and physics use the same cap.
var slash_speed: float
var steering_slash := false
var _legs: DirectionalLocomotion
var _twist: SlashTwist
var _leg_weight := 0.0
var _draw_velocity := Vector3.ZERO
## The run's stride on this body relative to the clip's recorded travel
## speed. Retargeting scales movement by hip height, not leg length, so a body
## with different leg proportions strides a little differently; measured from
## the planted toe on the warrior (6.59 vs 6.28 m/s). Re-measure for a new body.
@export var run_stride_correction := 1.048
## Overall opacity of the player-color ring at the feet (0 = invisible). 0.65
## matches the enemy landing warning; the halo is fainter than the rim.
@export_range(0.0, 1.0) var ring_opacity := 0.65
## How quickly the body turns towards the movement direction (higher = snappier).
@export var turn_speed := 20.0
## How quickly the idle/sprint blend follows speed changes (higher = snappier).
## The movement itself accelerates, so this only needs to smooth out jitter.
@export var blend_speed := 40.0
## Limits on the sprint playback rate, so dashes and teleports don't make the
## legs spin.
@export var min_sprint_rate := 0.0
@export var max_sprint_rate := 2.0

## How the sword trail is drawn along each swing's arc. EMBERS: flame
## wisps burning out into smoke, like a swung torch (SwordEmbers). RIBBON:
## the older flame ribbon. SILVER and ENCHANTED share a torn crescent.
enum TrailStyle { EMBERS, RIBBON, ENCHANTED, SILVER }
@export var trail_style := TrailStyle.SILVER:
	set(value):
		trail_style = value
		_apply_trail_style()

## Colour of the bright seams and blade aura in ENCHANTED mode.
@export_color_no_alpha var enchantment := Color.RED:
	set(value):
		enchantment = value
		_apply_trail_style()

## True while the player dashes (set by Player); plays the roll.
var dashing := false:
	set(value):
		if value and not dashing:
			_since_dash_end = 0.0
			# Roll straight along the dash, not while still turning towards it.
			_turn_offset = 0.0
			if is_inside_tree():
				_last_heading = _parent_yaw()
		dashing = value

## True while the player attacks; set through set_attack().
var attacking := false

## The way the player leapt in the special attack (set by Player).
var special_direction := Vector3.FORWARD
## True while the player does the special (jump) attack (set by Player).
var special_attacking := false:
	set(value):
		if value and not special_attacking:
			_ease_turns_for = ATTACK_TURN_EASE  # Ease into the aim, then follow.
			_special_time = 0.0
			_special_landed = false
		special_attacking = value

## The final travel tick clears charging before the next tick consumes
## buffered input. Hold the pose through that gap instead of starting
## a long fade to locomotion that would hide the next action.
var _since_charge_end := INF
## True while the player charges (set by Player); holds the charge pose.
var charging := false:
	set(value):
		if value and not charging:
			# Charge straight along its direction, not while still turning.
			_turn_offset = 0.0
			if is_inside_tree():
				_last_heading = _parent_yaw()
		charging = value

signal slam_landed

const RING_SHADER := preload("res://assets/shaders/player_ring.gdshader")
const BLEND_PARAM := &"parameters/Locomotion/blend_position"
const SPRINT_RATE_PARAM := &"parameters/Locomotion/Sprint/Rate/scale"
const ROLL_RATE_PARAM := &"parameters/Dash/Rate/scale"
const ATTACK_RATE_PARAM := &"parameters/Attack/Rate/scale"
const ATTACK_SELECT_PARAM := &"parameters/Attack/Select/transition_request"
const IDLE_SELECT_PARAM := &"parameters/Locomotion/Idle/Select/transition_request"
const SPECIAL_RATE_PARAM := &"parameters/Special/Rate/scale"
const SPECIAL_CONDITION := &"parameters/conditions/special"
const SPECIAL_DONE_CONDITION := &"parameters/conditions/special_done"
const ATTACK_CONDITION := &"parameters/conditions/attack"
const ATTACK_DONE_CONDITION := &"parameters/conditions/attack_done"
const DASH_CONDITION := &"parameters/conditions/dash"
const CHARGE_CONDITION := &"parameters/conditions/charge"
const CHARGE_DONE_CONDITION := &"parameters/conditions/charge_done"
const RECOVERED_CONDITION := &"parameters/conditions/recovered"
## Animation libraries are prefixed with their name ("sword/run").
const SWORD_LIBRARY := "sword/"
## Sample rate of the "root_motion" paths (set by the library build script).
const ROOT_MOTION_FPS := 30.0
## After a dash, moving faster than this (m/s) means the player is running
## again, so the get-up part of the roll is skipped.
const RECOVER_SPEED := 1.5
## Ignore speed for this long after a dash ends (s): the measured speed is
## still falling from the dash itself.
const RECOVER_GRACE := 0.12
## The roll counts as finished this close to its clip's end (s of clip time).
const ROLL_END_MARGIN := 0.03
## At the start of an attack, turns of the player's facing (towards the aim)
## are eased for this long (s); after that they come from the attack's own
## turn (root rotation) and are followed exactly, so the feet don't twist.
const ATTACK_TURN_EASE := 0.06
## A jump bigger than this in one frame (metres) is a teleport, not movement.
const TELEPORT_DISTANCE := 2.0

@onready var _tree: AnimationTree = $AnimationTree
@onready var _warrior := get_node_or_null("../..") as Player
@onready var _body: Node3D = $Body
@onready var _color_ring: MeshInstance3D = $ColorRing
@onready var _sword_fx: SwordFx = $SwordFx
@onready var _charge_fx: ChargeFx = $ChargeFx
@onready var _charge_ghosts: ChargeGhosts = $ChargeGhosts
@onready var _charge_dust: DustPuffs = $ChargeDust
@onready var _ground_cracks: GroundCracks = $GroundCracks
@onready var _impact_sparks: ImpactSparks = $ImpactSparks
@onready var _impact_dust: DustPuffs = $ImpactDust

## Ground speed of the Sprint clip at this model's size (m/s).
var _sprint_ground_speed := 1.0
var _last_position := Vector3.ZERO
var _has_last_position := false
## Measured ground speed, lightly filtered (m/s).
var _speed := 0.0
## Speed used for the blend, eased so starting and stopping don't pop.
var _blend_value := 0.0
## How far the body is still turned from the player's facing (radians);
## eases to 0, so sudden facing changes turn the body smoothly.
var _turn_offset := 0.0
## The player's facing last frame (radians), to see how much it turned.
var _last_heading := 0.0
## Time left (s) in which facing turns are eased even while attacking.
var _ease_turns_for := 0.0
## Time since the last dash ended (s).
var _since_dash_end := INF
## Attack clip names, in the order of the Attack selector's inputs (the
## index Player's simulation picks).
var _attack_clips: PackedStringArray = []
## Player's attack_duration (see configure_attack()).
var _attack_duration := 1.0
## attack_count of the attack the model is showing (a new count = new swing).
var _shown_attack_count := -1
## The swing being shown, for the sword effects: its clip, how far into it
## (s of clip time) and how fast it plays.
var _swing_clip := &""
var _swing_time := 0.0
var _swing_rate := 1.0

## Gain for all primary swings (dB). The spin samples already have a 2 dB lift.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var swing_volume_db := 0.0
## Probability per forehand or backhand, including misses (%).
@export_range(0, 100, 1, "suffix:%") var slash_exertion_chance := 35
## Probability per low or high spin (%).
@export_range(0, 100, 1, "suffix:%") var spin_exertion_chance := 85
## Voice gain independent of the blade and enemy impacts (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var exertion_volume_db := 0.0
## How early to start the voice before the blade sweep, limited by wind-up (s).
@export_range(0.0, 0.2, 0.005, "suffix:s") var exertion_lead := 0.08
var _voice: AudioStreamPlayer3D
var _slash_voice: AudioStreamRandomizer
var _spin_voice: AudioStreamRandomizer
@export_range(0, 100, 1, "suffix:%") var small_pain_chance := 65
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var pain_volume_db := 0.0
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var death_volume_db := 0.0
@export_range(0.0, 0.25, 0.005, "suffix:s") var reaction_delay := 0.065
var _hurt_voice: AudioStreamPlayer3D
var _small_pain: AudioStreamRandomizer
var _heavy_pain: AudioStreamRandomizer
var _death_voice: AudioStreamRandomizer
var _fallen := false
## Leather, gear and stone gain per roll (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var roll_volume_db := 0.0
## Chance of adding a breath to each roll (%).
@export_range(0, 100, 1, "suffix:%") var roll_exertion_chance := 40
## Roll breath gain (dB). The samples already sit 4 dB below roll movement.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var roll_exertion_volume_db := 0.0
var _roll_audio: AudioStreamPlayer3D
var _roll_voice: AudioStreamPlayer3D
var _showing_roll := false
## Stone boot gain (dB). Keep the rapid stride well below sword movement.
@export_range(-60.0, 0.0, 0.5, "suffix:dB") var footstep_volume_db := -9.0
var _footstep: AudioStreamPlayer3D
var _leg_skeleton: Skeleton3D
var _left_foot: int
var _right_foot: int
var _planted_side := 0
## Ignore small ankle differences in idle and crossing poses (skeleton space).
const STEP_HEIGHT_GAP := 0.045
## Direction reversals can swap the lower foot twice within one stride.
const MIN_STEP_INTERVAL := 0.13 # Seconds, below the fastest sprint interval.
## Gain for the Charge launch and rush (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var charge_volume_db := 0.0
## Gain for the exertion on every launch (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var charge_exertion_volume_db := 0.0
## Gain for bracing against a wall or blocking enemy (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var charge_stop_volume_db := 0.0
var _charge_rush: AudioStreamPlayer3D
var _charge_voice: AudioStreamPlayer3D
var _charge_stop: AudioStreamPlayer3D
var _last_charge_cooldown := 0.0
var _charge_in_flight := false
## Takeoff, air and overhead blade gain (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var slam_flight_volume_db := 0.0
## Ground Slam exertion gain (dB). Each take includes its downswing lead-in.
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var slam_exertion_volume_db := 0.0
## Ground contact, fractures and debris gain (dB).
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var slam_landing_volume_db := 0.0
var _slam_flight: AudioStreamPlayer3D
var _slam_voice: AudioStreamPlayer3D
var _slam_landing: AudioStreamPlayer3D
var _showing_slam := false
var _slam_contact_pending := false
var _swing_audio: AudioStreamPlayer3D
var _swing_sounds: Dictionary[StringName, AudioStreamRandomizer] = {}
const SWING_SAMPLES := {
	&"attack_slash_1": [
		preload("res://assets/audio/warrior/forehand_1.wav"),
		preload("res://assets/audio/warrior/forehand_2.wav"),
		preload("res://assets/audio/warrior/forehand_3.wav"),
	],
	&"attack_slash_2": [
		preload("res://assets/audio/warrior/backhand_1.wav"),
		preload("res://assets/audio/warrior/backhand_2.wav"),
		preload("res://assets/audio/warrior/backhand_3.wav"),
	],
	&"attack_spin_low": [
		preload("res://assets/audio/warrior/spin_low_1.wav"),
		preload("res://assets/audio/warrior/spin_low_2.wav"),
	],
	&"attack_spin_high": [
		preload("res://assets/audio/warrior/spin_high_1.wav"),
		preload("res://assets/audio/warrior/spin_high_2.wav"),
	],
}
## How far into the special attack (s of clip time) and how fast it plays.
var _special_time := 0.0
var _special_rate := 1.0
## Radius (m) of the special attack's landing hit (sizes its ground cracks).
var _special_radius := 3.0
## How far (m) ahead of the player the landing hit is centred.
var _special_offset := 1.0
## The special attack's blade has struck the floor (its effects are out).
var _special_landed := false
## The special attack's clip (without the library prefix), for SwordArcs.
var _special_clip := &""
## The sword trail's arc burning now (SwordArcs; empty: none) and how far
## into its clip (s of clip time).
var _arc := {}
var _arc_time := 0.0
## The ember trail (see trail_style).
var _embers: SwordEmbers
var _reaction: HitReaction
## Playback multiplier and additive rotation weights. Keep less recoil during actions.
@export_range(0.5, 4.0) var hit_reaction_speed := 1.35
@export_range(0.0, 1.5) var hit_reaction_strength := 1.15
@export_range(0.0, 1.5) var hit_reaction_action_strength := 0.7
## Idle clip names and the one playing, how long it has played and lasts.
var _idle_clips: PackedStringArray = []
var _idle_index := 0
var _idle_time := 0.0
var _idle_length := 1.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		# Dedicated server: nobody looks at it.
		_tree.active = false
		set_process(false)
		return
	_install_slash_legs()
	_setup_action_audio()
	_sprint_ground_speed = _clip_ground_speed(_clip_of(&"Locomotion/Sprint")) * run_stride_correction
	_last_heading = _parent_yaw()
	_idle_clips = _selector_inputs(&"Locomotion/Idle")
	_play_idle(randi() % _idle_clips.size())
	_special_clip = StringName(String(_clip_of(&"Special")).trim_prefix(SWORD_LIBRARY))
	# The trail follows the swing's clean arc, not the blade itself.
	_sword_fx.edges = _arc_edges
	_embers = SwordEmbers.new()
	_embers.name = &"SwordEmbers"
	add_child(_embers)
	_apply_trail_style()
	_reaction = HitReaction.new()
	_body.get_node("%GeneralSkeleton").add_child(_reaction)
	_reaction.setup(_tree.get_animation(&"sword/reaction_hit_small"))


## Clone the graph before wiring in per-model nodes. Other Warriors and
## the headless simulation still read the original selector and timings.
func _install_slash_legs() -> void:
	var states: AnimationNodeStateMachine = _tree.tree_root.duplicate()
	var attack: AnimationNodeBlendTree = states.get_node(&"Attack").duplicate()
	_legs = DirectionalLocomotion.new()
	var blend := AnimationNodeBlend2.new()
	blend.filter_enabled = true
	for bone in ["Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
			"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]:
		blend.set_filter_path(NodePath("%GeneralSkeleton:" + bone), true)
	attack.add_node(&"Legs", _legs)
	attack.add_node(&"Stride", blend)
	attack.disconnect_node(&"output", 0)
	attack.connect_node(&"Stride", 0, &"Rate")
	attack.connect_node(&"Stride", 1, &"Legs")
	attack.connect_node(&"output", 0, &"Stride")
	states.replace_node(&"Attack", attack)
	_tree.tree_root = states
	_twist = SlashTwist.new()
	_body.get_node("%GeneralSkeleton").add_child(_twist)


func react_to_hit() -> void:
	if _reaction:
		_reaction.elapsed = 0.0
		_reaction.active = true


func queue_pain(pain: Player.Pain) -> void:
	if _fallen or not _hurt_voice:
		return
	if pain == Player.Pain.SMALL and randi_range(1, 100) > small_pain_chance:
		return
	get_tree().create_timer(_reaction_delay()).timeout.connect(_play_pain.bind(pain))


## Match the client delay on the enemy's contact sound.
func _reaction_delay() -> float:
	var delay := reaction_delay
	if not multiplayer.is_server():
		delay += EnemyBody.SYNC_DELAY_TICKS / Engine.physics_ticks_per_second
	return delay


func _play_pain(pain: Player.Pain) -> void:
	if _fallen:
		return
	_hurt_voice.stream = _heavy_pain if pain == Player.Pain.HEAVY else _small_pain
	_hurt_voice.volume_db = pain_volume_db
	_hurt_voice.play()


func die(index: int, already_dead: bool) -> void:
	if not _reaction:
		return
	_fallen = true
	for voice: AudioStreamPlayer3D in [_voice, _roll_voice, _charge_voice, _slam_voice, _hurt_voice]:
		voice.stop()
	if not already_dead:
		_hurt_voice.stream = _death_voice
		_hurt_voice.volume_db = death_volume_db
		get_tree().create_timer(_reaction_delay()).timeout.connect(_hurt_voice.play)
	_reaction.active = false
	_twist.active = false
	set_process(false)
	rotation.y = 0.0
	_color_ring.hide()
	_arc = {}
	_burn_trail(true)
	_charge_fx.set_active(false)
	_charge_ghosts.set_active(false)
	_charge_dust.set_active(false)
	_slam_flight.stop()
	var playback: AnimationNodeStateMachinePlayback = _tree.get(&"parameters/playback")
	var state := StringName("Death%d" % index)
	if already_dead or not playback.is_playing():
		playback.start(state)
	else:
		playback.travel(state)
	if already_dead:
		_tree.advance(0.0)
		_tree.advance(_tree.get_animation("sword/death_%d" % index).length)


## Strafe hips can point almost sideways. Restore the authored upper-body
## orientation so the sword follows its baked arc even while backing away.
class SlashTwist extends SkeletonModifier3D:
	var clip: Animation
	var track: int
	var time := 0.0
	var weight := 0.0
	var previous := Quaternion.IDENTITY
	var blend_time := 0.0
	var hips: int
	var spine: int

	func _ready() -> void:
		hips = get_skeleton().find_bone("Hips")
		spine = get_skeleton().find_bone("Spine")

	func start(animation: Animation) -> void:
		if clip and weight > 0.0:
			previous = clip.rotation_track_interpolate(track, time)
			blend_time = 0.12 # Attack/Select crossfade (s).
		else:
			blend_time = 0.0
		clip = animation
		track = clip.find_track(^"%GeneralSkeleton:Hips", Animation.TYPE_ROTATION_3D)

	func _process_modification_with_delta(delta: float) -> void:
		if weight <= 0.0 or not clip:
			return
		var skeleton := get_skeleton()
		var current := skeleton.get_bone_pose_rotation(hips)
		var authored := clip.rotation_track_interpolate(track, time)
		if blend_time > 0.0:
			blend_time = maxf(0.0, blend_time - delta)
			authored = previous.slerp(authored, 1.0 - blend_time / 0.12)
		var correction := current.inverse() * current.slerp(authored, weight)
		skeleton.set_bone_pose_rotation(spine, correction * skeleton.get_bone_pose_rotation(spine))


## Apply rotation differences from the clip's first frame after the action pose.
## SkeletonModifier3D restores the original pose each frame so offsets never accumulate.
class HitReaction extends SkeletonModifier3D:
	var clip: Animation
	var elapsed := 0.0
	var tracks: Dictionary[int, int] = {}
	var speed: float
	var strength: float

	func setup(animation: Animation) -> void:
		active = false
		clip = animation
		for bone in ["Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder"]:
			var track := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
			var index := get_skeleton().find_bone(bone)
			if track >= 0 and index >= 0:
				tracks[track] = index

	func _process_modification_with_delta(delta: float) -> void:
		elapsed += delta * speed
		if elapsed >= clip.length:
			active = false
			return
		var weight := strength * smoothstep(0.0, 0.08, elapsed) * (1.0 - smoothstep(0.32, 0.68, elapsed))
		var skeleton := get_skeleton()
		for track in tracks:
			var bone := tracks[track]
			var start := clip.rotation_track_interpolate(track, 0.0)
			var offset := start.inverse() * clip.rotation_track_interpolate(track, elapsed)
			var pose := skeleton.get_bone_pose_rotation(bone)
			skeleton.set_bone_pose_rotation(bone, pose * Quaternion.IDENTITY.slerp(offset, weight))


## Fits the roll to the player's dash: the whole clip plays over `duration`
## seconds while Player moves the player along its path (get_dash_root_motion()),
## so the roll ends standing and facing forward exactly when the dash ends.
func configure_dash(duration: float) -> void:
	_tree.set(ROLL_RATE_PARAM, get_dash_length() / duration)


## Length (s, at speed 1) of the dash roll clip.
func get_dash_length() -> float:
	return _tree.get_animation(_clip_of(&"Dash")).length


## The dash roll's root motion (see get_root_motion()).
func get_dash_root_motion() -> PackedVector2Array:
	return get_root_motion(_clip_of(&"Dash"))


## Names of the attack clips Player's simulation picks from, in selector
## order (the index it passes to set_attack()). Works on the dedicated server
## too, like the other get_attack_* functions.
func get_attack_clips() -> PackedStringArray:
	_attack_clips = _selector_inputs(&"Attack")
	return _attack_clips.duplicate()


## When each attack clip's last hit is done (s of clip time, "strike_end"
## metadata from the library build; the clip's end if missing), in selector
## order. A combo chains into the next attack from there.
func get_attack_strike_ends() -> PackedFloat32Array:
	var ends := PackedFloat32Array()
	for clip in get_attack_clips():
		var animation := _tree.get_animation(SWORD_LIBRARY + clip)
		ends.append(animation.get_meta(&"strike_end", animation.length))
	return ends


## Root rotation of each attack clip, in selector order (see get_root_yaw()).
func get_attack_root_yaws() -> Array[PackedFloat32Array]:
	var yaws: Array[PackedFloat32Array] = []
	for clip in get_attack_clips():
		yaws.append(get_root_yaw(SWORD_LIBRARY + clip))
	return yaws


## How a clip turns the character around the vertical axis (radians from its
## start, + = towards its left), sampled at ROOT_MOTION_FPS of clip time. The
## library build takes the turn out of clips that end facing another way and
## stores it here, so Player turns the player with it. Empty for other clips.
func get_root_yaw(clip: StringName) -> PackedFloat32Array:
	return _tree.get_animation(clip).get_meta(&"root_yaw", PackedFloat32Array())


## Lengths (s, at speed 1) of the attack clips, in selector order.
func get_attack_lengths() -> PackedFloat32Array:
	_attack_clips = _selector_inputs(&"Attack")
	var lengths := PackedFloat32Array()
	for clip in _attack_clips:
		lengths.append(_tree.get_animation(SWORD_LIBRARY + clip).length)
	return lengths


## Root motion of each attack clip, in selector order (see get_root_motion()).
func get_attack_root_motions() -> Array[PackedVector2Array]:
	if _attack_clips.is_empty():
		_attack_clips = _selector_inputs(&"Attack")
	var paths: Array[PackedVector2Array] = []
	for clip in _attack_clips:
		paths.append(get_root_motion(SWORD_LIBRARY + clip))
	return paths


## The horizontal path a clip's hips take, as offsets (m, on this body) from
## where they start: x = to the character's left, y = forward. Sampled at
## ROOT_MOTION_FPS of clip time. The library build pins the hips in the clip
## and stores this path instead, so Player moves the player along it and the
## steps and lunges really move the warrior. Empty for clips without it.
func get_root_motion(clip: StringName) -> PackedVector2Array:
	var animation := _tree.get_animation(clip)
	var path: PackedVector2Array = animation.get_meta(&"root_motion", PackedVector2Array())
	var skeleton: Skeleton3D = _body.get_node("%GeneralSkeleton")
	var scale := skeleton.motion_scale * _body.scale.y
	var scaled := PackedVector2Array()
	for offset in path:
		scaled.append(offset * scale)
	return scaled


## Plays every attack stretched to last `duration` seconds (Player's
## attack_duration), in step with the simulation.
func configure_attack(duration: float) -> void:
	_attack_duration = maxf(duration, 0.01)


## Length (s, at speed 1) of the special attack clip, for Player's
## simulation. Works on the dedicated server too.
func get_special_length() -> float:
	return _tree.get_animation(_clip_of(&"Special")).length


## When the special attack has landed and its hit is done (s of clip time,
## "strike_end"); from then on a dash may cancel it.
func get_special_strike_end() -> float:
	var animation := _tree.get_animation(_clip_of(&"Special"))
	return animation.get_meta(&"strike_end", animation.length)


## The special attack's root motion (see get_root_motion()).
func get_special_root_motion() -> PackedVector2Array:
	return get_root_motion(_clip_of(&"Special"))


## The special attack's root rotation (see get_root_yaw()).
func get_special_root_yaw() -> PackedFloat32Array:
	return get_root_yaw(_clip_of(&"Special"))


## Plays the special attack at `speed` (Player's special_attack_speed); its
## landing hit reaches `radius` (m, special_attack_distance) around a point
## `offset` (m, special_attack_offset) ahead of the player.
func configure_special(speed: float, radius: float, offset: float) -> void:
	_special_rate = speed
	_special_radius = radius
	_special_offset = offset
	_tree.set(SPECIAL_RATE_PARAM, speed)


## Shows the player's attack state: `index` = which attack clip, `count` =
## how many attacks the player has started (a new value = a new swing, also
## when one attack chains straight into the next).
func set_attack(is_attacking: bool, index: int, count: int) -> void:
	attacking = is_attacking
	# Only a count above the highest shown is a new swing: a server correction
	# rewinds the count and replays inputs back up to it, which must not
	# restart the animation.
	if not is_attacking or count <= _shown_attack_count:
		return
	_shown_attack_count = count
	if _attack_clips.is_empty():
		_attack_clips = _selector_inputs(&"Attack")
	var clip := _attack_clips[posmod(index, _attack_clips.size())]
	_tree.set(ATTACK_SELECT_PARAM, clip)
	_swing_rate = _tree.get_animation(SWORD_LIBRARY + clip).length / _attack_duration
	_tree.set(ATTACK_RATE_PARAM, _swing_rate)
	_ease_turns_for = ATTACK_TURN_EASE  # Ease into the aim, then follow.
	_swing_clip = StringName(clip)
	if _twist:
		_twist.start(_tree.get_animation(SWORD_LIBRARY + clip))
	# The clip starts playing a physics tick later (the tree's switch).
	_swing_time = -_swing_rate / Engine.physics_ticks_per_second


## Shows the player's color as a ring at the feet (the textured body stays
## as painted), drawn like the enemy telegraphs' rim with a clear
## inside (player_ring.gdshader).
func set_color(color: Color) -> void:
	var material := ShaderMaterial.new()
	material.shader = RING_SHADER
	material.set_shader_parameter(&"colour", color)
	material.set_shader_parameter(&"opacity", ring_opacity)
	_color_ring.material_override = material


## Player shows the ring only while another player is in the arena. A fallen
## player's ring stays hidden.
func set_ring_visible(shown: bool) -> void:
	_color_ring.visible = shown and not _fallen


func _process(delta: float) -> void:
	_reaction.speed = hit_reaction_speed
	var in_action := attacking or charging or dashing or special_attacking
	_reaction.strength = hit_reaction_action_strength if in_action else hit_reaction_strength
	if delta <= 0.0:
		return
	_update_speed(delta)
	_update_facing(delta)
	_update_animation(delta)
	_update_footsteps()
	_update_sword_fx(delta)
	_twist.time = maxf(0.0, _swing_time)
	_twist.weight = _leg_weight if attacking else 0.0
	# Charge draws the selected sword wake alongside its ghosts and dust.
	_charge_fx.set_active(charging)
	_charge_ghosts.set_active(charging)
	_charge_dust.set_active(charging)
	_update_charge_audio()


## Where the impact's dust starts: within this part of the landing hit's
## radius around its centre.
const IMPACT_DUST_AREA := 0.3

## Burns the sword trail along the current swing's arc while it's in one of
## its trail windows (SwordArcs: around each hit, and the special attack's
## downswing), and sets off the special attack's impact as its downswing
## ends on the floor.
func _update_sword_fx(delta: float) -> void:
	# Check the rendered transition after prediction replay, never in the setter.
	if special_attacking and not _showing_slam:
		_slam_contact_pending = true
		_slam_flight.volume_db = slam_flight_volume_db
		_slam_voice.volume_db = slam_exertion_volume_db
		_slam_flight.play()
		_slam_voice.play()
	_showing_slam = special_attacking
	if special_attacking:
		_special_time += delta * _special_rate
		_arc = SwordArcs.burning(_special_clip, _special_time)
		_arc_time = _special_time
		var arcs := SwordArcs.arcs_for(_special_clip)
		if not _special_landed and not arcs.is_empty() and _special_time >= arcs[0].to:
			_special_landed = true
			slam_landed.emit()
			# The blade strikes the floor: crack it around the landing hit,
			# centred like the hit, ahead of the player (where it's drawn),
			# and throw sparks and a cloud of dust up out of it.
			var impact := _slam_position()
			_play_slam_landing(impact)
			_ground_cracks.burst(impact, _special_radius)
			_impact_sparks.burst(impact)
			_impact_dust.burst(impact, _special_radius * IMPACT_DUST_AREA)
		# Seen from behind or in front, the overhead arc is almost edge-on to
		# the camera, which the ribbon's fold limit takes for a very tight
		# turn and narrows the trail; keep its full width instead.
		_burn_trail(false)
		return
	# A buffered action can skip the contact frame at low render rates.
	if _slam_contact_pending:
		_play_slam_landing(_slam_position())
	if not attacking or _swing_clip == &"":
		_arc = {}
		_burn_trail(true)
		return
	var previous_time := _swing_time
	_swing_time += delta * _swing_rate
	var arcs := SwordArcs.arcs_for(_swing_clip)
	if not arcs.is_empty():
		var sweep_at: float = arcs[0].from
		var voice_at := maxf(0.0, sweep_at - exertion_lead * _swing_rate)
		if previous_time < voice_at and _swing_time >= voice_at:
			_try_exertion()
		if previous_time < sweep_at and _swing_time >= sweep_at:
			_swing_audio.volume_db = swing_volume_db
			_swing_audio.stream = _swing_sounds[_swing_clip]
			_swing_audio.play()
	_arc = SwordArcs.burning(_swing_clip, _swing_time)
	_arc_time = _swing_time
	_burn_trail(true)


func _slam_position() -> Vector3:
	var ahead := Vector3(special_direction.x, 0.0, special_direction.z).normalized()
	var centre := get_parent_node_3d().get_global_transform_interpolated().origin + ahead * _special_offset
	return Vector3(centre.x, _body.global_position.y, centre.z)


func _play_slam_landing(impact: Vector3) -> void:
	if not _slam_contact_pending:
		return
	_slam_contact_pending = false
	_slam_landing.global_position = impact
	_slam_landing.volume_db = slam_landing_volume_db
	_slam_landing.play()


## Keep randomizer history per Warrior and sound pool so consecutive uses differ.
func _setup_action_audio() -> void:
	_hurt_voice = _audio_player(&"WarriorReaction")
	_hurt_voice.position.y = 0.65
	_small_pain = _sample_pool([
		preload("res://assets/audio/warrior/pain_small_1.wav"),
		preload("res://assets/audio/warrior/pain_small_2.wav"),
	])
	_heavy_pain = _sample_pool([
		preload("res://assets/audio/warrior/pain_heavy_1.wav"),
		preload("res://assets/audio/warrior/pain_heavy_2.wav"),
	])
	_death_voice = _sample_pool([
		preload("res://assets/audio/warrior/death_1.wav"),
		preload("res://assets/audio/warrior/death_2.wav"),
	])
	_leg_skeleton = _body.get_node("%GeneralSkeleton")
	_left_foot = _leg_skeleton.find_bone(&"LeftFoot")
	_right_foot = _leg_skeleton.find_bone(&"RightFoot")
	_footstep = _audio_player(&"StoneStep")
	var steps := _sample_pool([
		preload("res://assets/audio/warrior/step_stone_c.wav"),
		preload("res://assets/audio/warrior/step_stone_c2.wav"),
		preload("res://assets/audio/warrior/step_stone_c3.wav"),
		preload("res://assets/audio/warrior/step_stone_c4.wav"),
		preload("res://assets/audio/warrior/step_stone_c5.wav"),
		preload("res://assets/audio/warrior/step_stone_c6.wav"),
	])
	steps.random_pitch = 1.025
	steps.random_volume_offset_db = 0.75
	_footstep.stream = steps
	_slam_flight = _audio_player(&"SlamFlight")
	_slam_flight.stream = preload("res://assets/audio/warrior/slam_flight.wav")
	_slam_voice = _audio_player(&"SlamExertion")
	_slam_voice.stream = _sample_pool([
		preload("res://assets/audio/warrior/slam_g1.wav"),
		preload("res://assets/audio/warrior/slam_g2.wav"),
		preload("res://assets/audio/warrior/slam_g3.wav"),
	])
	_slam_landing = _audio_player(&"SlamLanding")
	_slam_landing.top_level = true
	_slam_landing.stream = preload("res://assets/audio/warrior/slam_landing.wav")
	_charge_rush = _audio_player(&"ChargeRush")
	_charge_rush.stream = _sample_pool([
		preload("res://assets/audio/warrior/charge_d1.wav"),
		preload("res://assets/audio/warrior/charge_d2.wav"),
		preload("res://assets/audio/warrior/charge_d3.wav"),
	])
	_charge_voice = _audio_player(&"ChargeExertion")
	_charge_voice.stream = _sample_pool([
		preload("res://assets/audio/warrior/charge_c1.wav"),
		preload("res://assets/audio/warrior/charge_c2.wav"),
	])
	_charge_stop = _audio_player(&"ChargeStop")
	_charge_stop.stream = preload("res://assets/audio/warrior/charge_s2.wav")
	_roll_audio = _audio_player(&"RollAudio")
	_roll_audio.stream = _sample_pool([
		preload("res://assets/audio/warrior/roll_d1.wav"),
		preload("res://assets/audio/warrior/roll_d2.wav"),
		preload("res://assets/audio/warrior/roll_d3.wav"),
	])
	_roll_voice = _audio_player(&"RollExertionAudio")
	_roll_voice.stream = _sample_pool([
		preload("res://assets/audio/warrior/roll_r1.wav"),
		preload("res://assets/audio/warrior/roll_r2.wav"),
	])
	_swing_audio = _audio_player(&"SwingAudio")
	_voice = _audio_player(&"ExertionAudio")
	for clip: StringName in SWING_SAMPLES:
		_swing_sounds[clip] = _sample_pool(SWING_SAMPLES[clip])
	_slash_voice = _sample_pool([
		preload("res://assets/audio/warrior/exert_d1.wav"),
		preload("res://assets/audio/warrior/exert_d2.wav"),
		preload("res://assets/audio/warrior/exert_d3.wav"),
		preload("res://assets/audio/warrior/exert_d4.wav"),
	])
	_spin_voice = _sample_pool([
		preload("res://assets/audio/warrior/exert_f1.wav"),
		preload("res://assets/audio/warrior/exert_f3.wav"),
	])


func _audio_player(node_name: StringName) -> AudioStreamPlayer3D:
	var audio := AudioStreamPlayer3D.new()
	audio.name = node_name
	audio.unit_size = 32.0  # Camera sits about 33 m from the local player.
	audio.max_db = 0.0
	add_child(audio)
	return audio


func _sample_pool(samples: Array) -> AudioStreamRandomizer:
	var sounds := AudioStreamRandomizer.new()
	sounds.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for sample: AudioStream in samples:
		sounds.add_stream(-1, sample)
	return sounds


func _try_exertion() -> void:
	var spin := Player.FINISHERS.has(_swing_clip)
	var chance := spin_exertion_chance if spin else slash_exertion_chance
	if randi_range(1, 100) <= chance:
		_voice.volume_db = exertion_volume_db
		_voice.stream = _spin_voice if spin else _slash_voice
		_voice.play()


## Wait for the opposite foot to take the weight before playing another step.
## Track the planted side even when action audio takes over, to avoid a
## phantom step when a roll or landing blends back to locomotion.
func _update_footsteps() -> void:
	if _left_foot < 0 or _right_foot < 0:
		return
	var left := _leg_skeleton.get_bone_global_pose(_left_foot).origin.y
	var right := _leg_skeleton.get_bone_global_pose(_right_foot).origin.y
	if absf(left - right) < STEP_HEIGHT_GAP:
		return
	var side := -1 if left < right else 1
	if side == _planted_side:
		return
	_planted_side = side
	if _speed < 1.0 or dashing or _showing_roll or charging or special_attacking:
		return
	if attacking and (not steering_slash or Player.FINISHERS.has(_swing_clip)):
		return
	if _footstep.playing and _footstep.get_playback_position() < MIN_STEP_INTERVAL:
		return
	_footstep.volume_db = footstep_volume_db
	_footstep.play()


func _play_roll_audio() -> void:
	_roll_audio.volume_db = roll_volume_db
	_roll_audio.play()
	if randi_range(1, 100) <= roll_exertion_chance:
		_roll_voice.volume_db = roll_exertion_volume_db
		_roll_voice.play()


## A cooldown reset catches even a one-tick block. Ignore small corrections
## and stale cooldowns when another Warrior first becomes visible.
func _update_charge_audio() -> void:
	if not _warrior:
		return
	var remaining := _warrior.charge_cooldown_left
	var reset := remaining - _last_charge_cooldown > _warrior.charge_cooldown * 0.5
	_last_charge_cooldown = remaining
	var elapsed := _warrior.charge_cooldown - remaining
	var fresh := reset and elapsed <= _warrior.charge_distance / _warrior.charge_speed
	if not _charge_in_flight and (charging or fresh):
		_charge_in_flight = true
		_charge_rush.volume_db = charge_volume_db
		_charge_rush.play()
		_charge_voice.volume_db = charge_exertion_volume_db
		_charge_voice.play()
	if _charge_in_flight and not charging:
		_charge_in_flight = false
		if _warrior.charge_travelled < _warrior.charge_distance - 0.001:
			# Cut the rush over 20 ms as in the audition. Let the breath finish.
			create_tween().tween_property(_charge_rush, "volume_db", -60.0, 0.02)
			_charge_stop.volume_db = charge_stop_volume_db
			_charge_stop.play()


func _apply_trail_style() -> void:
	if not _embers:
		return
	_embers.emitting = trail_style == TrailStyle.EMBERS
	var silver := trail_style == TrailStyle.SILVER
	var use_arc := silver or trail_style == TrailStyle.ENCHANTED
	var tint := Color.WHITE if silver else enchantment
	_sword_fx.configure_arc(use_arc, tint, silver)
	_charge_fx.configure_trail(use_arc, tint, silver)


## Draw the selected trail along the active swing.
## `limit_folds`: the ribbon's (see SwordFx).
func _burn_trail(limit_folds: bool) -> void:
	var burning := not _arc.is_empty()
	if burning:
		_sword_fx.limit_folds = limit_folds
	_sword_fx.set_active(burning and trail_style != TrailStyle.EMBERS)
	if burning and trail_style == TrailStyle.EMBERS:
		_embers.sweep(_arc_edges(), _arc.inner / _arc.outer)
	else:
		_embers.stop()


## The trail's inner and outer edge (world) on the arc burning now, where
## the model is drawn; empty when none burns.
func _arc_edges() -> PackedVector3Array:
	if _arc.is_empty():
		return PackedVector3Array()
	var place := get_global_transform_interpolated()
	var edges := SwordArcs.edges(_arc, _arc_time)
	return PackedVector3Array([place * edges[0], place * edges[1]])


func _update_speed(delta: float) -> void:
	# Where the player is drawn this frame (physics interpolation included).
	var position_now := get_parent_node_3d().get_global_transform_interpolated().origin
	position_now.y = 0.0
	var raw_speed := 0.0
	var travel := Vector3.ZERO
	if _has_last_position:
		var moved := position_now.distance_to(_last_position)
		if moved < TELEPORT_DISTANCE:
			raw_speed = moved / delta
			travel = (position_now - _last_position) / delta
	_draw_velocity = _draw_velocity.lerp(travel, 1.0 - exp(-30.0 * delta))
	_last_position = position_now
	_has_last_position = true
	# Frame times wobble; a very short filter keeps the rate from flickering.
	_speed = lerpf(_speed, raw_speed, 1.0 - exp(-30.0 * delta))


func _update_facing(delta: float) -> void:
	# The simulation turns the Pivot instantly; the body eases into sudden
	# turns (keeping its old heading for a moment and catching up). During an
	# attack, after its first moment, turns come from the attack's own turn
	# (root rotation) and are followed exactly instead.
	var heading := _parent_yaw()
	var turn := wrapf(heading - _last_heading, -PI, PI)
	_last_heading = heading
	_ease_turns_for -= delta
	var follow_exactly := (attacking or special_attacking) and _ease_turns_for <= 0.0
	if not follow_exactly:
		_turn_offset -= turn
	_turn_offset = wrapf(_turn_offset, -PI, PI) * exp(-turn_speed * delta)
	rotation.y = _turn_offset


func _update_animation(delta: float) -> void:
	var moving_slash := attacking and steering_slash and not Player.FINISHERS.has(_swing_clip)
	_leg_weight = move_toward(_leg_weight, 1.0 if moving_slash else 0.0, blend_speed * delta)
	_tree.set("parameters/Attack/Stride/blend_amount", _leg_weight)
	if _leg_weight > 0.0:
		var local := get_global_transform_interpolated().basis.inverse() * _draw_velocity
		_legs.update(_tree, Vector2(local.x, local.z), slash_speed, "parameters/Attack/Legs/")
	_blend_value = lerpf(_blend_value, _speed, 1.0 - exp(-blend_speed * delta))
	var sprint_weight := clampf(_blend_value / run_speed, 0.0, 1.0)
	_tree.set(BLEND_PARAM, sprint_weight)

	# Feet move at weight × clip speed × rate; pick the rate that makes that
	# equal the real speed. While idle and sprint are mixed this is an
	# approximation. When the player stops dead the rate drops to 0: the legs
	# settle into idle instead of running on the spot.
	var rate := 1.0
	if sprint_weight > 0.001:
		rate = _speed / (sprint_weight * _sprint_ground_speed)
	_tree.set(SPRINT_RATE_PARAM, clampf(rate, min_sprint_rate, max_sprint_rate))

	# Dash: into the roll when a dash starts; back to locomotion once the roll
	# clip has played to its end (standing, facing forward; the animation
	# starts a frame or two after the dash, so it ends a little after it too),
	# or earlier if the player is already running again.
	var playback: AnimationNodeStateMachinePlayback = _tree.get(&"parameters/playback")
	var rolling := playback.get_current_node() == &"Dash"
	if rolling and not _showing_roll:
		_play_roll_audio()
	_showing_roll = rolling
	_tree.set(DASH_CONDITION, dashing and not rolling)
	var recovered := false
	if not dashing:
		_since_dash_end += delta
		var roll_done := (playback.get_current_node() != &"Dash"
				or playback.get_current_play_position() >= get_dash_length() - ROLL_END_MARGIN)
		recovered = roll_done or (_since_dash_end > RECOVER_GRACE and _speed > RECOVER_SPEED)
	_tree.set(RECOVERED_CONDITION, recovered and not attacking and not special_attacking and not charging)

	# Attack: into the attack state while attacking (set_attack picks the
	# clip; a chained attack crossfades inside the state); back to locomotion
	# when it ends. Not while dashing: a dash that cancels the attack goes to
	# Dash instead.
	_tree.set(ATTACK_CONDITION, attacking and playback.get_current_node() != &"Attack")
	_tree.set(ATTACK_DONE_CONDITION, not attacking and not dashing and not special_attacking and not charging)

	# Only take the locomotion exit if no other action interrupted recovery.
	_tree.set(SPECIAL_CONDITION, special_attacking and playback.get_current_node() != &"Special")
	_tree.set(SPECIAL_DONE_CONDITION, not special_attacking and not dashing and not attacking and not charging)

	# Don't fade to locomotion while starting a buffered follow-up.
	_tree.set(CHARGE_CONDITION, charging and playback.get_current_node() != &"Charge")
	if charging:
		_since_charge_end = 0.0
	var may_exit := _since_charge_end >= 1.0 / Engine.physics_ticks_per_second
	_tree.set(CHARGE_DONE_CONDITION, may_exit and not attacking and not special_attacking and not dashing)
	if not charging:
		_since_charge_end += delta

	# Idles: when one has played through, cross-fade to a different one.
	if sprint_weight < 0.5 and playback.get_current_node() == &"Locomotion":
		_idle_time += delta
		if _idle_time >= _idle_length:
			_play_idle((_idle_index + 1 + randi() % (_idle_clips.size() - 1)) % _idle_clips.size())
	else:
		_idle_time = 0.0


func _play_idle(index: int) -> void:
	_idle_index = index
	_idle_time = 0.0
	_idle_length = _tree.get_animation(SWORD_LIBRARY + _idle_clips[index]).length
	_tree.set(IDLE_SELECT_PARAM, _idle_clips[index])


## Input names of the "Select" Transition node inside the tree node at `path`
## (e.g. "Attack" or "Locomotion/Idle").
func _selector_inputs(path: StringName) -> PackedStringArray:
	var select := _tree_node(path).get_node(&"Select") as AnimationNodeTransition
	var names := PackedStringArray()
	for i in select.input_count:
		names.append(select.get_input_name(i))
	return names


## Animation played by the "Clip" node inside the tree node at `path`.
func _clip_of(path: StringName) -> StringName:
	return (_tree_node(path).get_node(&"Clip") as AnimationNodeAnimation).animation


## A node of the tree by path, e.g. "Locomotion/Sprint".
func _tree_node(path: StringName) -> AnimationNode:
	var node: AnimationNode = _tree.tree_root
	for part in String(path).split("/"):
		if node is AnimationNodeStateMachine:
			node = (node as AnimationNodeStateMachine).get_node(part)
		elif node is AnimationNodeBlendSpace1D:
			var space := node as AnimationNodeBlendSpace1D
			for i in space.get_blend_point_count():
				if space.get_blend_point_name(i) == StringName(part):
					node = space.get_blend_point_node(i)
		elif node is AnimationNodeBlendTree:
			node = (node as AnimationNodeBlendTree).get_node(part)
	return node


## How fast a clip travels over the ground on this body (m/s), from the
## "root_velocity" metadata the library build script stores.
func _clip_ground_speed(clip: StringName) -> float:
	var animation := _tree.get_animation(clip)
	var velocity: Vector3 = animation.get_meta(&"root_velocity", Vector3.ZERO)
	var skeleton: Skeleton3D = _body.get_node("%GeneralSkeleton")
	return maxf(velocity.length() * skeleton.motion_scale * _body.scale.y, 0.01)


func _parent_yaw() -> float:
	return get_parent_node_3d().get_global_transform_interpolated().basis.get_euler().y
