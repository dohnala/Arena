@tool
class_name Dummy
extends CharacterBody3D
## Training dummy: a capsule that stands still and (unless small) blocks
## movement, for trying out attacks. No behaviour, health or movement yet.
##
## Pick `size` to imitate small, medium (player-sized) or big enemies, or
## CUSTOM to set radius and height directly. The capsule stands on the floor
## at the node's origin, whatever its size. In the "enemies" group.

enum Size { SMALL, MEDIUM, BIG, CUSTOM }

## Radius and height (m) of each size. MEDIUM matches the player's capsule.
const SIZES := {
	Size.SMALL: Vector2(0.35, 1.5),
	Size.MEDIUM: Vector2(0.5, 2.75),
	Size.BIG: Vector2(1.1, 4.5),
}
## Collision radius as a fraction of the visible radius, per size; 0 turns
## collision off. Small enemies don't block at all, so the player can run
## through a pack (and reach them to attack) instead of getting stuck on it.
const COLLISION_SCALES := {
	Size.SMALL: 0.0,
	Size.MEDIUM: 1.0,
	Size.BIG: 1.0,
}

@export var size: Size = Size.MEDIUM:
	set(value):
		size = value
		notify_property_list_changed()
		_rebuild()
## Used when size is CUSTOM.
@export_range(0.1, 4.0, 0.05, "suffix:m") var custom_radius: float = 0.5:
	set(value):
		custom_radius = value
		_rebuild()
## Used when size is CUSTOM. At least twice the radius (a capsule can't be
## shorter than its two end caps).
@export_range(0.2, 10.0, 0.05, "suffix:m") var custom_height: float = 2.75:
	set(value):
		custom_height = value
		_rebuild()
## Used when size is CUSTOM: collision radius as a fraction of the radius;
## 0 turns collision off.
@export_range(0.0, 1.0, 0.05) var custom_collision_scale: float = 1.0:
	set(value):
		custom_collision_scale = value
		_rebuild()
@export var color := Color(0.72, 0.56, 0.36):
	set(value):
		color = value
		_rebuild()


func _ready() -> void:
	_rebuild()


## Capsule radius (m) for the current size.
func get_radius() -> float:
	return _dimensions().x


## Capsule height (m) for the current size.
func get_height() -> float:
	return _dimensions().y


## Collision capsule radius (m): narrower than the visible one for small sizes.
func get_collision_radius() -> float:
	var factor: float = custom_collision_scale if size == Size.CUSTOM else COLLISION_SCALES[size]
	return _dimensions().x * factor


## Whether the dummy blocks movement (false when its collision scale is 0).
func blocks_movement() -> bool:
	return get_collision_radius() > 0.0


func _dimensions() -> Vector2:
	if size == Size.CUSTOM:
		return Vector2(custom_radius, maxf(custom_height, custom_radius * 2.0))
	return SIZES[size]


## New shape, mesh and material each time, so dummies never share (and resize)
## each other's resources.
func _rebuild() -> void:
	if not is_node_ready():
		return
	var dimensions := _dimensions()
	var shape := CapsuleShape3D.new()
	shape.radius = maxf(get_collision_radius(), 0.01)
	shape.height = dimensions.y
	$CollisionShape3D.shape = shape
	$CollisionShape3D.disabled = not blocks_movement()
	$CollisionShape3D.position = Vector3(0, dimensions.y / 2.0, 0)
	var mesh := CapsuleMesh.new()
	mesh.radius = dimensions.x
	mesh.height = dimensions.y
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	mesh.material = material
	$Mesh.mesh = mesh
	$Mesh.position = Vector3(0, dimensions.y / 2.0, 0)
	# A band at "eye" height shows which way the dummy faces (-Z, as the player).
	var band := BoxMesh.new()
	band.size = Vector3(dimensions.x * 1.2, dimensions.y * 0.06, dimensions.x * 0.5)
	var band_material := StandardMaterial3D.new()
	band_material.albedo_color = color.darkened(0.6)
	band.material = band_material
	$Front.mesh = band
	$Front.position = Vector3(0, dimensions.y * 0.82, -dimensions.x * 0.8)


func _validate_property(property: Dictionary) -> void:
	if property.name in ["custom_radius", "custom_height", "custom_collision_scale"] and size != Size.CUSTOM:
		property.usage = PROPERTY_USAGE_STORAGE
