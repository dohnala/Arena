extends Node3D

@export var target: Node3D
@export var follow_speed: float = 5.0

func _process(delta: float) -> void:
	if target == null:
		return

	# Follow the target's position
	var target_position = target.global_position
	target_position.y = 0.0

	# Smooth, frame-rate-independent interpolation.
	var weight = 1.0 - exp(-follow_speed * delta)

	global_position = global_position.lerp(target_position, weight)
