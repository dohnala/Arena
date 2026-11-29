class_name PlayerInput
extends Node
## What the player wants to do this frame, read on their own machine and sent
## to the server by the InputSync MultiplayerSynchronizer.
##
## The node's multiplayer authority is the player's peer (set by Player), so
## only the owner reads Input; the server just receives the values. Offline,
## this game owns it and reads Input directly.

## Camera-relative world direction on the ground plane (length 0 or 1).
## Worked out here because the server has no camera.
@export var move_direction: Vector3 = Vector3.ZERO
## Goes up by one per dash press. A counter (not a "pressed" flag) so a press
## can't be missed between two network updates.
@export var dash_count: int = 0


func _ready() -> void:
	var is_owner := is_multiplayer_authority()
	set_physics_process(is_owner)
	if is_owner and not multiplayer.is_server():
		# Input only needs to reach the server, not the other players.
		var sync: MultiplayerSynchronizer = $InputSync
		sync.public_visibility = false
		sync.set_visibility_for(MultiplayerPeer.TARGET_PEER_SERVER, true)


func _physics_process(_delta: float) -> void:
	move_direction = _read_move_direction()
	if Input.is_action_just_pressed("dash"):
		dash_count += 1


func _read_move_direction() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_down", "move_up")
	if input == Vector2.ZERO:
		return Vector3.ZERO

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3(input.x, 0, -input.y).normalized()

	# Camera-relative directions, projected onto the ground plane.
	var camera_right := camera.global_basis.x
	var camera_forward := -camera.global_basis.z
	camera_right.y = 0
	camera_forward.y = 0
	return (camera_right.normalized() * input.x + camera_forward.normalized() * input.y).normalized()
