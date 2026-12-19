@tool
class_name Dummy
extends CharacterBody3D
## Training dummy: a capsule that stands still and (unless small) blocks
## movement, for trying out attacks. Has health, shown by an EnemyHealthBar
## above it. Dies (is removed) when its health reaches 0. No behaviour or
## movement yet.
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
## Health bar width (px on a 1080p screen) per size: bigger
## enemies get longer bars.
const BAR_WIDTHS := {
	Size.SMALL: 60.0,
	Size.MEDIUM: 85.0,
	Size.BIG: 120.0,
}
## Health bar height above the top of the capsule (m).
const BAR_GAP := 0.35

signal health_changed(health: float, max_health: float)
## Health reached 0; the dummy is removed at the end of the frame.
signal died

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
@export_group("Health")
## Health the dummy spawns with and refills to. Lowering it below the current
## health lowers the health too.
@export_range(1.0, 1000.0, 1.0, "or_greater") var max_health := 100.0:
	set(value):
		max_health = maxf(value, 1.0)
		# Re-clamps the health and updates the bar to the new ratio.
		health = health
@export_group("")

## Current health, 0..max_health. Set to max_health when the dummy spawns.
## Setting it updates the health bar and emits health_changed; at 0 the dummy
## dies. Damage happens on the server, which sends every change to the
## clients, so they remove the dummy too.
var health := 100.0:
	set(value):
		var previous := health
		health = clampf(value, 0.0, max_health)
		if is_node_ready() and not Engine.is_editor_hint():
			$HealthBar.set_health(health, max_health)
			if health != previous:
				health_changed.emit(health, max_health)
				_send_health()
			if health <= 0.0:
				_die()

## True once the dummy has died (it may still be in the tree until the end of
## the frame).
var is_dead := false


func _ready() -> void:
	_rebuild()
	health = max_health
	if not Engine.is_editor_hint():
		$HealthBar.set_health(health, max_health, false)


## Takes `amount` damage (never below 0). A dummy doesn't move: `_push` (the
## hit's knockback) and `_kind` (the Player.Impact that landed) are ignored.
func take_damage(amount: float, _push := Vector3.ZERO, _kind := -1) -> void:
	if amount <= 0.0 or is_dead:
		return
	health -= amount


## Leaves the "enemies" group at once, so attacks and targeting ignore it
## for the rest of the frame, and is removed. No death effect yet.
func _die() -> void:
	if is_dead:
		return
	is_dead = true
	remove_from_group(AttackTargeting.ENEMY_GROUP)
	died.emit()
	queue_free()


## Server: shows the new health on the clients of the players in the arena
## (a client has a Player only once its arena is loaded).
func _send_health() -> void:
	if not Network.is_online() or not multiplayer.is_server():
		return
	for player: Player in get_tree().get_nodes_in_group(Player.GROUP):
		if player.get_peer_id() != multiplayer.get_unique_id():
			_rpc_set_health.rpc_id(player.get_peer_id(), health)


@rpc("authority", "call_remote", "reliable")
func _rpc_set_health(value: float) -> void:
	health = value


## Client: takes over the health it already had when this client joined (see
## EnemySpawner): no damage trail or flash on the bar.
func restore_health(value: float) -> void:
	health = value
	$HealthBar.set_health(health, max_health, false)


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
	$HealthBar.position = Vector3(0, dimensions.y + BAR_GAP, 0)
	if not Engine.is_editor_hint():
		$HealthBar.bar_width = BAR_WIDTHS.get(size, clampf(dimensions.x * 110.0, 50.0, 140.0))


func _validate_property(property: Dictionary) -> void:
	if property.name in ["custom_radius", "custom_height", "custom_collision_scale"] and size != Size.CUSTOM:
		property.usage = PROPERTY_USAGE_STORAGE
