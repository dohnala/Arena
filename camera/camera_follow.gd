extends Node3D

@export var target: Node3D
@export var follow_speed: float = 5.0


func _ready() -> void:
	# The rig moves every rendered frame (in _process), not on physics ticks,
	# so physics interpolation must not smooth it a second time.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	if target == null:
		return

	# Follow where the target is drawn this frame. With physics interpolation
	# on, that is between two physics ticks, so the camera moves just as
	# smoothly as the player even when the frame rate and the 60 Hz physics
	# rate don't line up (120 Hz screens, frame drops).
	var target_position := target.get_global_transform_interpolated().origin
	target_position.y = 0.0

	# Smooth, frame-rate-independent interpolation.
	var weight := 1.0 - exp(-follow_speed * delta)

	global_position = global_position.lerp(target_position, weight)
