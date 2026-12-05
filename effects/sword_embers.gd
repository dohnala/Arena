class_name SwordEmbers
extends GPUParticles3D
## A sword trail made of embers: while a swing's arc burns (see SwordArcs),
## sweep() gets the blade's inner and outer edge every frame, and the strip
## the blade swept since the frame before fills with small embers. Each one
## stays about where it was born, burns white-yellow, then orange and red,
## and turns into a puff of dark smoke that fades; sizes and lifetimes vary.
## Some are big and soft, filling the trail in; the rest are small and sharp
## on top, for detail. The embers only fill the outer part of the blade's
## sweep (width_part), a narrower trail than the ribbon's.
## Left in the world where they were made (they don't follow the player).
##
## One particle system, two draw passes over the same embers: the fire
## (additive) and the smoke (darkening). Motion: sword_ember_process.gdshader;
## look: sword_ember_fire.gdshader and sword_ember_smoke.gdshader. Purely
## visual; off on the headless server.

const MOTION_SHADER := preload("res://assets/shaders/sword_ember_process.gdshader")
const FIRE_SHADER := preload("res://assets/shaders/sword_ember_fire.gdshader")
const SMOKE_SHADER := preload("res://assets/shaders/sword_ember_smoke.gdshader")
## A flame wisp, tip up, twice as tall as wide.
const FLAME_TEXTURE := preload("res://assets/vfx/sword_ember.png")

## Embers born per second while sweeping (more: a denser, more solid trail).
@export var rate := 9000.0
## Embers per metre the blade's outer edge sweeps (fewer when it moves
## slowly, so the trail is as dense all along); up to `rate`.
@export var density := 160.0
## How long (s) an ember lives at most, fire and smoke.
@export var ember_lifetime := 0.35
## Part of the blade's sweep, from its outer edge in, that the embers fill.
@export_range(0.1, 1.0) var width_part := 0.4
## Brightness of the fire (above 1 it blooms with the level's glow).
@export var intensity := 2.2:
	set(value):
		intensity = value
		if draw_pass_1:
			(draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter(&"intensity", value)

var _motion: ShaderMaterial
var _last := PackedVector3Array()
var _sweeping := false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		emitting = false
		return
	amount = int(rate * ember_lifetime)
	lifetime = ember_lifetime
	explosiveness = 0.0
	# Every frame: each frame's embers fill that frame's strip.
	fixed_fps = 0
	interpolate = false
	local_coords = false
	visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 8, 16))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Facing the camera, each flame lined up with its flight (the sweep).
	transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	draw_order = GPUParticles3D.DRAW_ORDER_INDEX
	_motion = ShaderMaterial.new()
	_motion.shader = MOTION_SHADER
	process_material = _motion
	draw_passes = 2
	draw_pass_1 = _quad(FIRE_SHADER, Vector2(0.5, 1.0))
	(draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter(&"flame_texture", FLAME_TEXTURE)
	draw_pass_2 = _quad(SMOKE_SHADER, Vector2(0.6, 0.6))
	intensity = intensity
	emitting = true


func _quad(shader: Shader, quad_size: Vector2) -> QuadMesh:
	var material := ShaderMaterial.new()
	material.shader = shader
	var quad := QuadMesh.new()
	quad.size = quad_size
	quad.material = material
	return quad


## The blade's edges now (world): [inner, outer]; `inner_ratio`: the inner
## edge's distance from the swing's centre as a part of the outer's. Call
## every frame the trail burns.
func sweep(edges: PackedVector3Array, inner_ratio: float) -> void:
	if _motion == null:
		return
	edges = PackedVector3Array([edges[0].lerp(edges[1], 1.0 - width_part), edges[1]])
	inner_ratio = lerpf(inner_ratio, 1.0, 1.0 - width_part)
	var from := _last if _sweeping and _last.size() == 2 else edges
	var due := rate * get_process_delta_time()
	var wanted := from[1].distance_to(edges[1]) * density
	_motion.set_shader_parameter(&"keep", clampf(wanted / maxf(due, 1.0), 0.0, 1.0))
	_motion.set_shader_parameter(&"from_inner", from[0])
	_motion.set_shader_parameter(&"from_outer", from[1])
	_motion.set_shader_parameter(&"to_inner", edges[0])
	_motion.set_shader_parameter(&"to_outer", edges[1])
	_motion.set_shader_parameter(&"inner_ratio", inner_ratio)
	_motion.set_shader_parameter(&"sweeping", 1.0)
	_last = edges
	_sweeping = true


## Flow mode (a thrust): the embers start at `point` (world, ahead of the
## blade; along its path since the frame before) and part to both sides,
## at up to `speed` (m/s), across the thrust in the camera's plane; `slow`:
## how fast they slow down (per second; speed / slow: about how far aside
## they go); `size`: scales the embers' size. Call every frame instead of
## sweep().
func flow(point: Vector3, speed: float, slow: float, size := 1.0) -> void:
	if _motion == null:
		return
	var from := _last[1] if _sweeping and _last.size() == 2 else point
	var way := point - from
	var camera := get_viewport().get_camera_3d()
	if way.length_squared() > 1e-6 and camera != null:
		var side := way.cross(camera.global_basis.z)
		if side.length_squared() > 1e-8:
			_motion.set_shader_parameter(&"flow_side", side.normalized())
	var due := rate * get_process_delta_time()
	_motion.set_shader_parameter(&"keep", clampf(way.length() * density / maxf(due, 1.0), 0.0, 1.0))
	_motion.set_shader_parameter(&"from_inner", from)
	_motion.set_shader_parameter(&"from_outer", from)
	_motion.set_shader_parameter(&"to_inner", point)
	_motion.set_shader_parameter(&"to_outer", point)
	_motion.set_shader_parameter(&"flowing", 1.0)
	_motion.set_shader_parameter(&"flow_speed", speed)
	_motion.set_shader_parameter(&"drag", slow)
	_motion.set_shader_parameter(&"flow_size", size)
	_motion.set_shader_parameter(&"sweeping", 1.0)
	_last = PackedVector3Array([point, point])
	_sweeping = true


## No trail burns: no new embers (those alive burn out).
func stop() -> void:
	if _motion == null or not _sweeping:
		return
	_motion.set_shader_parameter(&"sweeping", 0.0)
	_sweeping = false
