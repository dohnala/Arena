class_name GroundCracks
extends Node3D
## Glowing cracks burst into the floor by a heavy strike: burst() spreads
## them out from a point, over a faint scorch that spreads a little behind;
## they glow, cool from the rim inwards and fade a while later. Their size
## follows the strike's radius, so a wider hit cracks a wider circle. Left in the world where
## they were made (they don't follow the node); several can be out at once.
## A flat quad just above the floor, drawn with ground_crack.gdshader. Only
## the part over the floor shows: when it bursts, a grid of short rays down
## finds where the floor is (its collision), and that map clips the quad, so
## nothing hangs out over an edge. Purely visual; off on the headless server.

const CRACK_SHADER := preload("res://assets/shaders/ground_crack.gdshader")
const CRACK_TEXTURE := preload("res://assets/vfx/ground_crack.png")

## How far the cracks reach, as a part of the strike's radius (1.1: a
## tenth further than it).
@export var reach := 1.1
## How long (s) the cracks, and the scorch under them, take to spread out to
## their full size.
@export var spread_time := 0.15
@export var scorch_spread_time := 0.35
## How long (s) the cracks glow before they're cold.
@export var glow_time := 1.0
## How long (s) the scorch stays after the strike, and then takes to fade.
@export var linger := 2.0
@export var fade_time := 1.0
## Height (m) above the floor the quad lies at (no flicker with the floor).
@export var lift := 0.02
## How many rays across the floor map is (each way); more: a sharper edge.
@export var mask_resolution := 40
## How far (m) above or below the strike's floor a surface still counts as
## the floor.
@export var floor_tolerance := 0.2

var _mesh: QuadMesh
## Live cracks: [node, age (s)].
var _cracks: Array = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	var material := ShaderMaterial.new()
	material.shader = CRACK_SHADER
	material.set_shader_parameter(&"crack_texture", CRACK_TEXTURE)
	_mesh = QuadMesh.new()
	_mesh.orientation = PlaneMesh.FACE_Y
	_mesh.size = Vector2(2.0, 2.0)  # Scaled to the strike's radius.
	_mesh.material = material


## Bursts cracks into the floor at `point` (its height is the floor's) for a
## strike of `radius` (m), turned a random way.
func burst(point: Vector3, radius: float) -> void:
	if _mesh == null:
		return
	var crack := MeshInstance3D.new()
	crack.mesh = _mesh
	crack.top_level = true
	crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crack)
	var turn := Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * radius * reach)
	crack.global_transform = Transform3D(turn, point + Vector3(0, lift, 0))
	var material: ShaderMaterial = _mesh.material.duplicate()
	material.set_shader_parameter(&"floor_mask", _floor_mask(crack.global_transform, point.y))
	crack.material_override = material
	_cracks.append([crack, 0.0])
	_show(crack, 0.0)


func _process(delta: float) -> void:
	for i in range(_cracks.size() - 1, -1, -1):
		var entry: Array = _cracks[i]
		entry[1] += delta
		if entry[1] >= linger + fade_time:
			entry[0].queue_free()
			_cracks.remove_at(i)
		else:
			_show(entry[0], entry[1])


## Shows `crack` as it is `age` seconds after the strike.
func _show(crack: MeshInstance3D, age: float) -> void:
	crack.set_instance_shader_parameter(&"spread", _ease_out(age / spread_time))
	crack.set_instance_shader_parameter(&"scorch_spread", _ease_out(age / scorch_spread_time))
	crack.set_instance_shader_parameter(&"heat", clampf(1.0 - age / glow_time, 0.0, 1.0))
	crack.set_instance_shader_parameter(&"fade", clampf(1.0 - (age - linger) / fade_time, 0.0, 1.0))


## Where the floor is under a crack placed at `place` (the quad spans -1..1
## along its x and z), as a mask in its UV: white where a ray down finds a
## static surface within floor_tolerance of `floor_y`, black elsewhere (over
## an edge, or under something standing higher).
func _floor_mask(place: Transform3D, floor_y: float) -> ImageTexture:
	var space := get_world_3d().direct_space_state
	var size := mask_resolution
	var image := Image.create(size, size, false, Image.FORMAT_L8)
	var query := PhysicsRayQueryParameters3D.new()
	for y in size:
		for x in size:
			var on_quad := Vector3((x + 0.5) / size * 2.0 - 1.0, 0.0, (y + 0.5) / size * 2.0 - 1.0)
			var at := place * on_quad
			query.from = Vector3(at.x, floor_y + 0.5, at.z)
			query.to = Vector3(at.x, floor_y - 0.5, at.z)
			query.exclude = []
			var found := false
			# Rays pass through characters (they stand on the floor).
			for i in 4:
				var hit := space.intersect_ray(query)
				if hit.is_empty():
					break
				if hit.collider is StaticBody3D:
					found = absf(hit.position.y - floor_y) <= floor_tolerance
					break
				query.exclude = query.exclude + [hit.rid]
			image.set_pixel(x, y, Color.WHITE if found else Color.BLACK)
	return ImageTexture.create_from_image(image)


## Quick at first, slowing to a stop at 1 (`t`: 0..1 of the way).
static func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)
