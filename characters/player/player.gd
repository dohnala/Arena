class_name Player
extends CharacterBody3D
## A player capsule: movement and dash rules.
##
## The node is named after the owner's peer id. It doesn't decide by itself
## when to move: its Networking child (PlayerNetworking) calls simulate() once
## per physics tick with the input to use. That way the server, the owner's
## prediction and replays after a server correction all run the same code.
## Offline, this game is the server and owns player "1".

@export var speed = 10

## Index into PlayerColors.PALETTE, chosen by the server and sent once when the
## player spawns.
@export var color_index: int = -1:
	set(value):
		color_index = value
		if is_node_ready():
			_apply_color()

@export_group("Dash")
## How far one dash travels, in metres (if nothing blocks it).
@export var dash_distance: float = 5.0
## How long the dash movement lasts, in seconds. Shorter = snappier.
@export var dash_duration: float = 0.18
## Time after a dash starts before you can dash again, in seconds.
@export var dash_cooldown: float = 2.0

## Turns towards the movement direction; holds the mesh. A getter rather than
## @onready because PlayerNetworking (a child) uses it before our _ready.
var pivot: Node3D:
	get:
		return $Pivot

var target_velocity = Vector3.ZERO

# Direction the player last moved in; dashes go this way when standing still.
var facing_direction: Vector3 = Vector3.FORWARD

var is_dashing: bool = false
var dash_direction: Vector3 = Vector3.ZERO
var dash_elapsed: float = 0.0
var dash_cooldown_left: float = 0.0


func _ready() -> void:
	_apply_color()


## The peer that controls this player (its node name).
func get_peer_id() -> int:
	return name.to_int()


## True on the machine of the person playing this capsule.
func is_local() -> bool:
	return get_peer_id() == multiplayer.get_unique_id()


func _apply_color() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = PlayerColors.get_color(color_index)
	$Pivot/MeshInstance3D.material_override = material


#region Simulation

## Advances the player by one physics tick.
## `direction`: ground direction from the input (cleaned up here, because on
## the server it comes from the network). `dash_pressed`: dash this tick.
func simulate(direction: Vector3, dash_pressed: bool, delta: float) -> void:
	direction = _clean_direction(direction)
	dash_cooldown_left = max(dash_cooldown_left - delta, 0.0)

	if direction != Vector3.ZERO:
		facing_direction = direction

	if dash_pressed and can_dash():
		start_dash()

	if is_dashing:
		process_dash(delta)
		return

	if direction != Vector3.ZERO:
		# Setting the basis property will affect the rotation of the node.
		pivot.basis = Basis.looking_at(direction)

	target_velocity.x = direction.x * speed
	target_velocity.z = direction.z * speed

	# Moving the Character
	velocity = target_velocity
	move_and_slide()


## Everything simulate() depends on, so another machine can continue from it.
func get_sim_state() -> Array:
	return [position, get_yaw(), facing_direction, is_dashing, dash_direction, dash_elapsed, dash_cooldown_left]


func set_sim_state(state: Array) -> void:
	position = state[0]
	set_yaw(state[1])
	facing_direction = state[2]
	is_dashing = state[3]
	dash_direction = state[4]
	dash_elapsed = state[5]
	dash_cooldown_left = state[6]


## Which way the capsule faces, as a rotation around the vertical axis.
func get_yaw() -> float:
	return pivot.rotation.y


func set_yaw(yaw: float) -> void:
	pivot.rotation = Vector3(0, yaw, 0)


## Flattened to the ground and kept to length 0 or 1 (no speed hacks).
func _clean_direction(direction: Vector3) -> Vector3:
	direction.y = 0
	if direction.length_squared() < 0.0001:
		return Vector3.ZERO
	return direction.normalized()

#endregion


func can_dash() -> bool:
	return not is_dashing and dash_cooldown_left <= 0.0


func start_dash() -> void:
	is_dashing = true
	dash_elapsed = 0.0
	dash_direction = facing_direction
	dash_cooldown_left = dash_cooldown
	pivot.basis = Basis.looking_at(dash_direction)


func process_dash(delta: float) -> void:
	# Ease-out curve: fast burst at the start, smooth slow-down at the end.
	# We move by how far along the curve this frame gets us, so the total
	# distance always adds up to dash_distance regardless of frame rate.
	var t_before = dash_elapsed / dash_duration
	dash_elapsed = min(dash_elapsed + delta, dash_duration)
	var t_after = dash_elapsed / dash_duration

	var step = dash_distance * (ease_out(t_after) - ease_out(t_before))

	# move_and_slide keeps collisions working: walls stop or deflect the dash.
	velocity = dash_direction * (step / delta)
	move_and_slide()

	if dash_elapsed >= dash_duration:
		is_dashing = false
		velocity = Vector3.ZERO


func ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)
