extends RefCounted
## Author the Ravager's one-step stagger from the first idle pose. Distances
## are in metres on the 6x body, facing +Z before the scene's half turn.
## Bake two-link leg IK here so gameplay only needs a normal Animation clip.

const SCALE := 6.0
const FPS := 60.0
const LAST := 72


static func bake(idle: Animation) -> Animation:
	var model := preload("res://enemies/ravager/model/ravager.glb").instantiate()
	var rig := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var clip := Animation.new()
	clip.resource_name = "stagger"
	clip.length = LAST / FPS
	clip.set_meta(&"root_velocity", Vector3.ZERO)
	var tracks: Dictionary[int, int] = {}
	var hips := rig.find_bone("Hips")
	var position := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(position, ^"%GeneralSkeleton:Hips")
	for i in idle.get_track_count():
		var path := idle.track_get_path(i)
		if path == ^"%GeneralSkeleton:Hips" and idle.track_get_type(i) == Animation.TYPE_POSITION_3D:
			rig.set_bone_pose_position(hips, idle.position_track_interpolate(i, 0.0) * rig.motion_scale)
		elif idle.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			var bone := rig.find_bone(path.get_subname(0))
			if bone < 0:
				continue
			rig.set_bone_pose_rotation(bone, idle.rotation_track_interpolate(i, 0.0))
			tracks[bone] = clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(tracks[bone], path)
	var rest: Array[Transform3D] = []
	var idle_rotations: Array[Quaternion] = []
	for i in rig.get_bone_count():
		rest.append(rig.get_bone_global_pose(i))
		idle_rotations.append(rig.get_bone_pose_rotation(i))
	for frame in LAST + 1:
		var t := frame / FPS
		for bone: int in tracks:
			rig.set_bone_pose_rotation(bone, idle_rotations[bone])
		_pose(rig, rest, t)
		clip.position_track_insert_key(position, t, rig.get_bone_pose_position(hips) / rig.motion_scale)
		for bone: int in tracks:
			clip.rotation_track_insert_key(tracks[bone], t, rig.get_bone_pose_rotation(bone))
	clip.optimize(0.0001, 0.0001)
	model.free()
	return clip


static func _pose(rig: Skeleton3D, rest: Array[Transform3D], t: float) -> void:
	var hips := rig.find_bone("Hips")
	var recoil := smoothstep(0.0, 0.14, t) - smoothstep(0.16, 0.48, t)
	var brace := smoothstep(0.13, 0.44, t) - smoothstep(0.58, 1.12, t)
	var shift := smoothstep(0.0, 0.38, t) - smoothstep(0.56, 1.04, t)
	var twist := smoothstep(0.0, 0.22, t) - smoothstep(0.35, 0.93, t)
	var drag := smoothstep(0.04, 0.25, t) - smoothstep(0.31, 0.76, t)
	var step := smoothstep(0.08, 0.34, t) - smoothstep(0.78, 1.06, t)
	var lift := sin(PI * step)
	var offset := Vector3(-0.15 * shift, -0.07 * recoil - 0.34 * brace - 0.12 * shift, -0.39 * shift)
	rig.set_bone_pose_position(hips, rest[hips].origin + offset / SCALE)
	_leg(rig, rest, "Left", Vector3.ZERO)
	_leg(rig, rest, "Right", Vector3(-0.09 * step, 0.19 * lift, -0.67 * step))
	for bone: String in ["Spine", "Chest", "UpperChest"]:
		_rotate(rig, bone, Vector3(-10 * recoil + 6 * brace, -6 * twist, 3 * twist))
	_rotate(rig, "Neck", Vector3(-13 * drag + 12 * brace, 6 * twist, 0))
	_rotate(rig, "LeftUpperArm", Vector3(-22 * drag, 0, 22 * drag + 6 * brace))
	_rotate(rig, "RightUpperArm", Vector3(12 * drag, 0, -31 * drag - 9 * brace))
	_rotate(rig, "LeftLowerArm", Vector3(-14 * drag, 0, 0))
	_rotate(rig, "RightLowerArm", Vector3(-22 * drag, 0, 0))


static func _rotate(rig: Skeleton3D, name: String, degrees: Vector3) -> void:
	var bone := rig.find_bone(name)
	# The bake runs outside the scene tree. Compose the current chain directly
	# instead of reading the previous skeleton update's cached global pose.
	var parent := rig.get_bone_parent(bone)
	var basis := Basis.IDENTITY
	while parent >= 0:
		basis = rig.get_bone_pose(parent).basis * basis
		parent = rig.get_bone_parent(parent)
	var turn := basis.inverse() * Basis.from_euler(degrees * (PI / 180.0)) * basis
	rig.set_bone_pose_rotation(bone, turn.get_rotation_quaternion() * rig.get_bone_pose_rotation(bone))


## Preserve thigh and shin lengths and the idle knee's bend plane. The ankle
## keeps its original orientation so the toes stay planted during the brace.
static func _leg(rig: Skeleton3D, rest: Array[Transform3D], side: String, offset: Vector3) -> void:
	var thigh := rig.find_bone(side + "UpperLeg")
	var shin := rig.find_bone(side + "LowerLeg")
	var foot := rig.find_bone(side + "Foot")
	var a := rest[shin].origin - rest[thigh].origin
	var b := rest[foot].origin - rest[shin].origin
	var hips := rig.find_bone("Hips")
	var start := rest[thigh].origin + rig.get_bone_pose_position(hips) - rest[hips].origin
	var target := rest[foot].origin + offset / SCALE
	var axis := (target - start).normalized()
	var distance := start.distance_to(target)
	var along := (distance * distance + a.length_squared() - b.length_squared()) / (2.0 * distance)
	var pole := a.slide((a + b).normalized()).slide(axis).normalized()
	var knee := start + axis * along + pole * sqrt(maxf(0.0, a.length_squared() - along * along))
	var upper := Basis(Quaternion(a.normalized(), (knee - start).normalized())) * rest[thigh].basis
	var lower := Basis(Quaternion(b.normalized(), (target - knee).normalized())) * rest[shin].basis
	rig.set_bone_pose_rotation(thigh, (rest[rig.get_bone_parent(thigh)].basis.inverse() * upper).get_rotation_quaternion())
	rig.set_bone_pose_rotation(shin, (upper.inverse() * lower).get_rotation_quaternion())
	rig.set_bone_pose_rotation(foot, (lower.inverse() * rest[foot].basis).get_rotation_quaternion())
