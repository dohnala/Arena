class_name DustPuffs
extends GPUParticles3D
## Faint dust kicked up from the ground: soft, mostly see-through puffs that
## drift up and out, grow and fade. Left in the world where they were made
## (they don't follow the node). Builds its own particle setup from the
## settings below, so it can be dropped anywhere: turn it on with
## set_active() while something drags along the ground (the charge), or
## burst it once for an impact (one_shot + restart()). Purely visual; off on
## the headless server.

const PUFF_SHADER := preload("res://assets/shaders/dust_puff.gdshader")

## Colour of the dust; its alpha is how solid a puff gets at most.
@export var dust_color := Color(0.62, 0.56, 0.5, 0.3)
## Size (m) of a puff when it appears, and how much it grows by the end.
@export var puff_size := 0.7
## Each puff starts at a random part of puff_size between these.
@export var size_range := Vector2(0.4, 1.3)
@export var growth := 2.0
## Area (half-extents, m) the puffs start in, around this node: wider than
## the body, so they rise beside its path, not in one line.
@export var area := Vector3(0.75, 0.05, 0.75)
## How fast (m/s) the puffs drift out, and how widely (degrees from up).
@export var drift := Vector2(0.3, 0.9)
@export_range(0.0, 180.0) var spread := 70.0
## How quickly the puffs slow down (higher: a quick push, then a hang).
@export var damping := Vector2(1.0, 2.0)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		emitting = false
		return
	local_coords = false
	visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 4, 12))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = area
	process.direction = Vector3.UP
	process.spread = spread
	process.initial_velocity_min = drift.x
	process.initial_velocity_max = drift.y
	process.gravity = Vector3.ZERO
	process.damping_min = damping.x
	process.damping_max = damping.y
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -40.0
	process.angular_velocity_max = 40.0
	process.scale_min = size_range.x
	process.scale_max = size_range.y
	var scale := Curve.new()
	scale.max_value = growth
	scale.add_point(Vector2(0.0, 1.0))
	scale.add_point(Vector2(1.0, growth))
	var scale_texture := CurveTexture.new()
	scale_texture.curve = scale
	process.scale_curve = scale_texture
	process.color = dust_color
	# Fades in quickly, then slowly out.
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	process.color_ramp = fade_texture
	process_material = process

	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	var noise_texture := NoiseTexture2D.new()
	noise_texture.noise = noise
	noise_texture.seamless = true
	noise_texture.width = 128
	noise_texture.height = 128
	var material := ShaderMaterial.new()
	material.shader = PUFF_SHADER
	material.set_shader_parameter(&"noise_texture", noise_texture)
	material.set_shader_parameter(&"size", puff_size)
	var quad := QuadMesh.new()
	quad.size = Vector2(puff_size, puff_size)
	quad.material = material
	draw_pass_1 = quad


## Starts (true) or stops (false) kicking up dust; puffs already made fade
## out on their own.
func set_active(value: bool) -> void:
	if DisplayServer.get_name() != "headless":
		emitting = value


## Throws one cloud of dust at `point` (on the floor; for one_shot puffs),
## starting within `extent` (m) of it; a cloud still in the air is cut
## short.
func burst(point: Vector3, extent: float) -> void:
	if DisplayServer.get_name() == "headless" or process_material == null:
		return
	(process_material as ParticleProcessMaterial).emission_box_extents = Vector3(extent, area.y, extent)
	global_position = point
	restart()
