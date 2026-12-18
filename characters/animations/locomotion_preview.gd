extends Node3D
## Standalone movement test. A fixed heading makes all four runs accessible
## without triggering attacks or changing Player simulation or prediction.
## Mouse facing projects the cursor onto a horizontal plane through the Warrior.
## The temple variant uses the real camera, player capsule and movement code.
## Only movement input reaches simulate, so no attack can replace the preview.

## Proposed ground speed during a primary attack (m/s).
@export_range(1.0, 12.0, 0.1, "suffix:m/s") var speed := 8.0
## Match the player's acceleration and braking (m/s²).
@export_range(1.0, 150.0, 1.0, "suffix:m/s²") var acceleration := 70.0
@export_range(1.0, 150.0, 1.0, "suffix:m/s²") var braking := 80.0

@onready var player: Player = get_node_or_null("Player")
@onready var model: Node3D = $Player/Pivot/PlayerModel if player else $PlayerModel
@onready var tree: AnimationTree = model.get_node("AnimationTree")
@onready var camera: Camera3D = get_viewport().get_camera_3d()
@onready var readout: Label = $CanvasLayer/Readout
var _motion := DirectionalLocomotion.new()
var _velocity := Vector2.ZERO
var _aim := false
var _slow := false


func _ready() -> void:
	if player:
		$Player/Networking.process_mode = Node.PROCESS_MODE_DISABLED
		$AncientTemple/Enemies.process_mode = Node.PROCESS_MODE_DISABLED
		$Camera.target = player
		$Camera.snap_to_target()
		player.speed = speed
		_aim = true
	model.set_process(false)
	model.get_node("ColorRing").hide()
	tree.active = false
	tree.tree_root = _motion
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.active = true


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	match event.keycode:
		KEY_F:
			_aim = not _aim
			if not _aim:
				model.global_rotation.y = camera.global_rotation.y
		KEY_SPACE:
			_slow = not _slow
			if player:
				Engine.time_scale = 0.25 if _slow else 1.0
		KEY_ESCAPE:
			get_tree().quit()


func _exit_tree() -> void:
	if player:
		Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	if not player:
		return
	var input: Dictionary = $Player/PlayerInput.sample()
	player.simulate(input.dir, false, false, false, false, Vector3.ZERO, delta)
	player.pivot.rotation.y = 0.0
	var actual := player.get_real_velocity()
	_velocity = Vector2(actual.x, actual.z)


func _move_grid(dt: float) -> void:
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var rate := braking if direction.is_zero_approx() else acceleration
	_velocity = _velocity.move_toward(direction * speed, rate * dt)
	var travel := Vector3(_velocity.x, 0, _velocity.y)
	model.position += travel * dt
	camera.position += travel * dt
	$Floor.position = model.position.floor() * Vector3(1, 0, 1)


func _process(delta: float) -> void:
	var dt := delta
	if not player:
		dt *= 0.25 if _slow else 1.0
		_move_grid(dt)
	if _aim:
		_face_cursor(get_viewport().get_mouse_position())
	var local := model.global_basis.inverse() * Vector3(_velocity.x, 0, _velocity.y)
	_motion.update(tree, Vector2(local.x, local.z), speed)
	tree.advance(dt)
	readout.text = "WARRIOR    /    DIRECTIONAL RUN\n%s     %.1f m/s     %s\nWASD   Move      F   Facing      Space   Slow motion      Esc   Exit" % [
		"Mouse aim" if _aim else "Facing up", _velocity.length(), "0.25×" if _slow else "1×"]


func _face_cursor(cursor: Vector2) -> void:
	if cursor.distance_to(camera.unproject_position(model.global_position)) <= 12.0:
		return
	var plane := Plane(Vector3.UP, model.global_position.y)
	var target: Variant = plane.intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
	if target != null:
		model.look_at(target, Vector3.UP)
