class_name SpawnRift
extends Node3D
## The herald of a spawning enemy: run() draws a burning rune circle on the
## floor (spawn_rift.gdshader on a flat quad), brightening while embers rise
## from its rim and rings of fire close in on it, ever faster, for
## `telegraph` s; then it fades while the enemy forms (BodyDissolve,
## appearing) over `fade` s. Frees itself when all is out. Put it in the world, not on
## the enemy (it outlives it if that dies at once). Purely visual; frees
## itself at once on the headless server.

const SHADER := preload("res://assets/shaders/spawn_rift.gdshader")
## How far (× radius) the rings start out (the shader's `outer`).
const OUTER := 1.6

## Radius (m) of the circle.
@export var radius := 1.1
## The circle's look: white lines on black, brightness = glow (null: drawn
## procedurally). Seen from above, its top towards -Z.
@export var rune_texture: Texture2D = preload("res://assets/vfx/spawn_rune.png")
## Height (m) above the floor (above the gold border strips and the ichor
## stains).
@export var lift := 0.03
## Embers rising from the rim while it burns.
@export var ember_count := 36

## One shared material per rune texture (null: procedural).
static var _materials: Dictionary[Object, ShaderMaterial] = {}

var _circle: MeshInstance3D
var _embers: GPUParticles3D
var _age := 0.0
var _telegraph := 1.5
var _fade := 1.4
var _done_burning := false


## Burns for `telegraph` s, then fades over `fade` s.
func run(telegraph: float, fade: float) -> void:
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	_telegraph = telegraph
	_fade = fade
	var material: ShaderMaterial = _materials.get(rune_texture)
	if material == null:
		material = ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"outer", OUTER)
		material.set_shader_parameter(&"rune_texture", rune_texture)
		material.set_shader_parameter(&"use_rune_texture", rune_texture != null)
		_materials[rune_texture] = material
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	quad.size = Vector2.ONE * radius * 2.0 * OUTER
	_circle = MeshInstance3D.new()
	_circle.mesh = quad
	_circle.material_override = material
	_circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_circle.position.y = lift
	add_child(_circle)
	_embers = _make_embers()
	add_child(_embers)
	_show(0.0)


func _process(delta: float) -> void:
	if _circle == null:
		return
	_age += delta
	if not _done_burning and _age >= _telegraph:
		_done_burning = true
		_embers.emitting = false
		# Once it has faded and its last embers are out.
		get_tree().create_timer(maxf(_fade, _embers.lifetime)).timeout.connect(queue_free)
	_show(_age)


func _show(age: float) -> void:
	var reveal := clampf(age / (_telegraph * 0.6), 0.0, 1.0)
	var glow: float
	if age < _telegraph:
		# Brightening as it burns, with a quickening pulse.
		var t := age / _telegraph
		glow = lerpf(0.35, 1.0, t) * (0.85 + 0.15 * sin(age * lerpf(6.0, 18.0, t)))
	else:
		# Fading out.
		var t := (age - _telegraph) / _fade
		glow = maxf(1.0 - t, 0.0)
		if t >= 1.0:
			_circle.visible = false
	_circle.set_instance_shader_parameter(&"reveal", reveal)
	_circle.set_instance_shader_parameter(&"glow", glow)
	_circle.set_instance_shader_parameter(&"spin", age * 0.4)
	_circle.set_instance_shader_parameter(&"charge", clampf(age / _telegraph, 0.0, 1.0))


func _make_embers() -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = ember_count
	particles.lifetime = 1.2
	particles.local_coords = false
	particles.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	process.emission_ring_axis = Vector3.UP
	process.emission_ring_radius = radius * 0.88
	process.emission_ring_inner_radius = radius * 0.6
	process.emission_ring_height = 0.05
	process.direction = Vector3.UP
	process.spread = 15.0
	process.initial_velocity_min = 0.4
	process.initial_velocity_max = 1.2
	process.gravity = Vector3(0, 0.6, 0)
	process.scale_min = 0.5
	process.scale_max = 1.2
	var gradient := Gradient.new()
	# Additive: black is out.
	gradient.set_color(0, Color(3.0, 1.6, 0.6))
	gradient.set_color(1, Color(0, 0, 0))
	gradient.add_point(0.4, Color(2.0, 0.6, 0.1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	process.color_ramp = ramp
	particles.process_material = process
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = BodyDissolve.dot_texture()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.045, 0.045)
	quad.material = material
	particles.draw_pass_1 = quad
	particles.position.y = lift
	return particles
