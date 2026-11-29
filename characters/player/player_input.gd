class_name PlayerInput
extends Node
## Reads what the local player presses. Only used on the owner's machine (and
## offline); PlayerNetworking sends the result to the server.


## Input for the current physics tick:
## {dir: camera-relative ground direction (length 0 or 1), dash: bool}.
## Call once per physics tick (dash uses "just pressed").
func sample() -> Dictionary:
	return {
		"dir": _read_move_direction(),
		"dash": Input.is_action_just_pressed("dash"),
	}


func _read_move_direction() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_down", "move_up")
	if input == Vector2.ZERO:
		return Vector3.ZERO

	# Worked out here because the server has no camera.
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3(input.x, 0, -input.y).normalized()

	# Camera-relative directions, projected onto the ground plane.
	var camera_right := camera.global_basis.x
	var camera_forward := -camera.global_basis.z
	camera_right.y = 0
	camera_forward.y = 0
	return (camera_right.normalized() * input.x + camera_forward.normalized() * input.y).normalized()
