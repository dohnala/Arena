class_name IchorSpray
extends GPUParticles3D
## Dark ichor out of a wounded undead: burst() throws a spray of drops from
## the wound, away from the blow and a little up; they arc down under gravity
## and fade. Where they land, dark stains (ichor_splat_*.png on flat quads
## just above the floor, ichor_stain.gdshader) appear
## on the floor a moment later, their flung drops pointing the way the spray
## flew, and fade after a while. Heavy hits spray harder, further and leave
## more stains. Left in the world where they were made (they don't follow
## the node; the stains outlive it). Purely visual; off on the headless
## server. Warrior blood keeps the incoming swing's vertical component and
## uses outlined red drops without the undead's persistent floor stains.

const DROP_SHADER := preload("res://assets/shaders/ichor_drop.gdshader")
const SPLATS: Array[Texture2D] = [
	preload("res://assets/vfx/ichor_splat_0.png"),
	preload("res://assets/vfx/ichor_splat_1.png"),
	preload("res://assets/vfx/ichor_splat_2.png"),
]
const STAIN_SHADER := preload("res://assets/shaders/ichor_stain.gdshader")
## Physics layer of the level (the floor the stains land on).
const FLOOR_MASK := 1 << 0
## Height (m) of the stains above the floor (above the floor's gold border
## strips, 1 cm up).
const STAIN_LIFT := 0.015

## The stains' 1 m quad, and one material per splat texture (shared).
static var _stain_mesh: PlaneMesh
static var _stain_materials: Array[ShaderMaterial] = []
static var _stains_made := 0

var _blood := false

## Drops in a heavy hit's spray; a light hit throws light_share of them.
@export var drop_count := 70
@export_range(0.0, 1.0) var light_share := 0.55
## How fast (m/s) the drops leave the wound (a heavy hit: × heavy_boost).
@export var speed := Vector2(2.5, 5.5)
@export var heavy_boost := 1.35
## How widely (degrees) the spray fans out around its direction.
@export_range(0.0, 90.0) var spread := 32.0
## How long (s) a drop flies at most.
@export var drop_lifetime := 0.75
## Size (m) of a drop: width and length along its flight.
@export var drop_size := Vector2(0.06, 0.15)
## Stains a light / heavy hit leaves on the floor.
@export var stains := Vector2i(2, 4)
## Size (m) of a stain, and how far (m) from the wound's foot they land.
@export var stain_size := Vector2(0.6, 1.1)
@export var stain_distance := Vector2(0.35, 1.5)
## How long (s) a stain stays fully dark, then takes to fade away.
@export var stain_time := 6.0
@export var stain_fade := 3.0


static func burst_blood(host: Node, point: Vector3, blow: Vector3, count: int) -> void:
	var spray := IchorSpray.new()
	spray._blood = true
	spray.drop_count = count
	spray.light_share = 1.0
	spray.drop_size = Vector2(0.078, 0.17)
	spray.drop_lifetime = 0.53
	spray.speed = Vector2(3.0, 5.2)
	spray.spread = 27.0
	host.add_child(spray)
	spray.finished.connect(spray.queue_free)
	spray.burst(point, blow, false)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		emitting = false
		return
	emitting = false
	one_shot = true
	explosiveness = 0.95
	amount = drop_count
	lifetime = drop_lifetime
	local_coords = false
	top_level = true
	visibility_aabb = AABB(Vector3(-4, -3, -4), Vector3(8, 6, 8))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.08
	process.spread = spread
	process.gravity = Vector3(0, -14, 0)
	process.scale_min = 0.5
	process.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.7, Color(1, 1, 1, 1))
	var fade_texture := GradientTexture1D.new()
	fade_texture.gradient = fade
	process.color_ramp = fade_texture
	process_material = process
	var material := ShaderMaterial.new()
	material.shader = DROP_SHADER
	if _blood:
		material.set_shader_parameter(&"deep_color", Color("#770b16"))
		material.set_shader_parameter(&"sheen_color", Color("#b91d21"))
		material.set_shader_parameter(&"border", 0.43)
	var quad := QuadMesh.new()
	quad.size = drop_size
	quad.material = material
	draw_pass_1 = quad
	if not _blood and _stain_mesh == null:
		_stain_mesh = PlaneMesh.new()
		_stain_mesh.size = Vector2.ONE
		for texture in SPLATS:
			var stain_material := ShaderMaterial.new()
			stain_material.shader = STAIN_SHADER
			stain_material.set_shader_parameter(&"splat", texture)
			_stain_materials.append(stain_material)


## A spray out of `point` (world), flung along `direction` (away from the
## blow; tilted up a little here). `heavy`: a heavy hit.
func burst(point: Vector3, direction: Vector3, heavy: bool) -> void:
	var process := process_material as ParticleProcessMaterial
	if process == null:
		return
	if not _blood:
		direction.y = 0.0
	if direction.length_squared() < 0.0001:
		direction = Vector3.FORWARD
	direction = direction.normalized()
	var boost := heavy_boost if heavy else 1.0
	global_transform = Transform3D(Basis.IDENTITY, point)
	process.direction = (direction + Vector3.UP * 0.45).normalized()
	process.initial_velocity_min = speed.x * boost
	process.initial_velocity_max = speed.y * boost
	amount_ratio = 1.0 if heavy else light_share
	restart()
	if not _blood:
		_stain(point, direction, stains.y if heavy else stains.x, boost)


## Leaves `count` stains on the floor ahead of the wound's foot along
## `direction`, each appearing about when its drops land.
func _stain(point: Vector3, direction: Vector3, count: int, boost: float) -> void:
	var space := get_world_3d().direct_space_state
	var host := get_tree().current_scene
	if space == null or host == null:
		return
	for i in count:
		var aside := direction.rotated(Vector3.UP, randf_range(-0.5, 0.5))
		var distance := randf_range(stain_distance.x, stain_distance.y) * boost
		var at := point + aside * distance
		var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 3.0, FLOOR_MASK)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var stain := MeshInstance3D.new()
		var size := randf_range(stain_size.x, stain_size.y) * boost
		stain.mesh = _stain_mesh
		stain.material_override = _stain_materials.pick_random()
		stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stain.set_instance_shader_parameter(&"fade", 0.0)
		host.add_child(stain)
		# Just above the floor (a little apart, so overlapping stains don't
		# flicker); the texture's flung drops (+X) point the way its drops flew.
		var lift := STAIN_LIFT + _stains_made % 8 * 0.001
		_stains_made += 1
		stain.global_transform = Transform3D(Basis(Vector3.UP, atan2(-aside.z, aside.x)).scaled(Vector3(size, 1, size)), hit.position + Vector3.UP * lift)
		var tween := stain.create_tween()
		tween.tween_interval(0.12 + distance * 0.12)
		tween.tween_method(_set_fade.bind(stain), 0.0, 1.0, 0.08)
		tween.tween_interval(stain_time)
		tween.tween_method(_set_fade.bind(stain), 1.0, 0.0, stain_fade)
		tween.tween_callback(stain.queue_free)


static func _set_fade(value: float, stain: MeshInstance3D) -> void:
	stain.set_instance_shader_parameter(&"fade", value)
