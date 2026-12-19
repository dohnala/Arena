class_name PlayerInput
extends Node
## Reads what the local player presses. Only used on the owner's machine (and
## offline); PlayerNetworking sends the result to the server.
## Aim from the unshifted perspective camera so impacts cannot steer a swing.
## Sample held primary separately so release never leaves an automatic swing queued.
## During a primary chain the stick can steer away from the previous target.
## A new enemy in the stick cone takes priority over that fallback.
## Simultaneous buttons share one aim. Include eligible early presses so
## the simulation can remember a charge heading or Ground Slam destination.

## The local player switched between mouse / keyboard and a gamepad.
signal using_mouse_changed(using_mouse: bool)


## Player's origin is the capsule centre; the feet (and the floor) are this
## far below it.
const FEET_OFFSET := 1.0

## Continue the primary combo while the button stays down. Disable for taps only.
@export var hold_to_attack_enabled := true

## Gamepad aim assist: attacks go for an enemy within this distance (m, to its
## surface; the charge reaches as far as it travels, Player.charge_distance)...
@export var assist_range: float = 4.0
## ...and this angle (degrees either side) of the stick direction, or of the
## way the player faces when the stick is centred.
@export var assist_half_angle: float = 60.0
## Mouse: the cursor counts as on an enemy this far (m) outside its body.
@export var cursor_margin: float = 0.4

## True when the mouse (or keyboard) was used last, false after a gamepad.
## With the mouse, attacks aim at the enemy under the cursor, else at the
## cursor; with a gamepad, at the enemy the aim assist picks, else the way the
## stick points (or the player faces).
var _using_mouse := true
## The enemy the last attack went for, favoured by the aim assist so attacks
## stick to it (see AttackTargeting.pick_in_cone()).
var _target: Node3D = null


## Input for the current physics tick:
## {dir: camera-relative ground direction (length 0 or 1), dash: bool,
## attack: bool (primary press), held: bool (primary down), special: bool (special attack), charge: bool,
## aim: where to attack or charge (see _read_aim()), zero when not attacking}.
## Call once per physics tick (only held persists across ticks).
func sample() -> Dictionary:
	var attack := Input.is_action_just_pressed("attack_primary")
	var held := hold_to_attack_enabled and Input.is_action_pressed("attack_primary")
	var special := Input.is_action_just_pressed("attack_special")
	var charge := Input.is_action_just_pressed("attack_charge")
	var roll := Input.is_action_just_pressed("dash")
	var direction := _read_move_direction()
	var player := get_parent() as Player
	var tick := 1.0 / Engine.physics_ticks_per_second
	var request := player.requested_action(roll, attack, special, charge, tick)
	var aim := Vector3.ZERO
	if request != Player.Action.ROLL and (held or request != Player.Action.NONE):
		aim = _read_aim(direction, request == Player.Action.SLAM, request == Player.Action.CHARGE)
	return {
		"dir": direction,
		"dash": roll,
		"attack": attack,
		"held": held,
		"special": special,
		"charge": charge,
		"aim": aim,
	}


## True when the mouse or keyboard was used last, false after a gamepad.
func is_using_mouse() -> bool:
	return _using_mouse


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventKey:
		_set_using_mouse(true)
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_set_using_mouse(false)


## Hides the mouse cursor while the gamepad is in use; it shows again as
## soon as the mouse (or keyboard) is used.
func _set_using_mouse(value: bool) -> void:
	if value == _using_mouse or not (get_parent() as Player).is_local():
		return
	_using_mouse = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_HIDDEN
	using_mouse_changed.emit(value)


func _exit_tree() -> void:
	if not _using_mouse and (get_parent() as Player).is_local():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Where to attack, as a ground vector from the player; zero = the way the
## player faces (or, for the leap, a full leap that way).
## Aims at the targeted enemy (see _target): with the mouse the one under the
## cursor, with a gamepad the one the aim assist picks. Else, with the mouse,
## at the cursor on the floor.
## Primary attacks (`leap` false) only use the direction: the length is 1.
## The special attack's leap (`leap` true) lands where aimed: its length is
## how far to leap (the leap's full length at most, see Player.start_special()),
## to striking distance of a target, else to the cursor.
## `move_direction`: this tick's movement input. `charge`: aiming the charge,
## whose aim assist reaches as far as the charge goes.
func _read_aim(move_direction: Vector3, leap: bool, charge: bool = false) -> Vector3:
	var player := get_parent() as Player
	var camera := get_viewport().get_camera_3d()
	var to_point := Vector3.ZERO
	if _using_mouse and camera != null:
		var mouse := get_viewport().get_mouse_position()
		var origin := camera.global_position if camera.projection == Camera3D.PROJECTION_PERSPECTIVE else camera.project_ray_origin(mouse)
		var normal := camera.project_ray_normal(mouse)
		_target = AttackTargeting.pick_under_cursor(get_tree(), origin, normal, cursor_margin)
		if _target == null:
			to_point = _offset_to_floor_point(player, origin, normal)
			if to_point.length_squared() < 0.01:
				# Cursor right on the player: no clear direction (leap in place).
				return player.facing_direction * Player.MIN_LEAP if leap else Vector3.ZERO
	else:
		var axis: Vector3 = move_direction if move_direction != Vector3.ZERO else player.facing_direction
		# The last target may have died (and been freed) since.
		if not is_instance_valid(_target):
			_target = null
		var reach := player.charge_distance if charge else assist_range
		var previous := _target
		_target = AttackTargeting.pick_in_cone(get_tree(), player.global_position, axis, reach, assist_half_angle, previous)
		if _target == null and player.is_attacking and not leap and not charge and previous != null \
				and previous.is_inside_tree() and previous.is_in_group(AttackTargeting.ENEMY_GROUP):
			var offset := previous.global_position - player.global_position
			offset.y = 0.0
			if offset.length() <= reach + AttackTargeting.radius_of(previous):
				_target = previous
		if _target == null:
			return Vector3.ZERO
	if _target != null:
		to_point = _target.global_position - player.global_position
		to_point.y = 0
		if to_point.length_squared() < 0.0025:
			return Vector3.ZERO  # Standing in it.
		if leap:
			return to_point.normalized() * maxf(player.get_strike_reach(_target), Player.MIN_LEAP)
	return to_point if leap else to_point.normalized()


## Ground offset from `player` to where the cursor ray meets the floor, or zero.
func _offset_to_floor_point(player: Node3D, origin: Vector3, normal: Vector3) -> Vector3:
	var floor_plane := Plane(Vector3.UP, player.global_position.y - FEET_OFFSET)
	var hit: Variant = floor_plane.intersects_ray(origin, normal)
	if hit == null:
		return Vector3.ZERO
	var offset: Vector3 = hit - player.global_position
	offset.y = 0
	return offset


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
