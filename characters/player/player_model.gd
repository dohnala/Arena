class_name PlayerModel
extends Node3D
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
## The run's stride on this body relative to the clip's recorded travel
## speed. Retargeting scales movement by hip height, not leg length, so a body
## with different leg proportions strides a little differently; measured from
## the planted toe on the warrior (6.59 vs 6.28 m/s). Re-measure for a new body.
@export var run_stride_correction := 1.048
## Opacity of the player-color ring at the feet (0 = invisible, 1 = solid).
@export_range(0.0, 1.0) var ring_opacity := 0.6
## How quickly the body turns towards the movement direction (higher = snappier).
@export var turn_speed := 20.0
## How quickly the idle/sprint blend follows speed changes (higher = snappier).
## The movement itself accelerates, so this only needs to smooth out jitter.
@export var blend_speed := 40.0
## Limits on the sprint playback rate, so dashes and teleports don't make the
## legs spin.
@export var min_sprint_rate := 0.0
@export var max_sprint_rate := 2.0

## True while the player dashes (set by Player); plays the roll.
var dashing := false:
	set(value):
		if value and not dashing:
			_since_dash_end = 0.0
			# Roll straight along the dash, not while still turning towards it.
			if is_inside_tree():
				_yaw = _parent_yaw()
		dashing = value

## True while the player attacks; set through set_attack().
var attacking := false

const BLEND_PARAM := &"parameters/Locomotion/blend_position"
const SPRINT_RATE_PARAM := &"parameters/Locomotion/Sprint/Rate/scale"
const ROLL_RATE_PARAM := &"parameters/Dash/Rate/scale"
const ATTACK_RATE_PARAM := &"parameters/Attack/Rate/scale"
const ATTACK_SELECT_PARAM := &"parameters/Attack/Select/transition_request"
const IDLE_SELECT_PARAM := &"parameters/Locomotion/Idle/Select/transition_request"
const ATTACK_CONDITION := &"parameters/conditions/attack"
const ATTACK_DONE_CONDITION := &"parameters/conditions/attack_done"
const DASH_CONDITION := &"parameters/conditions/dash"
const RECOVERED_CONDITION := &"parameters/conditions/recovered"
## Animation libraries are prefixed with their name ("sword/run").
const SWORD_LIBRARY := "sword/"
## After a dash, moving faster than this (m/s) means the player is running
## again, so the get-up part of the roll is skipped.
const RECOVER_SPEED := 1.5
## Ignore speed for this long after a dash ends (s): the measured speed is
## still falling from the dash itself.
const RECOVER_GRACE := 0.12
## A jump bigger than this in one frame (metres) is a teleport, not movement.
const TELEPORT_DISTANCE := 2.0

@onready var _tree: AnimationTree = $AnimationTree
@onready var _body: Node3D = $Body
@onready var _color_ring: MeshInstance3D = $ColorRing

## Ground speed of the Sprint clip at this model's size (m/s).
var _sprint_ground_speed := 1.0
var _last_position := Vector3.ZERO
var _has_last_position := false
## Measured ground speed, lightly filtered (m/s).
var _speed := 0.0
## Speed used for the blend, eased so starting and stopping don't pop.
var _blend_value := 0.0
## World yaw the body currently faces (eases towards the parent's).
var _yaw := 0.0
## Time since the last dash ended (s).
var _since_dash_end := INF
## How long the roll's get-up part lasts at the dash playback rate (s).
var _getup_time := 0.0
## Attack clip names, in the order of the Attack selector's inputs (the
## index Player's simulation picks).
var _attack_clips: PackedStringArray = []
## attack_count of the attack the model is showing (a new count = new swing).
var _shown_attack_count := -1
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
	_sprint_ground_speed = _clip_ground_speed(_clip_of(&"Locomotion/Sprint")) * run_stride_correction
	_yaw = _parent_yaw()
	_idle_clips = _selector_inputs(&"Locomotion/Idle")
	_play_idle(randi() % _idle_clips.size())


## Fits the roll to the player's dash: plays it at the rate where the roll's
## own travel speed equals the dash speed, and warns if `distance` differs
## from how far the whole roll travels on this body (the difference would
## show as sliding).
func configure_dash(distance: float, duration: float) -> void:
	var clip := _clip_of(&"Dash")
	var animation := _tree.get_animation(clip)
	var clip_speed := _clip_ground_speed(clip)
	var rate := (distance / duration) / clip_speed
	var roll_distance := clip_speed * animation.length
	if absf(distance - roll_distance) > roll_distance * 0.15:
		push_warning("Dash distance %.2f m differs from the roll animation's %.2f m; the roll will slide." % [distance, roll_distance])
	_tree.set(ROLL_RATE_PARAM, rate)
	# Whatever is left of the roll after the dash ends.
	_getup_time = maxf(animation.length / rate - duration, 0.0)


## Lengths (s, at speed 1) of the attack clips Player's simulation picks from,
## in selector order. Works on the dedicated server too.
func get_attack_lengths() -> PackedFloat32Array:
	_attack_clips = _selector_inputs(&"Attack")
	var lengths := PackedFloat32Array()
	for clip in _attack_clips:
		lengths.append(_tree.get_animation(SWORD_LIBRARY + clip).length)
	return lengths


## Plays attacks at `speed` (Player's attack_speed), in step with the
## simulation.
func configure_attack(speed: float) -> void:
	_tree.set(ATTACK_RATE_PARAM, speed)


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
	_tree.set(ATTACK_SELECT_PARAM, _attack_clips[posmod(index, _attack_clips.size())])
	if is_inside_tree():
		_yaw = _parent_yaw()  # Strike straight ahead.


## Shows the player's color as a ring at the feet (the textured body stays
## as painted).
func set_color(color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Lets the floor show through so the ring reads as a marking, not an object.
	material.albedo_color = Color(color, ring_opacity)
	_color_ring.material_override = material


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_update_speed(delta)
	_update_facing(delta)
	_update_animation(delta)


func _update_speed(delta: float) -> void:
	# Where the player is drawn this frame (physics interpolation included).
	var position_now := get_parent_node_3d().get_global_transform_interpolated().origin
	position_now.y = 0.0
	var raw_speed := 0.0
	if _has_last_position:
		var moved := position_now.distance_to(_last_position)
		if moved < TELEPORT_DISTANCE:
			raw_speed = moved / delta
	_last_position = position_now
	_has_last_position = true
	# Frame times wobble; a very short filter keeps the rate from flickering.
	_speed = lerpf(_speed, raw_speed, 1.0 - exp(-30.0 * delta))


func _update_facing(delta: float) -> void:
	# The simulation turns the Pivot instantly; the body follows smoothly.
	var target := _parent_yaw()
	_yaw = lerp_angle(_yaw, target, 1.0 - exp(-turn_speed * delta))
	rotation.y = wrapf(_yaw - target, -PI, PI)


func _update_animation(delta: float) -> void:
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

	# Dash: into the roll when a dash starts; back to locomotion when the
	# player runs again, or once the roll has finished getting up.
	var playback: AnimationNodeStateMachinePlayback = _tree.get(&"parameters/playback")
	_tree.set(DASH_CONDITION, dashing and playback.get_current_node() != &"Dash")
	var recovered := false
	if not dashing:
		_since_dash_end += delta
		recovered = (_since_dash_end > RECOVER_GRACE and _speed > RECOVER_SPEED) or _since_dash_end >= _getup_time
	_tree.set(RECOVERED_CONDITION, recovered)

	# Attack: into the attack state while attacking (set_attack picks the
	# clip; a chained attack crossfades inside the state); back to locomotion
	# when it ends. Not while dashing: a dash that cancels the attack goes to
	# Dash instead.
	_tree.set(ATTACK_CONDITION, attacking and playback.get_current_node() != &"Attack")
	_tree.set(ATTACK_DONE_CONDITION, not attacking and not dashing)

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
