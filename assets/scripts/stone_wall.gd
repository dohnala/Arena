@tool
class_name StoneWall
extends StaticBody3D
## A box wall measured in stones.
##
## Set the size in whole stones; the wall builds its own BoxMesh and
## BoxShape3D, and tells the wall shader how thick it is (so the stone
## pattern folds seamlessly over the top edge).
##
## Orientation: length runs along local Z, thickness along local X, height
## along Y. The local +X side is the "inner" face (the one the camera sees);
## rotate the wall by 180 degrees if it faces the wrong way.
##
## The origin is the BOTTOM-LEFT corner of the inner face, as seen from in
## front of that face:
##   - length_stones grows to the right (local -Z),
##   - height_stones grows up (+Y),
##   - thickness_stones grows backwards, away from the viewer (local -X),
##     so the inner face stays put when the thickness changes.
## Place the wall at y = 0 to stand on the floor.

@export_range(1, 200) var length_stones: int = 4:
	set(v):
		length_stones = v
		_rebuild()
@export_range(1, 20) var thickness_stones: int = 1:
	set(v):
		thickness_stones = v
		_rebuild()
@export_range(1, 50) var height_stones: int = 2:
	set(v):
		height_stones = v
		_rebuild()
## Size of one stone in metres. Must match the wall material's texture
## scale: side_repeat_m divided by the number of stone rows in the texture
## (8 m / 8 rows = 1 m for the temple's grid-aligned stone texture).
@export var stone_size_m: float = 1.0:
	set(v):
		stone_size_m = max(v, 0.01)
		_rebuild()
@export var material: Material:
	set(v):
		material = v
		_rebuild()


func _ready() -> void:
	_rebuild()


## Size of the wall in metres (X = thickness, Y = height, Z = length).
func get_size_m() -> Vector3:
	return Vector3(thickness_stones, height_stones, length_stones) * stone_size_m


func _rebuild() -> void:
	if not is_inside_tree():
		return
	var size := get_size_m()
	# Box centre relative to the bottom-left corner of the inner (+X) face.
	var centre := Transform3D(Basis.IDENTITY, Vector3(-size.x * 0.5, size.y * 0.5, -size.z * 0.5))

	# Several walls can come from the same prop scene and share its mesh and
	# shape, so a resource is never resized in place: a wall gets its own new
	# one only when its size differs. Unchanged properties are left alone so
	# the level scene doesn't fill up with needless overrides.
	var mesh_node := get_node_or_null("Mesh") as MeshInstance3D
	if mesh_node == null:
		mesh_node = MeshInstance3D.new()
		mesh_node.name = "Mesh"
		add_child(mesh_node)
		mesh_node.owner = owner if owner else self
	var box := mesh_node.mesh as BoxMesh
	if box == null or not box.size.is_equal_approx(size):
		box = BoxMesh.new()
		box.size = size
		mesh_node.mesh = box
	if not mesh_node.transform.is_equal_approx(centre):
		mesh_node.transform = centre
	if material and mesh_node.get_surface_override_material(0) != material:
		mesh_node.set_surface_override_material(0, material)
	var current_thickness = mesh_node.get_instance_shader_parameter("wall_thickness_m")
	if current_thickness == null or not is_equal_approx(float(current_thickness), size.x):
		mesh_node.set_instance_shader_parameter("wall_thickness_m", size.x)

	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node == null:
		shape_node = CollisionShape3D.new()
		shape_node.name = "CollisionShape3D"
		add_child(shape_node)
		shape_node.owner = owner if owner else self
	var shape := shape_node.shape as BoxShape3D
	if shape == null or not shape.size.is_equal_approx(size):
		shape = BoxShape3D.new()
		shape.size = size
		shape_node.shape = shape
	if not shape_node.transform.is_equal_approx(centre):
		shape_node.transform = centre
