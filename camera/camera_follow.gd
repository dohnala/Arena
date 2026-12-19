extends Node3D
## Follows the local player. Impacts shift the view in the camera plane only,
## leaving the follow target, dead zones and perspective aiming origin stable.

@export var target: Node3D
## How quickly the camera catches up: the gap shrinks by this rate per second.
@export var follow_speed: float = 5.0
## The camera always closes the gap at least this fast (m/s), so after the
## player stops it arrives and stops within a fraction of a second instead of
## creeping closer by sub-pixel steps for 1-2 s (which makes screen-space UI
## such as enemy health bars visibly wobble against the world).
@export var min_follow_speed: float = 1.0
## The player can move this far (m) from the camera's centre before the camera
## follows, so short back-and-forth moves (an attack lunging forward and
## stepping back) don't drag the camera along. The camera may come to rest up
## to this far off-centre.
@export var dead_zone: float = 0.5
## Dead zone (m) while the target is attacking (its `is_attacking`), so
## attack lunges barely move the camera. It widens at once when an attack
## starts and shrinks back at dead_zone_recovery m/s afterwards, so the camera
## then drifts back towards the player instead of jumping.
@export var attack_dead_zone: float = 1.5
@export var dead_zone_recovery: float = 2.0

@export_group("Camera Impact")
## Global multiplier for local combat feedback. Zero disables all impulses.
@export_range(0.0, 2.0, 0.05) var impact_intensity := 1.0
## Peak camera displacement for a connecting slash.
@export_range(0.0, 0.3, 0.001, "suffix:m") var slash_amplitude := 0.022
## Time from contact to rest.
@export_range(0.01, 0.5, 0.005, "suffix:s") var slash_duration := 0.05
## Peak camera displacement for a connecting spin.
@export_range(0.0, 0.3, 0.001, "suffix:m") var finisher_amplitude := 0.055
## Time from contact to rest.
@export_range(0.01, 0.5, 0.005, "suffix:s") var finisher_duration := 0.08
## Peak camera displacement for first charge contact.
@export_range(0.0, 0.3, 0.001, "suffix:m") var charge_amplitude := 0.075
## Time from contact to rest.
@export_range(0.01, 0.5, 0.005, "suffix:s") var charge_duration := 0.10
## Peak camera displacement for incoming damage.
@export_range(0.0, 0.3, 0.001, "suffix:m") var damage_amplitude := 0.070
## Time from contact to rest.
@export_range(0.01, 0.5, 0.005, "suffix:s") var damage_duration := 0.10
## Peak camera displacement for Ground Slam landing.
@export_range(0.0, 0.3, 0.001, "suffix:m") var slam_amplitude := 0.115
## Time from contact to rest.
@export_range(0.01, 0.5, 0.005, "suffix:s") var slam_duration := 0.15

@onready var _camera: Camera3D = $CameraPivot/Camera3D
var _amplitude := 0.0
var _duration := 0.0
var _elapsed := 0.0
var _axis := Vector2.ZERO
var _zone := 0.0


func _ready() -> void:
	# The rig moves every rendered frame (in _process), not on physics ticks,
	# so physics interpolation must not smooth it a second time.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_zone = dead_zone


## Jumps straight to the target, without following there (e.g. when the
## player first spawns).
func snap_to_target() -> void:
	if target == null:
		return
	var target_position := target.global_position
	target_position.y = 0.0
	global_position = target_position
	_zone = dead_zone


## Keep the strongest impulse instead of adding offsets or restarting on a crowd.
func play_impact(kind: Player.Impact, direction: Vector3) -> void:
	if impact_intensity <= 0.0 or DisplayServer.get_name() == "headless":
		return
	var amplitude: float
	var duration: float
	match kind:
		Player.Impact.SLASH:
			amplitude = slash_amplitude
			duration = slash_duration
		Player.Impact.FINISHER:
			amplitude = finisher_amplitude
			duration = finisher_duration
		Player.Impact.CHARGE:
			amplitude = charge_amplitude
			duration = charge_duration
		Player.Impact.DAMAGE:
			amplitude = damage_amplitude
			duration = damage_duration
		Player.Impact.SLAM:
			amplitude = slam_amplitude
			duration = slam_duration
		_:
			return
	if amplitude <= _amplitude:
		return
	var local := _camera.global_basis.inverse() * direction
	_axis = Vector2(local.x, local.y).normalized()
	if _axis.is_zero_approx():
		_axis = Vector2.DOWN
	_amplitude = amplitude
	_duration = duration
	_elapsed = 0.0


func _update_impact(delta: float) -> void:
	if _amplitude == 0.0:
		return
	# Show the peak for one rendered frame even at low frame rates, then rebound.
	var t := minf(_elapsed / _duration, 1.0)
	var offset := _axis * _amplitude * impact_intensity * cos(TAU * t) * (1.0 - t) * (1.0 - t)
	_camera.h_offset = offset.x
	_camera.v_offset = offset.y
	_elapsed += delta
	if t >= 1.0 or impact_intensity <= 0.0:
		_amplitude = 0.0


func _process(delta: float) -> void:
	_update_impact(delta)
	if target == null:
		return

	# Follow where the target is drawn this frame. With physics interpolation
	# on, that is between two physics ticks, so the camera moves just as
	# smoothly as the player even when the frame rate and the 60 Hz physics
	# rate don't line up (120 Hz screens, frame drops).
	var target_position := target.get_global_transform_interpolated().origin
	target_position.y = 0.0

	var attacking: bool = target.get("is_attacking") == true
	if attacking:
		_zone = maxf(_zone, attack_dead_zone)
	else:
		_zone = move_toward(_zone, dead_zone, dead_zone_recovery * delta)

	# Only the part of the offset beyond the dead zone is followed.
	var offset := target_position - global_position
	if offset.length() <= _zone:
		return
	target_position -= offset.normalized() * _zone

	# Smooth, frame-rate-independent easing, but never slower than
	# min_follow_speed, so it reaches the target and stops exactly on it.
	var to_target := target_position - global_position
	var distance := to_target.length()
	var step := maxf(distance * (1.0 - exp(-follow_speed * delta)), min_follow_speed * delta)
	if step >= distance:
		global_position = target_position
	else:
		global_position += to_target / distance * step
