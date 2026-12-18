class_name LandingWarning
extends MeshInstance3D
## One world-space plane for locked jump and swipe warnings. The server clears
## the swipe at impact even if the local countdown finishes a frame early.
## The outer ring stays fixed while the inner ring counts down to impact.
## Only rendered peers create this node. It has no role in hit detection.

const LIFT := 0.04
static var _plane: PlaneMesh
var _material := ShaderMaterial.new()
var _remaining := 0.0
var _duration := 1.0
var _swipe := false


func _ready() -> void:
	hide()
	top_level = true
	set_process(false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2.ONE
	mesh = _plane
	_material.shader = preload("res://assets/shaders/landing_warning.gdshader")
	material_override = _material


func show_swipe(at: Vector3, yaw: float, radius: float, arc: float, across: float, remaining: float, duration: float) -> void:
	# A delayed refresh may advance the line but must never rewind it.
	if visible and _swipe and not multiplayer.is_server():
		remaining = minf(remaining, _remaining)
	_swipe = true
	global_rotation.y = yaw
	_material.set_shader_parameter(&"half_arc", deg_to_rad(arc * 0.5))
	_material.set_shader_parameter(&"sweep", across)
	_show_warning(at, radius, remaining, duration)


func update_warning(at: Vector3, radius: float, remaining: float, duration: float) -> void:
	if remaining <= 0.0:
		cancel()
		return
	_swipe = false
	global_rotation.y = 0.0
	_material.set_shader_parameter(&"half_arc", 0.0)
	_show_warning(at, radius, remaining, duration)


func _show_warning(at: Vector3, radius: float, remaining: float, duration: float) -> void:
	global_position = at + Vector3.UP * LIFT
	# Match the shader's 10% margin beyond the damage boundary.
	scale = Vector3(radius * 2.2, 1.0, radius * 2.2)
	_remaining = remaining
	_duration = duration
	_material.set_shader_parameter(&"progress", 1.0 - remaining / duration)
	show()
	# Offline playback is driven directly by the authoritative clip.
	set_process(not multiplayer.is_server())


func _process(delta: float) -> void:
	_remaining = maxf(0.0, _remaining - delta)
	_material.set_shader_parameter(&"progress", 1.0 - _remaining / _duration)
	if _remaining <= 0.0:
		if _swipe:
			set_process(false)
		else:
			cancel()


func cancel() -> void:
	_remaining = 0.0
	hide()
	set_process(false)
