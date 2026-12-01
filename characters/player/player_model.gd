class_name PlayerModel
extends Node3D
## The player's visible body: the warrior model and its animations.
##
## Animations come from the Universal Animation Library, retargeted at import:
## both the library and the warrior use a BoneMap to Godot's humanoid profile
## (characters/animations/*_bone_map.tres), so every clip addresses
## %GeneralSkeleton with standard bone names and plays on any mapped character.
##
## It only looks at how the player moves on screen, never at the simulation,
## so it behaves the same on the server, for the owner's prediction and for
## interpolated remote players.
##
## AnimationTree layout (see player_model.tscn):
##   StateMachine
##     Locomotion: BlendSpace1D on sprint weight
##       0 → Idle
##       1 → Sprint → TimeScale "Rate"
## The weight reaches 1 at `run_speed` (the player's top speed), and Rate
## speeds the clip up or down so the planted foot moves exactly as fast as the
## ground under it.
##
##     Dash: Roll → TimeScale "Rate"
##       entered when `dashing` turns on (condition "dash"); left (condition
##       "recovered") once the dash is over and the player moves again, or
##       the get-up part of the roll has played.
##     Attack: Sword_Attack → TimeScale "Rate"
##       entered when `attacking` turns on (condition "attack", from
##       Locomotion or the roll's get-up); left when it ends ("attack_done"),
##       or straight into Dash when a dash cancels it. Played in place.
## The roll travels a fixed distance (read from the Roll_RM clip's root track,
## scaled to this body); Rate stretches it over the dash duration, so the
## player's dash_distance should equal that distance (configure_dash warns).
##
## To resize the character, scale the Body node (uniformly); the stride
## calibration follows. Keep the Player's collision capsule in step.

## Ground speed at which the model is fully in the Sprint pose. Player sets it
## to its own top speed.
@export var run_speed := 10.0
## How fast the Sprint clip's planted foot moves on this body at scale 1, in
## m/s (measured from toe contact). Retargeting scales the stride to the leg
## length, so measure again when the body model changes.
@export var sprint_clip_speed := 4.92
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
@export var max_sprint_rate := 1.6

## True while the player dashes (set by Player); plays the roll.
var dashing := false:
	set(value):
		if value and not dashing:
			_since_dash_end = 0.0
			# Roll straight along the dash, not while still turning towards it.
			if is_inside_tree():
				_yaw = _parent_yaw()
		dashing = value

## True while the player attacks (set by Player); plays the sword attack.
var attacking := false:
	set(value):
		if value and not attacking:
			_attack_started = true
			if is_inside_tree():
				_yaw = _parent_yaw()  # Strike straight ahead.
		attacking = value

const BLEND_PARAM := &"parameters/Locomotion/blend_position"
const SPRINT_RATE_PARAM := &"parameters/Locomotion/Sprint/Rate/scale"
const ROLL_RATE_PARAM := &"parameters/Dash/Rate/scale"
const ATTACK_RATE_PARAM := &"parameters/Attack/Rate/scale"
const ATTACK_CONDITION := &"parameters/conditions/attack"
const ATTACK_DONE_CONDITION := &"parameters/conditions/attack_done"
## The attack animation (played in place).
const ATTACK_CLIP := &"Sword_Attack"
const DASH_CONDITION := &"parameters/conditions/dash"
const RECOVERED_CONDITION := &"parameters/conditions/recovered"
## Root-motion twin of the Roll clip, used to read how far the roll travels.
const ROLL_MOTION_CLIP := &"Roll_RM"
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
## An attack began since the last frame (handled in _update_animation).
var _attack_started := false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		# Dedicated server: nobody looks at it.
		_tree.active = false
		set_process(false)
		return
	_sprint_ground_speed = sprint_clip_speed * _body.scale.y
	_yaw = _parent_yaw()


## Fits the roll to the player's dash: plays its travelling part over
## `duration` seconds, and warns if `distance` differs from how far the roll
## travels on this body (the difference shows as sliding).
func configure_dash(distance: float, duration: float) -> void:
	var clip := _tree.get_animation(ROLL_MOTION_CLIP)
	var track := clip.find_track(NodePath("%GeneralSkeleton:Root"), Animation.TYPE_POSITION_3D)
	var travel := clip.position_track_interpolate(track, clip.length).z
	# When the root stops moving the character is down and starts getting up.
	var move_time := clip.length
	var t := clip.length
	while t > 0.0 and is_equal_approx(clip.position_track_interpolate(track, t).z, travel):
		move_time = t
		t -= 1.0 / 120.0

	var skeleton: Skeleton3D = _body.get_node("%GeneralSkeleton")
	var roll_distance := travel * skeleton.motion_scale * _body.scale.y
	if absf(distance - roll_distance) > roll_distance * 0.1:
		push_warning("Dash distance %.2f m differs from the roll animation's %.2f m; the roll will slide." % [distance, roll_distance])

	var rate := move_time / duration
	_tree.set(ROLL_RATE_PARAM, rate)
	_getup_time = (clip.length - move_time) / rate


## Length of the attack animation at speed 1 (s). Player's simulation uses
## it for how long an attack lasts; works on the dedicated server too.
func get_attack_length() -> float:
	return _tree.get_animation(ATTACK_CLIP).length


## Plays the attack at `speed` (Player's attack_speed), in step with the
## simulation.
func configure_attack(speed: float) -> void:
	_tree.set(ATTACK_RATE_PARAM, speed)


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

	# Attack: start the swing when an attack begins (from the top again if a
	# new attack follows straight after the last one); back to locomotion when
	# it ends.
	if _attack_started:
		_attack_started = false
		if playback.get_current_node() == &"Attack":
			playback.start(&"Attack")
	_tree.set(ATTACK_CONDITION, attacking and playback.get_current_node() != &"Attack")
	# Not while dashing: a dash that cancels the attack goes to Dash instead.
	_tree.set(ATTACK_DONE_CONDITION, not attacking and not dashing)


func _parent_yaw() -> float:
	return get_parent_node_3d().get_global_transform_interpolated().basis.get_euler().y
