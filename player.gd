extends CharacterBody3D

@export var speed = 10

@onready var camera: Camera3D = get_viewport().get_camera_3d()

var target_velocity = Vector3.ZERO

func _physics_process(_delta):
	var input_direction = Vector2.ZERO
	var direction = Vector3.ZERO

	if Input.is_action_pressed("move_right"):
		input_direction.x += 1
	if Input.is_action_pressed("move_left"):
		input_direction.x -= 1
	if Input.is_action_pressed("move_up"):
		input_direction.y += 1
	if Input.is_action_pressed("move_down"):
		input_direction.y -= 1

		
	if input_direction != Vector2.ZERO:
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
		direction = camera_right * input_direction.x + camera_forward * input_direction.y
		direction = direction.normalized()
		
		# Setting the basis property will affect the rotation of the node.
		$Pivot.basis = Basis.looking_at(direction)
		
	target_velocity.x = direction.x * speed
	target_velocity.z = direction.z * speed
	
	# Moving the Character
	velocity = target_velocity
	move_and_slide()
