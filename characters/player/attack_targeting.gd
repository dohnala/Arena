class_name AttackTargeting
## Picks which enemy an attack goes for (see PlayerInput). Enemies are the
## Node3Ds in the "enemies" group, standing on their origin; their size comes
## from get_radius() / get_height() when they have them (see Dummy).

const ENEMY_GROUP := &"enemies"
const DEFAULT_RADIUS := 0.5
const DEFAULT_HEIGHT := 2.0


static func enemies(tree: SceneTree) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in tree.get_nodes_in_group(ENEMY_GROUP):
		if node is Node3D and node.is_inside_tree():
			result.append(node)
	return result


static func radius_of(enemy: Node3D) -> float:
	return enemy.get_radius() if enemy.has_method(&"get_radius") else DEFAULT_RADIUS


static func height_of(enemy: Node3D) -> float:
	return enemy.get_height() if enemy.has_method(&"get_height") else DEFAULT_HEIGHT


## The enemy under the mouse cursor: the nearest (to the camera) whose body,
## widened by `margin` (m), the cursor ray from `origin` along `normal` passes
## through. Null when the cursor isn't on one.
static func pick_under_cursor(tree: SceneTree, origin: Vector3, normal: Vector3, margin: float) -> Node3D:
	var best: Node3D = null
	var best_depth := INF
	for enemy in enemies(tree):
		var base := enemy.global_position
		var radius := radius_of(enemy)
		# Closest point on the enemy's vertical axis to the ray: first where the
		# ray passes the axis seen from above, then held within the body.
		var flat_normal := Vector2(normal.x, normal.z)
		if flat_normal.length_squared() < 0.000001:
			continue  # Looking straight down the axis: no sensible answer.
		var t := Vector2(base.x - origin.x, base.z - origin.z).dot(flat_normal) / flat_normal.length_squared()
		var height := clampf(origin.y + normal.y * t - base.y, 0.0, height_of(enemy))
		var axis_point := base + Vector3(0, height, 0)
		var depth := (axis_point - origin).dot(normal)
		var distance := (origin + normal * depth).distance_to(axis_point)
		if depth > 0.0 and distance <= radius + margin and depth < best_depth:
			best = enemy
			best_depth = depth
	return best


## Aim assist (gamepad): the enemy within `max_range` (m, to its surface) and
## `half_angle` (degrees) of `axis` (a ground direction) from `from`, scored
## by angle first and distance second. `previous` (the last target) is
## favoured, so a pack doesn't make attacks flick between enemies.
static func pick_in_cone(tree: SceneTree, from: Vector3, axis: Vector3, max_range: float, half_angle: float, previous: Node3D) -> Node3D:
	var best: Node3D = null
	var best_score := INF
	for enemy in enemies(tree):
		var to := enemy.global_position - from
		to.y = 0
		var distance := to.length()
		if distance < 0.05:
			continue  # Standing in it: no direction to aim.
		var surface := distance - radius_of(enemy)
		var angle := rad_to_deg(axis.angle_to(to))
		if surface > max_range or angle > half_angle:
			continue
		var score := 2.0 * angle / half_angle + maxf(surface, 0.0) / max_range
		if enemy == previous:
			score -= 0.5
		if score < best_score:
			best = enemy
			best_score = score
	return best


## How far (m) an attack from `from` along ground direction `direction` may
## travel forward before the attacker (radius `body_radius`) is `gap` m from
## the first enemy in its way; -1 when nothing is in the way. "In the way":
## the enemy's centre is ahead and no further to the side than its radius
## plus `side_margin`.
static func reach_along(tree: SceneTree, from: Vector3, direction: Vector3, body_radius: float, gap: float, side_margin: float) -> float:
	var reach := -1.0
	for enemy in enemies(tree):
		var to := enemy.global_position - from
		to.y = 0
		var along := to.dot(direction)
		if along <= 0.0:
			continue
		var radius := radius_of(enemy)
		if (to - direction * along).length() > radius + side_margin:
			continue
		var stop := maxf(along - radius - body_radius - gap, 0.0)
		if reach < 0.0 or stop < reach:
			reach = stop
	return reach
