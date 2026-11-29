class_name Player
extends CharacterBody3D
## A player capsule. In multiplayer the node is named after the owner's peer
## id. The owner's PlayerInput sends what they press to the server; the
## server moves the capsule and ServerSync sends the result to everyone.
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

@onready var input: PlayerInput = $PlayerInput

var target_velocity = Vector3.ZERO

# Direction the player last moved in; dashes go this way when standing still.
var facing_direction: Vector3 = Vector3.FORWARD

var is_dashing: bool = false
var dash_direction: Vector3 = Vector3.ZERO
var dash_elapsed: float = 0.0
var dash_cooldown_left: float = 0.0
# Last PlayerInput.dash_count handled; a higher count means a new dash press.
var _handled_dash_count: int = 0


func _enter_tree() -> void:
	# Before any syncing starts: the owner's machine controls the input node.
	$PlayerInput.set_multiplayer_authority(get_peer_id())


func _ready() -> void:
	_apply_color()
	if not is_multiplayer_authority():
		# Positions arrive from the network, not from physics ticks, so
		# smoothing between physics ticks would only add jitter.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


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


func _physics_process(delta):
	# Only the server (or this game, offline) moves players; clients just show
	# the synced position.
	if not is_multiplayer_authority():
		return

	dash_cooldown_left = max(dash_cooldown_left - delta, 0.0)

	var direction := get_move_direction()

	if direction != Vector3.ZERO:
		facing_direction = direction

	if input.dash_count != _handled_dash_count:
		# Several presses between two updates still give one dash.
		_handled_dash_count = input.dash_count
		if can_dash():
			start_dash()

	if is_dashing:
		process_dash(delta)
		return

	if direction != Vector3.ZERO:
		# Setting the basis property will affect the rotation of the node.
		$Pivot.basis = Basis.looking_at(direction)

	target_velocity.x = direction.x * speed
	target_velocity.z = direction.z * speed

	# Moving the Character
	velocity = target_velocity
	move_and_slide()


## The direction the owner asks for, cleaned up: the value comes from the
## network, so it is flattened and kept to length 0 or 1 (no speed hacks).
func get_move_direction() -> Vector3:
	var direction := input.move_direction
	direction.y = 0
	if direction.length_squared() < 0.0001:
		return Vector3.ZERO
	return direction.normalized()


func can_dash() -> bool:
	return not is_dashing and dash_cooldown_left <= 0.0


func start_dash() -> void:
	is_dashing = true
	dash_elapsed = 0.0
	dash_direction = facing_direction
	dash_cooldown_left = dash_cooldown
	$Pivot.basis = Basis.looking_at(dash_direction)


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
