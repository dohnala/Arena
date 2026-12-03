extends Node3D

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


func _process(delta: float) -> void:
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
