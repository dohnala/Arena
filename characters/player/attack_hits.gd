class_name AttackHits
## Where and when each attack hits, and which enemies are in the way.
##
## Every attack clip has one or more hits. A hit is active during a window of
## clip time (start..end, in seconds of the clip as played at speed 1, the
## same clock as root motion, see Player._root_clip_time()), and covers a
## sector of the ground around the player: angles (degrees) relative to the
## direction the attack started in (0 = straight ahead, + = to the player's
## left), out to the attack distance (Player.get_primary_attack_distance()).
## An arc of 360 or more is a full circle.
##
## Each hit damages an enemy at most once, but an enemy can take several hits
## of one attack (the three-hit attack_slash_combo). Enemies that step into
## the sector while the window is open are hit too.
##
## The times and arcs were measured from the sword tip in each clip (when it
## swings fast and which way it sweeps); re-measure them if the clips or their
## wind-ups (build_sword_library.gd) change.
##
## Everything is flat: only ground positions count, never heights, so short and
## tall enemies are hit alike.

## clip name → hits: [start (s), end (s), arc from (deg), arc to (deg)]
const HITS := {
	# Right-to-left horizontal slash.
	&"attack_slash_1": [[0.17, 0.33, -90.0, 100.0]],
	# Left-to-right backhand.
	&"attack_slash_2": [[0.15, 0.33, -85.0, 70.0]],
	# Spins: the blade goes all the way round.
	&"attack_spin_low": [[0.13, 0.65, 0.0, 360.0]],
	&"attack_spin_high": [[0.07, 0.43, 0.0, 360.0]],
	# Overhead slam straight ahead.
	&"attack_slash_power": [[0.80, 0.95, -35.0, 35.0]],
	# Three hits: right-to-left, left-to-right, overhead slam.
	&"attack_slash_combo": [
		[0.20, 0.47, -85.0, 110.0],
		[0.73, 0.97, -80.0, 80.0],
		[1.97, 2.10, -35.0, 35.0],
	],
}

## Clip time (s) at which the special (jump) attack lands and hits everything
## in a circle around the player.
const SPECIAL_HIT_TIME := 0.88


## Hits of attack clip `clip` (see HITS); empty if it has none.
static func hits_for(clip: StringName) -> Array:
	return HITS.get(clip, [])


## Enemies whose body overlaps the sector at `origin` (ground position):
## `radius` (m) out, between `arc_from` and `arc_to` degrees from ground
## direction `forward` (+ = to the left). Enemy bodies are circles of their
## radius around their position (see AttackTargeting.radius_of()), so an
## enemy counts once any part of it is inside.
static func enemies_in_sector(tree: SceneTree, origin: Vector3, forward: Vector3, radius: float, arc_from: float, arc_to: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var full_circle := arc_to - arc_from >= 360.0
	var middle := deg_to_rad((arc_from + arc_to) / 2.0)
	var half_width := deg_to_rad(absf(arc_to - arc_from) / 2.0)
	var axis := forward.rotated(Vector3.UP, middle)
	for enemy in AttackTargeting.enemies(tree):
		var to := enemy.global_position - origin
		to.y = 0
		var distance := to.length()
		var enemy_radius := AttackTargeting.radius_of(enemy)
		if distance - enemy_radius > radius:
			continue
		if not full_circle and distance > enemy_radius:
			# The enemy's body widens the angle it can be hit at.
			var widen := asin(clampf(enemy_radius / distance, 0.0, 1.0))
			if axis.angle_to(to) > half_width + widen:
				continue
		result.append(enemy)
	return result
