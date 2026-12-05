class_name SwordArcs
## The clean arcs the sword trail is drawn along, one per hit of each attack
## (and the jump attack's downswing), so the trail is a smooth curve instead
## of following every jiggle of the blade in the hand.
##
## Each arc lies in the model's own space (PlayerModel; it turns and moves
## with the player): a circle around `centre` in the plane of `u` and `v`,
## the trail spanning from `inner` to `outer` (m from the centre). `angles`
## is where along the circle the blade is (radians from `u` towards `v`),
## sampled at FPS of clip time from `start`; the trail burns from `from` to
## `to` (clip seconds) and its front follows the angle.
##
## Baked by characters/animations/tools/bake_sword_arcs.gd from the clips (re-
## run it when they or AttackHits change). The numbers can be edited by hand:
## `from` / `to` to start or end the trail earlier or later (within the baked
## angles), `inner` / `outer` for its reach.

## Samples per second of clip time in `angles`.
const FPS := 60.0

const ARCS := {
	&"attack_slash_1": [
		{"from": 0.120, "to": 0.350, "start": 0.020,
			"centre": Vector3(0.000, 0.634, 0.000), "u": Vector3(1.000, 0.000, 0.000), "v": Vector3(0.000, 0.000, 1.000),
			"inner": 1.051, "outer": 1.940,
			"angles": [-2.908, -3.074, -3.244, -3.415, -3.760, -4.149, -4.598, -5.112, -5.650, -6.192, -6.735, -7.252, -7.718, -8.126, -8.470, -8.772, -9.049, -9.298, -9.533, -9.747, -9.929, -10.078, -10.204, -10.267, -10.324, -10.374]},
	],
	&"attack_slash_2": [
		{"from": 0.100, "to": 0.350, "start": 0.000,
			"centre": Vector3(0.000, 0.889, 0.000), "u": Vector3(1.000, 0.000, 0.000), "v": Vector3(0.000, 0.000, 1.000),
			"inner": 1.016, "outer": 2.051,
			"angles": [1.799, 1.835, 1.880, 1.929, 2.042, 2.175, 2.352, 2.574, 2.858, 3.183, 3.544, 3.917, 4.286, 4.632, 4.950, 5.222, 5.455, 5.653, 5.814, 5.957, 6.079, 6.187, 6.278, 6.364, 6.436, 6.475, 6.514, 6.553]},
	],
	&"attack_spin_low": [
		{"from": 0.080, "to": 0.670, "start": 0.000,
			"centre": Vector3(0.000, 0.321, 0.000), "u": Vector3(1.000, 0.000, 0.000), "v": Vector3(0.000, 0.000, 1.000),
			"inner": 1.040, "outer": 1.997,
			"angles": [-2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.288, -2.269, -2.052, -1.779, -1.465, -1.132, -0.800, -0.505, -0.249, -0.040, 0.122, 0.256, 0.361, 0.455, 0.537, 0.611, 0.674, 0.726, 0.766, 0.797, 0.819, 0.831, 0.839, 0.846]},
	],
	&"attack_spin_high": [
		{"from": 0.020, "to": 0.450, "start": 0.000,
			"centre": Vector3(0.000, 0.544, 0.000), "u": Vector3(1.000, 0.000, 0.000), "v": Vector3(0.000, 0.000, 1.000),
			"inner": 1.068, "outer": 2.015,
			"angles": [-2.372, -2.372, -2.372, -2.372, -2.372, -2.372, -2.372, -2.372, -2.372, -2.372, -2.372, -2.372, -2.309, -2.140, -1.920, -1.624, -1.234, -0.824, -0.427, -0.075, 0.234, 0.516, 0.754, 0.940, 1.065, 1.158, 1.214, 1.237, 1.237, 1.237, 1.237, 1.237, 1.237, 1.237]},
	],
	&"attack_slash_power": [
		{"from": 0.750, "to": 0.970, "start": 0.650,
			"centre": Vector3(0.000, 0.629, 0.000), "u": Vector3(1.000, 0.000, 0.000), "v": Vector3(0.000, 0.000, 1.000),
			"inner": 0.729, "outer": 1.264,
			"angles": [1.236, 1.288, 1.328, 1.367, 1.457, 1.560, 1.691, 2.051, 2.480, 2.924, 3.371, 3.811, 4.224, 4.588, 4.695, 4.733, 4.750, 4.757, 4.761, 4.767, 4.774, 4.784, 4.792, 4.797, 4.801, 4.807]},
	],
	&"attack_slash_combo": [
		{"from": 0.150, "to": 0.490, "start": 0.050,
			"centre": Vector3(0.000, 0.563, 0.000), "u": Vector3(1.000, 0.000, 0.000), "v": Vector3(0.000, 0.000, 1.000),
			"inner": 1.012, "outer": 1.953,
			"angles": [-2.983, -3.132, -3.279, -3.432, -3.752, -4.121, -4.554, -5.028, -5.522, -6.019, -6.505, -6.963, -7.352, -7.657, -7.902, -8.114, -8.309, -8.497, -8.691, -8.894, -9.111, -9.339, -9.580, -9.822, -10.058, -10.276, -10.473, -10.638, -10.773, -10.863, -10.915, -10.951, -10.979]},
		{"from": 0.680, "to": 0.990, "start": 0.580,
			"centre": Vector3(0.000, 0.096, 0.000), "u": Vector3(1.000, 0.000, 0.000), "v": Vector3(0.000, 0.000, 1.000),
			"inner": 1.242, "outer": 2.191,
			"angles": [1.666, 1.701, 1.740, 1.792, 1.899, 2.041, 2.227, 2.458, 2.728, 3.034, 3.363, 3.700, 4.028, 4.336, 4.614, 4.864, 5.087, 5.281, 5.450, 5.597, 5.728, 5.847, 5.954, 6.049, 6.135, 6.215, 6.290, 6.361, 6.396, 6.429, 6.460]},
		{"from": 1.920, "to": 2.120, "start": 1.820,
			"centre": Vector3(0.000, 0.764, 0.000), "u": Vector3(1.000, 0.000, 0.000), "v": Vector3(0.000, 0.000, 1.000),
			"inner": 0.802, "outer": 1.485,
			"angles": [1.377, 1.408, 1.441, 1.475, 1.543, 1.624, 2.122, 2.616, 3.106, 3.588, 4.060, 4.523, 4.967, 4.988, 5.006, 5.020, 5.033, 5.046, 5.057, 5.067, 5.077, 5.086, 5.090, 5.095, 5.099]},
	],
	&"attack_jump": [
		{"from": 0.717, "to": 0.917, "start": 0.600,
			"centre": Vector3(0.786, 1.126, 0.152), "u": Vector3(-0.223, 0.912, 0.343), "v": Vector3(0.278, -0.278, 0.920),
			"inner": 1.537, "outer": 2.724,
			"angles": [-0.009, -0.029, -0.052, -0.077, -0.129, -0.189, -0.265, -0.361, -0.487, -0.647, -0.837, -1.054, -1.287, -1.526, -1.775, -2.022, -2.262, -2.499, -2.730, -2.962, -3.189, -3.403, -3.596, -3.765, -3.905, -4.021, -4.109, -4.178, -4.226, -4.260, -4.279, -4.290, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292, -4.292]},
	],
}


## The arcs of clip `clip` (see ARCS); empty if it has none.
static func arcs_for(clip: StringName) -> Array:
	return ARCS.get(clip, [])


## The arc of `clip` burning at clip time `time`, or an empty one.
static func burning(clip: StringName, time: float) -> Dictionary:
	for arc: Dictionary in arcs_for(clip):
		if time >= arc.from and time <= arc.to:
			return arc
	return {}


## The trail's inner and outer edge (model space) on `arc` at clip time
## `time`.
static func edges(arc: Dictionary, time: float) -> PackedVector3Array:
	var angles: Array = arc.angles
	var f := clampf((time - arc.start) * FPS, 0.0, angles.size() - 1)
	var i := int(f)
	var angle: float = angles[angles.size() - 1] if i >= angles.size() - 1 else lerpf(angles[i], angles[i + 1], f - i)
	var way: Vector3 = arc.u * cos(angle) + arc.v * sin(angle)
	return PackedVector3Array([arc.centre + way * arc.inner, arc.centre + way * arc.outer])
