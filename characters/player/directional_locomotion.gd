class_name DirectionalLocomotion
extends AnimationNodeBlendTree
## Warrior locomotion relative to facing. Each run occupies one second on
## the shared timeline, so a change of direction keeps the same planted foot.
## The caller supplies measured local velocity (m/s), never movement input.
## A parameter prefix lets the preview and the Attack state's leg layer share this graph.

const CLIPS := [&"run", &"run_backward", &"run_left", &"run_right"]
const AXES := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]

var _strides: Array[float] = []


func _init() -> void:
	var library: AnimationLibrary = load("res://characters/animations/sword_and_shield.res")
	var runs := AnimationNodeBlendSpace2D.new()
	runs.sync = true
	for i in CLIPS.size():
		var clip := AnimationNodeAnimation.new()
		clip.animation = StringName("sword/" + CLIPS[i])
		clip.use_custom_timeline = true
		clip.timeline_length = 1.0
		clip.stretch_time_scale = true
		clip.loop_mode = Animation.LOOP_LINEAR
		runs.add_blend_point(clip, AXES[i], -1, CLIPS[i])
		_strides.append(library.get_animation(CLIPS[i]).get_meta(&"stride_m"))
	var idle := AnimationNodeAnimation.new()
	idle.animation = &"sword/idle_1"
	var mix := AnimationNodeBlend2.new()
	mix.sync = true
	add_node(&"Idle", idle)
	add_node(&"Runs", runs)
	add_node(&"Cadence", AnimationNodeTimeScale.new())
	add_node(&"Movement", mix)
	connect_node(&"Cadence", 0, &"Runs")
	connect_node(&"Movement", 0, &"Idle")
	connect_node(&"Movement", 1, &"Cadence")
	connect_node(&"output", 0, &"Movement")


func update(tree: AnimationTree, velocity: Vector2, top_speed: float, prefix := "parameters/") -> void:
	var speed := velocity.length()
	var weight := clampf(speed / top_speed, 0.0, 1.0)
	tree.set(prefix + "Movement/blend_amount", weight)
	if is_zero_approx(speed):
		tree.set(prefix + "Cadence/scale", 0.0)
		return
	# Weight by cycles per second on each axis. A diagonal stride is
	# shorter than an axial one because the two foot paths are blended.
	var cycles := Vector2.ZERO
	for i in AXES.size():
		var axis: Vector2 = AXES[i]
		cycles += axis * maxf(velocity.dot(axis), 0.0) / _strides[i]
	var rate := absf(cycles.x) + absf(cycles.y)
	tree.set(prefix + "Runs/blend_position", cycles / rate)
	tree.set(prefix + "Cadence/scale", rate / weight)
