@tool
class_name HandGripModifier
extends SkeletonModifier3D
## Closes one hand into a grip on top of whatever animation is playing, so a
## held weapon looks held during clips that have an open hand (idle, run, roll).
##
## The grip is copied from a clip that already holds something (Sword_Idle
## from the Universal Animation Library): the finger rotations at `pose_time`
## are read once and applied after the AnimationTree every frame. Use this
## node's `influence` to blend the grip in or out.

## Animation library that contains the grip clip (retargeted to the humanoid
## profile, so bone names are e.g. "RightIndexProximal").
@export var library: AnimationLibrary:
	set(value):
		library = value
		_cache_grip()
## Clip whose hand pose is copied.
@export var clip: StringName = &"Sword_Idle":
	set(value):
		clip = value
		_cache_grip()
## Time in the clip to copy the pose from, in seconds.
@export var pose_time := 0.0:
	set(value):
		pose_time = value
		_cache_grip()
## "Right" or "Left".
@export_enum("Right", "Left") var side := "Right":
	set(value):
		side = value
		_cache_grip()

const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]
const THUMB_SEGMENTS := ["Metacarpal", "Proximal", "Distal"]
const FINGER_SEGMENTS := ["Proximal", "Intermediate", "Distal"]

## Bone name → local rotation to apply.
var _grip: Dictionary[StringName, Quaternion] = {}


func _ready() -> void:
	_cache_grip()


func _cache_grip() -> void:
	_grip.clear()
	if library == null or not library.has_animation(clip):
		return
	var animation := library.get_animation(clip)
	for finger in FINGERS:
		for segment in (THUMB_SEGMENTS if finger == "Thumb" else FINGER_SEGMENTS):
			var bone := StringName(side + finger + segment)
			var track := animation.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
			if track >= 0:
				_grip[bone] = animation.rotation_track_interpolate(track, pose_time)


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for bone_name in _grip:
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			skeleton.set_bone_pose_rotation(bone, _grip[bone_name])
