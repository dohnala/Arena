extends CharacterBody3D

@export var speed = 10

@export_group("Dash")
## How far one dash travels, in metres (if nothing blocks it).
@export var dash_distance: float = 5.0
## How long the dash movement lasts, in seconds. Shorter = snappier.
@export var dash_duration: float = 0.18
## Time after a dash starts before you can dash again, in seconds.
@export var dash_cooldown: float = 2.0

@onready var camera: Camera3D = get_viewport().get_camera_3d()

var target_velocity = Vector3.ZERO

# Direction the player last moved in; dashes go this way when standing still.
var facing_direction: Vector3 = Vector3.FORWARD

var is_dashing: bool = false
var dash_direction: Vector3 = Vector3.ZERO
var dash_elapsed: float = 0.0
var dash_cooldown_left: float = 0.0


func _physics_process(delta):
	dash_cooldown_left = max(dash_cooldown_left - delta, 0.0)

	var direction = get_move_direction()
	
	if direction != Vector3.ZERO:
		facing_direction = direction

	if Input.is_action_just_pressed("dash") and can_dash():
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


func get_move_direction() -> Vector3:
	var input_direction = Vector2.ZERO

	if Input.is_action_pressed("move_right"):
		input_direction.x += 1
	if Input.is_action_pressed("move_left"):
		input_direction.x -= 1
	if Input.is_action_pressed("move_up"):
		input_direction.y += 1
	if Input.is_action_pressed("move_down"):
		input_direction.y -= 1

	if input_direction == Vector2.ZERO:
		return Vector3.ZERO

	input_direction = input_direction.normalized()

	# Get camera-relative directions
	var camera_right = camera.global_basis.x
	var camera_forward = -camera.global_basis.z

	# Project onto the ground plane
	camera_right.y = 0
	camera_forward.y = 0

	camera_right = camera_right.normalized()
	camera_forward = camera_forward.normalized()

	# Calculate movement direction
	return (camera_right * input_direction.x + camera_forward * input_direction.y).normalized()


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
