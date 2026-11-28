extends Node
## Plays a scripted tour of main.tscn for recording a showcase video.
##
## Run it with Godot's Movie Maker mode, e.g.:
##   Godot.exe --path <project> --write-movie <out>.avi --fixed-fps 60 \
##       res://tools/demo_recording/demo_tour.tscn
## The video size is the project's base viewport size (1152x648); --resolution
## is ignored with the canvas_items stretch mode. For 1080p, put a temporary
## override.cfg in the project root with
##   [display]
##   window/size/viewport_width=1920
##   window/size/viewport_height=1080
## and delete it after recording. Convert the MJPEG .avi to MP4 with ffmpeg.
##
## The player is steered towards each waypoint by pressing the normal move
## actions (camera-relative, 8 directions), so it moves exactly as in play.
## A waypoint is skipped if the player gets stuck on it.

const MAIN_SCENE := "res://main.tscn"
const FADE_TIME := 0.8
const REACH_DIST := 0.6
const STUCK_TIME := 0.8

## Each step: "to" = world XZ target, "wait" = seconds to stand still after
## arriving, "dash" = dash once on the way.
var steps: Array[Dictionary] = [
	{"wait": 1.5},
	{"to": Vector2(6, -8), "dash": true},
	{"to": Vector2(12, -13)},
	{"to": Vector2(-2, -2)},
	{"to": Vector2(-12, 4), "dash": true},
	{"to": Vector2(-6, 12)},
	{"to": Vector2(4, 13)},
	{"to": Vector2(15.6, 15.6), "wait": 2.5},   # bottom edge: the mass fading into darkness
	{"to": Vector2(13, 0), "dash": true},
	{"to": Vector2(2, -12)},
	{"to": Vector2(-15, -15), "wait": 3.0},     # top corner: the backdrop
]

var _player: Node3D
var _camera: Camera3D
var _fade: ColorRect
var _step := 0
var _step_time := 0.0
var _arrived := false
var _wait_left := 0.0
var _dashed := false
var _last_pos := Vector3.ZERO
var _stuck := 0.0
var _ending := false


func _ready() -> void:
	var main: Node = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(main)
	_player = main.get_node("Player") as Node3D
	_camera = get_viewport().get_camera_3d()

	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	create_tween().tween_property(_fade, "modulate:a", 0.0, FADE_TIME)

	_last_pos = _player.global_position


func _physics_process(delta: float) -> void:
	if _ending:
		return
	if _step >= steps.size():
		_finish()
		return

	var step: Dictionary = steps[_step]
	_step_time += delta

	if not _arrived and step.has("to"):
		var target: Vector2 = step["to"]
		var p := _player.global_position
		var to_target := Vector3(target.x - p.x, 0.0, target.y - p.z)
		if to_target.length() <= REACH_DIST:
			_arrived = true
		else:
			_steer(to_target)
			if step.get("dash", false) and not _dashed and _step_time > 0.25:
				_tap("dash")
				_dashed = true
			# Skip the waypoint if something blocks the way.
			if p.distance_to(_last_pos) < 1.0 * delta:
				_stuck += delta
				if _stuck > STUCK_TIME:
					_arrived = true
			else:
				_stuck = 0.0
			_last_pos = p
	else:
		_arrived = true

	if _arrived:
		_release_moves()
		if _wait_left <= 0.0 and _step_time >= 0.0:
			_wait_left = step.get("wait", 0.0) + 0.0001
		_wait_left -= delta
		if _wait_left <= 0.0:
			_next_step()


func _next_step() -> void:
	print("demo_tour: step %d done at %.1f s, player at %s" % [_step, Time.get_ticks_msec() / 1000.0, _player.global_position])
	_step += 1
	_step_time = 0.0
	_arrived = false
	_wait_left = 0.0
	_dashed = false
	_stuck = 0.0


## Presses the move actions (8 directions) that best match a world direction.
func _steer(world_dir: Vector3) -> void:
	var right := _camera.global_basis.x
	var forward := -_camera.global_basis.z
	right.y = 0.0
	forward.y = 0.0
	right = right.normalized()
	forward = forward.normalized()
	var d := world_dir.normalized()
	var x := d.dot(right)
	var y := d.dot(forward)
	# 8-way: press an axis when its share is above sin(22.5°).
	var threshold := 0.38
	_set_action("move_right", x > threshold)
	_set_action("move_left", x < -threshold)
	_set_action("move_up", y > threshold)
	_set_action("move_down", y < -threshold)


func _set_action(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _release_moves() -> void:
	for a in ["move_right", "move_left", "move_up", "move_down"]:
		Input.action_release(a)


func _tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)


func _finish() -> void:
	_ending = true
	_release_moves()
	var t := create_tween()
	t.tween_property(_fade, "modulate:a", 1.0, FADE_TIME)
	t.tween_callback(get_tree().quit)
