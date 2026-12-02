class_name PlayerInput
extends Node
## Reads what the local player presses. Only used on the owner's machine (and
## offline); PlayerNetworking sends the result to the server.


## Player's origin is the capsule centre; the feet (and the floor) are this
## far below it.
const FEET_OFFSET := 1.0

## True when the mouse (or keyboard) was used last, false after a gamepad.
## With the mouse, attacks aim at the cursor; with a gamepad they go the way
## the player faces.
var _using_mouse := true


## Input for the current physics tick:
## {dir: camera-relative ground direction (length 0 or 1), dash: bool,
## attack: bool (primary), special: bool (special attack), aim: ground
## direction to the mouse cursor when attacking with the mouse, else zero}.
## Call once per physics tick (buttons use "just pressed").
func sample() -> Dictionary:
	var attack := Input.is_action_just_pressed("attack_primary")
	var special := Input.is_action_just_pressed("attack_special")
	return {
		"dir": _read_move_direction(),
		"dash": Input.is_action_just_pressed("dash"),
		"attack": attack,
		"special": special,
		"aim": _read_aim_direction() if attack or special else Vector3.ZERO,
	}


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventKey:
		_using_mouse = true
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_using_mouse = false


## Direction from the player to the point on the floor under the mouse
## cursor, or zero when not using the mouse.
func _read_aim_direction() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if not _using_mouse or camera == null:
		return Vector3.ZERO
	var player := get_parent() as Node3D
	var mouse := get_viewport().get_mouse_position()
	var floor_plane := Plane(Vector3.UP, player.global_position.y - FEET_OFFSET)
	var hit: Variant = floor_plane.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	if hit == null:
		return Vector3.ZERO
	var to_cursor: Vector3 = hit - player.global_position
	to_cursor.y = 0
	if to_cursor.length_squared() < 0.01:
		return Vector3.ZERO  # Cursor right on the player: no clear direction.
	return to_cursor.normalized()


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
