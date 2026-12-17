class_name BodyDissolve
extends Node3D
## Burns a body away (death) or into being (a spawn). run() gives every mesh
## of the body a body_dissolve.gdshader copy of its own material and moves
## the burning front through it over `duration`: dying, it burns from the
## top down; appearing, it fills in from the feet up. Its front glows
## ember-orange and embers and flakes of ash rise from it, or (`ashen`) it
## crumbles dark: the front a crust of grey ash over black char, shedding
## black flakes of ash that fall and a dark dust that drifts up. Emits `finished` at the end (appearing, the body
## gets its own materials back). Purely visual: on the headless server it
## finishes at once.
## The emitter footprint follows the final pose, standing or prone.

signal finished

const SHADER := preload("res://assets/shaders/body_dissolve.gdshader")

## How long (s) the burn takes.
@export var duration := 1.4
## Half-size of the particle source along local X and Z (m).
@export var emission_extents := Vector2(0.25, 0.25)
## Colour (HDR: above 1 glows) of the burning edge and the embers.
@export var edge_color := Color(1.0, 0.42, 0.08)
## Embers and ash flakes released over the whole burn.
@export var ember_count := 70
@export var ash_count := 60
## Crumbles into dark ash instead of burning (no glow, no embers).
@export var ashen := false
## Ashen: the colour of the ash crust at the front.
@export var ash_color := Color(0.3, 0.28, 0.26)
## Ashen: black flakes that fall and dust motes that drift up, over the
## whole crumble.
@export var flake_count := 120
@export var dust_count := 30

static var _noise: NoiseTexture2D

var _materials: Array[ShaderMaterial] = []
## Appearing: [mesh, surface, its own override] to put back at the end.
var _restore: Array = []
## The particles following the front.
var _sprays: Array[GPUParticles3D] = []
var _bottom := 0.0
var _top := 1.0
var _appear := false


## Burns `body` (a model; `height`: its height in m, standing on this
## node's origin) away, or (`appear`) into being.
func run(body: Node3D, height: float, appear := false) -> void:
	_appear = appear
	if DisplayServer.get_name() == "headless":
		finished.emit.call_deferred()
		return
	if _noise == null:
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		var noise := FastNoiseLite.new()
		noise.frequency = 0.02
		noise.fractal_octaves = 3
		_noise.noise = noise
	_bottom = global_position.y
	_top = _bottom + height
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var own := mesh.get_active_material(surface)
			var material := _dissolving(own as BaseMaterial3D)
			_restore.append([mesh, surface, mesh.get_surface_override_material(surface)])
			mesh.set_surface_override_material(surface, material)
			_materials.append(material)
	if ashen:
		_sprays.append(_particles(flake_count, _ash_draw(Vector2(0.045, 0.032), true), _ramp_black(), Vector2(0.2, 0.9), Vector3(0, -2.2, 0), 1.3, 75.0))
		_sprays.append(_particles(dust_count, _ash_draw(Vector2(0.025, 0.025), true), _ramp_black(), Vector2(0.1, 0.4), Vector3(0, 0.3, 0), 1.8, 60.0))
		# Solid black to the end: they shrink away rather than fade (a fading
		# speck turns grey).
		for particles in _sprays:
			(particles.process_material as ParticleProcessMaterial).scale_curve = _shrink()
	else:
		_sprays.append(_particles(ember_count, _ember_draw(), _ramp(true), Vector2(0.4, 1.4), Vector3(0, 0.9, 0), 1.0))
		_sprays.append(_particles(ash_count, _ash_draw(Vector2(0.09, 0.06)), _ramp(false), Vector2(0.2, 0.8), Vector3(0, 0.35, 0), 1.6))
	_set_progress(0.0)
	var tween := create_tween()
	tween.tween_method(_set_progress, 0.0, 1.0, duration)
	tween.tween_callback(_done)


func _set_progress(value: float) -> void:
	for material in _materials:
		material.set_shader_parameter(&"progress", value)
	# The particles rise from about where the front is now.
	var front := lerpf(_bottom, _top, value) if _appear else lerpf(_top, _bottom, value)
	for particles in _sprays:
		particles.global_position = Vector3(global_position.x, front, global_position.z)


func _done() -> void:
	for particles in _sprays:
		particles.emitting = false
	if _appear:
		for entry: Array in _restore:
			(entry[0] as MeshInstance3D).set_surface_override_material(entry[1], entry[2])
	finished.emit()


## A dissolve material drawing like `own`.
func _dissolving(own: BaseMaterial3D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"noise_texture", _noise)
	material.set_shader_parameter(&"bottom", _bottom)
	material.set_shader_parameter(&"top", _top)
	material.set_shader_parameter(&"appear", _appear)
	material.set_shader_parameter(&"edge_color", Color(edge_color.r, edge_color.g, edge_color.b))
	if ashen:
		material.set_shader_parameter(&"edge_energy", 0.0)
		material.set_shader_parameter(&"ash_amount", 1.0)
		material.set_shader_parameter(&"ash_color", ash_color)
	if own:
		material.set_shader_parameter(&"albedo_texture", own.albedo_texture)
		material.set_shader_parameter(&"albedo_color", own.albedo_color)
		material.set_shader_parameter(&"roughness", own.roughness)
		if own.normal_enabled and own.normal_texture:
			material.set_shader_parameter(&"normal_texture", own.normal_texture)
			material.set_shader_parameter(&"use_normal", true)
	return material


## Particles leaving the front (released over the burn, each living up to
## `life` s; `speed`: m/s up and out, within `spread` degrees of up; `lift`:
## their own pull, up or down).
func _particles(count: int, draw: Mesh, ramp: Texture2D, speed: Vector2, lift: Vector3, life: float, spread := 50.0) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = count
	particles.lifetime = life
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 7, 6))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(emission_extents.x, 0.1, emission_extents.y)
	process.direction = Vector3.UP
	process.spread = spread
	process.initial_velocity_min = speed.x
	process.initial_velocity_max = speed.y
	process.gravity = lift
	process.damping_min = 0.5
	process.damping_max = 1.5
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -120.0
	process.angular_velocity_max = 120.0
	process.scale_min = 0.5
	process.scale_max = 1.3
	process.color_ramp = ramp
	particles.process_material = process
	particles.draw_pass_1 = draw
	# Spread over the burn rather than all at once.
	particles.explosiveness = 0.0
	add_child(particles)
	particles.emitting = true
	return particles


## Embers: tiny glowing specks, white-hot to orange to dark red, then out.
func _ember_draw() -> Mesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = dot_texture()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.045, 0.045)
	quad.material = material
	return quad


## Ash: dark flakes or motes of `size` (m), soft and fading as they drift,
## or (`sharp`) solid with a hard edge.
func _ash_draw(size: Vector2, sharp := false) -> Mesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if sharp:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.5
	else:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _sharp_dot() if sharp else dot_texture()
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	return quad


func _ramp(ember: bool) -> GradientTexture1D:
	var gradient := Gradient.new()
	if ember:
		var hot := edge_color * 3.0
		# Additive: black is out.
		gradient.set_color(0, Color(hot.r + 1.0, hot.g + 1.0, hot.b + 0.6))
		gradient.set_color(1, Color(0, 0, 0))
		gradient.add_point(0.12, Color(hot.r, hot.g, hot.b))
		gradient.add_point(0.6, Color(0.9, 0.12, 0.0))
	else:
		gradient.set_color(0, Color(0.22, 0.2, 0.18, 0.0))
		gradient.set_color(1, Color(0.12, 0.11, 0.1, 0.0))
		gradient.add_point(0.15, Color(0.22, 0.2, 0.18, 0.9))
		gradient.add_point(0.7, Color(0.15, 0.14, 0.12, 0.6))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


## Ashen: solid black ash.
func _ramp_black() -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.01, 0.01, 0.01))
	gradient.set_color(1, Color(0.01, 0.01, 0.01))
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


## Ashen: full size most of their life, then shrinking to nothing.
static func _shrink() -> CurveTexture:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.6, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var texture := CurveTexture.new()
	texture.curve = curve
	return texture


static var _dot: GradientTexture2D
static var _sharp: GradientTexture2D


## A crisp round dot (a hard edge, barely softened).
static func _sharp_dot() -> Texture2D:
	if _sharp == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.8, Color(1, 1, 1, 1))
		_sharp = GradientTexture2D.new()
		_sharp.gradient = gradient
		_sharp.fill = GradientTexture2D.FILL_RADIAL
		_sharp.fill_from = Vector2(0.5, 0.5)
		_sharp.fill_to = Vector2(0.5, 0.0)
		_sharp.width = 32
		_sharp.height = 32
	return _sharp


## A soft round dot (fading to transparent black, for both blend modes).
static func dot_texture() -> Texture2D:
	if _dot == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(0, 0, 0, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = gradient
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 32
		_dot.height = 32
	return _dot
