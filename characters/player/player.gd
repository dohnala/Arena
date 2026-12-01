class_name Player
extends CharacterBody3D
## A player: movement and dash rules. Its look and animation live in
## Pivot/PlayerModel, which only follows how the player moves.
##
## The node is named after the owner's peer id. It doesn't decide by itself
## when to move: its Networking child (PlayerNetworking) calls simulate() once
## per physics tick with the input to use. That way the server, the owner's
## prediction and replays after a server correction all run the same code.
## Offline, this game is the server and owns player "1".

@export var speed = 10
## How fast the player speeds up towards `speed`, in m/s². 70 reaches full
## speed in about 0.15 s: still snappy, but the legs have time to get going.
@export var acceleration: float = 70.0
## How fast the player slows down when there is no input, in m/s².
@export var deceleration: float = 80.0

## Index into PlayerColors.PALETTE, chosen by the server and sent once when the
## player spawns.
@export var color_index: int = -1:
	set(value):
		color_index = value
		if is_node_ready():
			_apply_color()

@export_group("Dash")
## How far one dash travels, in metres (if nothing blocks it). The dash plays
## the Roll animation, which travels a fixed distance for the body's size:
## PlayerModel warns when these differ enough for the roll to slide.
@export var dash_distance: float = 5.0
## How long the dash movement lasts, in seconds. Shorter = snappier; the roll
## animation is sped up or slowed down to fit.
@export var dash_duration: float = 0.18
## Time after a dash starts before you can dash again, in seconds.
@export var dash_cooldown: float = 2.0

@export_group("Attack")
## Playback speed of the sword attack animation. The attack lasts as long as
## the animation (its length divided by this); until then the player stands
## still and can't attack again, but can dash out of it.
@export var attack_speed: float = 1.8

## Turns towards the movement direction; holds the model. A getter rather than
## @onready because PlayerNetworking (a child) uses it before our _ready.
var pivot: Node3D:
	get:
		return $Pivot

# Direction the player last moved (or attacked) in; dashes go this way when
# standing still.
var facing_direction: Vector3 = Vector3.FORWARD

## Also passed on to the model, which plays the roll while it is true (set
## by the simulation, by server corrections, and for other players by
## PlayerNetworking from the interpolated snapshots).
var is_dashing: bool = false:
	set(value):
		is_dashing = value
		if is_node_ready():
			$Pivot/PlayerModel.dashing = value
var dash_direction: Vector3 = Vector3.ZERO
var dash_elapsed: float = 0.0
var dash_cooldown_left: float = 0.0

## Also passed on to the model, which plays the sword attack while it is true.
var is_attacking: bool = false:
	set(value):
		is_attacking = value
		if is_node_ready():
			$Pivot/PlayerModel.attacking = value
var attack_direction: Vector3 = Vector3.ZERO
var attack_elapsed: float = 0.0

## Length of the attack animation at speed 1, from the model.
var _attack_clip_length := 1.0


func _ready() -> void:
	_apply_color()
	var model: PlayerModel = $Pivot/PlayerModel
	model.run_speed = speed
	model.configure_dash(dash_distance, dash_duration)
	_attack_clip_length = model.get_attack_length()
	model.configure_attack(attack_speed)


## The peer that controls this player (its node name).
func get_peer_id() -> int:
	return name.to_int()


## True on the machine of the person playing this capsule.
func is_local() -> bool:
	return get_peer_id() == multiplayer.get_unique_id()


func _apply_color() -> void:
	$Pivot/PlayerModel.set_color(PlayerColors.get_color(color_index))


#region Simulation

## Advances the player by one physics tick.
## `direction`: ground direction from the input (cleaned up here, because on
## the server it comes from the network). `dash_pressed` / `attack_pressed`:
## the button was pressed this tick. `aim`: ground direction to attack in
## (towards the mouse cursor), or zero to attack the way the player faces.
func simulate(direction: Vector3, dash_pressed: bool, attack_pressed: bool, aim: Vector3, delta: float) -> void:
	direction = _clean_direction(direction)
	dash_cooldown_left = max(dash_cooldown_left - delta, 0.0)

	if direction != Vector3.ZERO:
		facing_direction = direction

	if attack_pressed and can_attack():
		start_attack(_clean_direction(aim))
	# A dash also cancels an attack in progress.
	if dash_pressed and can_dash():
		start_dash()

	if is_attacking:
		process_attack(delta)
		return

	if is_dashing:
		process_dash(delta)
		return

	if direction != Vector3.ZERO:
		# Setting the basis property will affect the rotation of the node.
		pivot.basis = Basis.looking_at(direction)

	# Ease the ground velocity towards the target instead of jumping to it.
	var target_velocity: Vector3 = direction * speed
	var rate := acceleration if direction != Vector3.ZERO else deceleration
	var ground_velocity := Vector3(velocity.x, 0, velocity.z).move_toward(target_velocity, rate * delta)
	velocity = Vector3(ground_velocity.x, 0, ground_velocity.z)
	move_and_slide()


## Everything simulate() depends on, so another machine can continue from it.
## New fields go at the end: PlayerNetworking reads position and yaw by index.
func get_sim_state() -> Array:
	return [position, get_yaw(), facing_direction, is_dashing, dash_direction, dash_elapsed, dash_cooldown_left, velocity,
		is_attacking, attack_elapsed, attack_direction]


func set_sim_state(state: Array) -> void:
	position = state[0]
	set_yaw(state[1])
	facing_direction = state[2]
	is_dashing = state[3]
	dash_direction = state[4]
	dash_elapsed = state[5]
	dash_cooldown_left = state[6]
	velocity = state[7]
	is_attacking = state[8]
	attack_elapsed = state[9]
	attack_direction = state[10]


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
	is_attacking = false
	is_dashing = true
	dash_elapsed = 0.0
	dash_direction = facing_direction
	dash_cooldown_left = dash_cooldown
	pivot.basis = Basis.looking_at(dash_direction)


func process_dash(delta: float) -> void:
	# Constant speed, like the roll animation's own travel. The last tick only
	# moves for the time that is left, so the total is always dash_distance.
	var step_time: float = min(delta, dash_duration - dash_elapsed)
	dash_elapsed += step_time

	# move_and_slide keeps collisions working: walls stop or deflect the dash.
	velocity = dash_direction * (dash_distance / dash_duration) * (step_time / delta)
	move_and_slide()

	if dash_elapsed >= dash_duration:
		is_dashing = false
		velocity = Vector3.ZERO


#region Attack

## How long one attack lasts: the whole attack animation at `attack_speed`.
## Attacking again is locked until it ends; a dash cancels it.
func get_attack_duration() -> float:
	return _attack_clip_length / attack_speed


func can_attack() -> bool:
	return not is_attacking and not is_dashing


## `aim`: direction to strike in; zero = the way the player faces.
func start_attack(aim: Vector3) -> void:
	is_attacking = true
	attack_elapsed = 0.0
	attack_direction = aim if aim != Vector3.ZERO else facing_direction
	facing_direction = attack_direction
	velocity = Vector3.ZERO
	pivot.basis = Basis.looking_at(attack_direction)


func process_attack(delta: float) -> void:
	# The attack is played in place: the player stands still until it ends.
	attack_elapsed = min(attack_elapsed + delta, get_attack_duration())
	velocity = Vector3.ZERO
	if attack_elapsed >= get_attack_duration():
		is_attacking = false

#endregion
