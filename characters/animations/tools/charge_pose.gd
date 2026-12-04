class_name ChargePose
## The charge attack's animation ("attack_charge"), authored here rather than
## taken from a clip: a forward glide with the sword arm thrust straight
## ahead, the blade level with the ground, the body leaning in and the other
## fist pulled back.
##
## It starts from one frame of the run clip (a long stride: front foot down,
## back leg trailing) and changes it with aim constraints in skeleton space
## (the warrior faces +Z, up is +Y, its right is -X): "point this bone that
## way". The arms hold still; the hips and legs move through KEYS (push off,
## glide, settle) over LENGTH seconds, about as long as a full charge, and
## then hold. build_sword_library.gd samples it into a clip; the numbers below
## are the knobs.

## Run clip frame the legs come from (s): left foot forward, right leg back.
const BASE_CLIP := &"run"
const BASE_TIME := 0.167
## Length (s) of the animated part; the last pose holds after it.
const LENGTH := 0.45
## Legs over time, smoothly blended between keys. `t`: time (s). Leg bones
## are aimed (skeleton space: +Z ahead, +Y up) like the arms: `front_thigh`,
## `front_shin` (left leg), `back_thigh`, `back_shin` (right leg) point from
## the hip to the knee and from the knee to the ankle; `front_toes` /
## `back_toes` from the ankle to the toes. Then the body drops until the
## lowest foot is on the floor, plus `air` (skeleton units) above it. `lean`:
## extra forward lean (degrees) on top of LEAN.
## Push off from a crouch (both knees bent, the back leg driving), spring
## into the lunge glide (the back leg dead straight and trailing, the front
## knee drawn up high with the shin tucked under and off the floor) and hold.
const KEYS := [
	{"t": 0.0, "lean": 8.0, "air": 0.0,
		"front_thigh": Vector3(0.05, -0.75, 0.66), "front_shin": Vector3(0.0, -0.85, -0.52), "front_toes": Vector3(0.0, -0.3, 0.95),
		"back_thigh": Vector3(-0.05, -0.85, -0.5), "back_shin": Vector3(0.0, -0.45, -0.9), "back_toes": Vector3(0.0, -0.75, 0.66)},
	{"t": 0.1, "lean": 2.0, "air": 0.0,
		"front_thigh": Vector3(0.05, -0.2, 0.98), "front_shin": Vector3(0.0, -0.72, -0.7), "front_toes": Vector3(0.0, -0.7, 0.7),
		"back_thigh": Vector3(-0.05, -0.6, -0.8), "back_shin": Vector3(-0.05, -0.6, -0.8), "back_toes": Vector3(0.0, -0.8, -0.6)},
	{"t": 0.25, "lean": 0.0, "air": 0.0,
		"front_thigh": Vector3(0.05, 0.08, 1.0), "front_shin": Vector3(0.0, -0.6, -0.8), "front_toes": Vector3(0.0, -0.8, 0.6),
		"back_thigh": Vector3(-0.05, -0.5, -0.87), "back_shin": Vector3(-0.05, -0.5, -0.87), "back_toes": Vector3(0.0, -0.85, -0.5)},
	{"t": 0.45, "lean": 0.0, "air": 0.0,
		"front_thigh": Vector3(0.05, 0.04, 1.0), "front_shin": Vector3(0.0, -0.62, -0.78), "front_toes": Vector3(0.0, -0.8, 0.6),
		"back_thigh": Vector3(-0.05, -0.52, -0.85), "back_shin": Vector3(-0.05, -0.52, -0.85), "back_toes": Vector3(0.0, -0.85, -0.5)},
]
## Bones whose lowest point stands on the floor.
const FEET := [&"LeftFoot", &"LeftToes", &"RightFoot", &"RightToes"]
## Forward lean (degrees) added to each spine bone, hips first.
const LEAN := {&"Hips": 8.0, &"Spine": 8.0, &"Chest": 6.0, &"UpperChest": 4.0}
## Head tilted back up so the warrior looks ahead, not at the floor.
const HEAD_LIFT := 16.0
## Sword arm, straight ahead from the shoulder (a slight elbow bend), then the
## blade level and pointing ahead.
const RIGHT_UPPER_ARM := Vector3(0.12, -0.12, 1.0)
const RIGHT_LOWER_ARM := Vector3(0.08, -0.02, 1.0)
const BLADE := Vector3(0.0, 0.05, 1.0)
## Turn (degrees) of the sword hand around the blade: which way the edge faces.
const BLADE_ROLL := 0.0
## Free arm pulled back: upper arm back and down, forearm folded up so the
## fist sits by the ribs.
const LEFT_UPPER_ARM := Vector3(0.25, -0.55, -0.8)
const LEFT_LOWER_ARM := Vector3(-0.15, 0.35, 0.92)

## Direction (in the hand bone's own space) the sword's tip points, from the
## grip; measured from the Sword node in player_model.tscn.
const BLADE_IN_HAND := Vector3(0.399, 0.261, 0.119)


## Poses `skeleton` (already showing BASE_CLIP at BASE_TIME) into the charge
## `time` seconds in.
static func apply(skeleton: Skeleton3D, time: float = LENGTH) -> void:
	var key := sample(time)
	var floor_y := _lowest_foot(skeleton)  # The run frame's foot is on the floor.
	for bone: StringName in LEAN:
		var extra: float = key.lean / 2.0 if bone in [&"Spine", &"Chest"] else 0.0
		_rotate_global(skeleton, bone, Quaternion(Vector3.RIGHT, deg_to_rad(LEAN[bone] + extra)))
	_aim(skeleton, &"LeftUpperLeg", _towards_child(skeleton, &"LeftUpperLeg"), key.front_thigh)
	_aim(skeleton, &"LeftLowerLeg", _towards_child(skeleton, &"LeftLowerLeg"), key.front_shin)
	_aim(skeleton, &"LeftFoot", _towards_child(skeleton, &"LeftFoot"), key.front_toes)
	_aim(skeleton, &"RightUpperLeg", _towards_child(skeleton, &"RightUpperLeg"), key.back_thigh)
	_aim(skeleton, &"RightLowerLeg", _towards_child(skeleton, &"RightLowerLeg"), key.back_shin)
	_aim(skeleton, &"RightFoot", _towards_child(skeleton, &"RightFoot"), key.back_toes)
	# Drop (or raise) the whole body so the lowest foot is on the floor.
	var shift: float = floor_y + key.air - _lowest_foot(skeleton)
	var hips := skeleton.find_bone(&"Hips")
	var parent := skeleton.get_bone_parent(hips)
	var to_local := Basis.IDENTITY if parent < 0 else skeleton.get_bone_global_pose(parent).basis.inverse()
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips) + to_local * Vector3(0, shift, 0))
	skeleton.force_update_all_bone_transforms()
	_rotate_global(skeleton, &"Head", Quaternion(Vector3.RIGHT, deg_to_rad(-HEAD_LIFT)))
	_aim(skeleton, &"RightUpperArm", _towards_child(skeleton, &"RightUpperArm"), RIGHT_UPPER_ARM)
	_aim(skeleton, &"RightLowerArm", _towards_child(skeleton, &"RightLowerArm"), RIGHT_LOWER_ARM)
	_aim(skeleton, &"RightHand", BLADE_IN_HAND, BLADE)
	_rotate_global(skeleton, &"RightHand", Quaternion(BLADE.normalized(), deg_to_rad(BLADE_ROLL)))
	_aim(skeleton, &"LeftUpperArm", _towards_child(skeleton, &"LeftUpperArm"), LEFT_UPPER_ARM)
	_aim(skeleton, &"LeftLowerArm", _towards_child(skeleton, &"LeftLowerArm"), LEFT_LOWER_ARM)


## KEYS blended at `time` (s): smoothstep between neighbouring keys.
static func sample(time: float) -> Dictionary:
	if time <= KEYS[0].t:
		return KEYS[0]
	for i in range(1, KEYS.size()):
		var a: Dictionary = KEYS[i - 1]
		var b: Dictionary = KEYS[i]
		if time <= b.t:
			var w := smoothstep(a.t, b.t, time)
			var out := {}
			for name: String in a:
				out[name] = lerp(a[name], b[name], w)
			return out
	return KEYS[KEYS.size() - 1]


## Height (skeleton space) of the lowest of FEET.
static func _lowest_foot(skeleton: Skeleton3D) -> float:
	var lowest := INF
	for bone_name: StringName in FEET:
		lowest = minf(lowest, skeleton.get_bone_global_pose(skeleton.find_bone(bone_name)).origin.y)
	return lowest


## Direction from `bone` to its (first) child, in the bone's own space.
static func _towards_child(skeleton: Skeleton3D, bone_name: StringName) -> Vector3:
	var bone := skeleton.find_bone(bone_name)
	var children := skeleton.get_bone_children(bone)
	return skeleton.get_bone_rest(children[0]).origin.normalized()


## Turns `bone_name` (shortest way) so that `local_axis` (in its own space)
## points along `target` (skeleton space).
static func _aim(skeleton: Skeleton3D, bone_name: StringName, local_axis: Vector3, target: Vector3) -> void:
	var bone := skeleton.find_bone(bone_name)
	var current := (skeleton.get_bone_global_pose(bone).basis.orthonormalized() * local_axis).normalized()
	_rotate_global(skeleton, bone_name, Quaternion(current, target.normalized()))


## Applies `rotation` (skeleton space) on top of `bone_name`'s current pose.
static func _rotate_global(skeleton: Skeleton3D, bone_name: StringName, rotation: Quaternion) -> void:
	var bone := skeleton.find_bone(bone_name)
	var parent := skeleton.get_bone_parent(bone)
	var global := skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var parent_global := Basis.IDENTITY if parent < 0 else skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var local := parent_global.inverse() * (Basis(rotation) * global)
	skeleton.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
	skeleton.force_update_all_bone_transforms()
