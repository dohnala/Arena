extends SceneTree
## Builds res://characters/animations/sword_and_shield.res: one AnimationLibrary
## with the Mixamo "Sword And Shield Pack" and roll clips under readable names.
##
## Each source FBX in characters/animations/mixamo/ is imported on its own as an
## AnimationLibrary, retargeted to Godot's humanoid profile with
## mixamo_bone_map.tres (see its .import file). This script then, per clip:
##   - renames it (Mixamo names every clip "mixamo_com"),
##   - sets looping for idles and locomotion,
##   - removes the hips' average horizontal travel, so the clip plays in place
##     (the game moves the player itself); the sway within each step and the
##     vertical bob stay,
##   - stores that travel as metadata "root_velocity" (humanoid-normalised
##     units per second, x/z) so the model can match playback speed to how
##     fast the player moves (multiply by the skeleton's motion_scale and the
##     body scale to get m/s).
## Clips in ROOT_MOTION_CLIPS (attacks and rolls, where the body steps, lunges
## and tumbles at an uneven speed)
## instead get their hips pinned horizontally, and the whole horizontal hips
## path is stored as metadata "root_motion" (PackedVector2Array of x/z offsets
## from the start, sampled at ROOT_MOTION_FPS). Player's simulation moves the
## player along it, so the steps really move the warrior and feet don't slide.
## Clips in ROOT_ROTATION_CLIPS (attacks that end turned, like the spins) also
## get the hips' turn around the vertical axis taken out of the animation and
## stored as "root_yaw" (PackedFloat32Array of radians from the start, same
## sampling). Player turns the player with it, so after the attack the player
## faces where the body ended up instead of the body twisting back.
## STRIKE_ENDS stores "strike_end" (clip seconds): when an attack's last hit is
## done. A combo chains into the next attack from there.
## WINDUPS shortens attacks' anticipation (the pull-back before the swing), so
## the swing starts right when the button is pressed and only the swing and
## follow-through keep their full timing ("Make your game feel responsive by
## breaking the rules": cut the wind-up rather than speeding the whole clip
## up). This happens first, so root motion, root yaw and strike_end all
## describe the shortened clip.
##
## Also adds "attack_charge", an animation authored in code (see _bake_charge()
## and ChargePose in charge_pose.gd).
##
## Run again after changing the mapping below or the import settings:
##   Godot --headless --path . --script res://characters/animations/tools/build_sword_library.gd

const PACK := "res://characters/animations/mixamo/sword_and_shield/"
const ROLLS := "res://characters/animations/mixamo/rolls/"
const OUTPUT := "res://characters/animations/sword_and_shield.res"
const HIPS_TRACK := "%GeneralSkeleton:Hips"
const ROOT_MOTION_FPS := 30.0
## The charge attack's clip (see _bake_charge() and ChargePose), sampled at
## this many frames per second.
const CHARGE_CLIP := &"attack_charge"
const CHARGE_FPS := 30.0
## The game's warrior (skeleton and sword), to pose the charge on.
const MODEL_SCENE := "res://characters/player/player_model.tscn"
## The idle the attacks return to: its hips' heading is the stance root
## rotation measures turns against (see _extract_root_rotation).
const IDLE_SOURCE := PACK + "sword and shield idle.fbx"
## Clip seconds over which a cut wind-up's travel is made up (see
## _extract_root_motion); before the first swing's peak.
const WINDUP_LUNGE := 0.2
## Clips whose horizontal hips motion becomes root motion (see above).
const ROOT_MOTION_CLIPS := [
	"attack_slash_1", "attack_slash_2", "attack_spin_low", "attack_spin_high",
	"attack_slash_power", "attack_slash_combo", "attack_hilt", "attack_jump",
	"roll_quick", "roll_sprint", "roll_from_run", "roll_stand",
]
## Root-motion clips that also hand their turn to the player (see above).
const ROOT_ROTATION_CLIPS := ["attack_spin_low", "attack_spin_high", "attack_jump"]
## When each attack's last hit is done (clip seconds; from the sword hand's
## speed: the moment it slows down after the final swing).
const STRIKE_ENDS := {
	"attack_slash_1": 0.73,
	"attack_slash_2": 0.93,
	"attack_spin_low": 0.93,
	"attack_spin_high": 0.73,
	"attack_slash_power": 1.47,
	"attack_slash_combo": 2.53,
	"attack_hilt": 0.75,
	"attack_jump": 1.27,
}
## Attack wind-ups (times in the original clip): [where the wind-up ends,
## how much faster it plays]. Speed 0 cuts it: the clip starts at the
## pulled-back pose. The end is where the sword hand stops pulling back just
## before the swing's peak speed (for the jump, the bottom of the crouch).
## Spins and the power slash only speed theirs up: their body is already
## turning or leaping during it.
const WINDUPS := {
	"attack_slash_1": [0.40, 0.0],
	"attack_slash_2": [0.60, 0.0],
	"attack_slash_combo": [0.43, 0.0],
	"attack_jump": [0.33, 0.0],
	"attack_spin_low": [0.47, 2.5],
	"attack_spin_high": [0.50, 2.5],
	"attack_slash_power": [1.00, 2.0],
}

## source file → [clip name, loops]
const CLIPS := {
	# Idles (cycle between these).
	PACK + "sword and shield idle.fbx": ["idle_1", true],
	PACK + "sword and shield idle (2).fbx": ["idle_2", true],
	PACK + "sword and shield idle (3).fbx": ["idle_3", true],
	PACK + "sword and shield idle (4).fbx": ["idle_4", true],
	# Locomotion.
	PACK + "sword and shield run.fbx": ["run", true],
	PACK + "sword and shield run (2).fbx": ["run_backward", true],
	PACK + "sword and shield walk.fbx": ["walk", true],
	PACK + "sword and shield walk (2).fbx": ["walk_backward", true],
	PACK + "sword and shield strafe (3).fbx": ["strafe_run_left", true],
	PACK + "sword and shield strafe (4).fbx": ["strafe_run_right", true],
	PACK + "sword and shield strafe (2).fbx": ["strafe_walk_left", true],
	PACK + "sword and shield strafe.fbx": ["strafe_walk_right", true],
	PACK + "sword and shield turn (2).fbx": ["turn_left", false],
	PACK + "sword and shield turn.fbx": ["turn_right", false],
	PACK + "sword and shield 180 turn.fbx": ["turn_180_walk", false],
	PACK + "sword and shield 180 turn (2).fbx": ["turn_180_run", false],
	PACK + "sword and shield jump (2).fbx": ["jump", false],
	PACK + "sword and shield jump.fbx": ["jump_running", false],
	# Attacks.
	PACK + "sword and shield slash.fbx": ["attack_slash_1", false],
	PACK + "sword and shield slash (3).fbx": ["attack_slash_2", false],
	PACK + "sword and shield attack (4).fbx": ["attack_hilt", false],
	PACK + "sword and shield attack (2).fbx": ["attack_spin_high", false],
	PACK + "sword and shield attack (3).fbx": ["attack_spin_low", false],
	PACK + "sword and shield slash (5).fbx": ["slash_crouch", false],
	PACK + "sword and shield slash (4).fbx": ["attack_slash_power", false],
	PACK + "sword and shield slash (2).fbx": ["attack_slash_combo", false],
	PACK + "sword and shield attack.fbx": ["attack_jump", false],
	PACK + "sword and shield kick.fbx": ["kick", false],
	# Defence and reactions.
	PACK + "sword and shield block.fbx": ["block_start", false],
	PACK + "sword and shield block (2).fbx": ["block_end", false],
	PACK + "sword and shield block idle.fbx": ["block_idle", true],
	PACK + "sword and shield impact.fbx": ["impact_1", false],
	PACK + "sword and shield impact (2).fbx": ["impact_2", false],
	PACK + "sword and shield impact (3).fbx": ["impact_3", false],
	PACK + "sword and shield death.fbx": ["death_1", false],
	PACK + "sword and shield death (2).fbx": ["death_2", false],
	# Crouching.
	PACK + "sword and shield crouch idle.fbx": ["crouch_idle", true],
	PACK + "sword and shield crouch block idle.fbx": ["crouch_block_idle", true],
	PACK + "sword and shield crouch.fbx": ["crouch_1", false],
	PACK + "sword and shield crouching.fbx": ["crouch_2", false],
	PACK + "sword and shield crouching (2).fbx": ["crouch_3", false],
	PACK + "sword and shield crouching (3).fbx": ["crouch_4", false],
	PACK + "sword and shield crouch block.fbx": ["crouch_block_1", false],
	PACK + "sword and shield crouch block (2).fbx": ["crouch_block_2", false],
	# Other.
	PACK + "sword and shield power up.fbx": ["power_up", false],
	PACK + "sword and shield casting.fbx": ["casting_1", false],
	PACK + "sword and shield casting (2).fbx": ["casting_2", false],
	PACK + "sheath sword 1.fbx": ["sheath_1", false],
	PACK + "sheath sword 2.fbx": ["sheath_2", false],
	# Rolls.
	ROLLS + "Quick Roll To Run.fbx": ["roll_quick", false],
	ROLLS + "Run To Rolling.fbx": ["roll_from_run", false],
	ROLLS + "Sprinting Forward Roll.fbx": ["roll_sprint", false],
	ROLLS + "Stand To Roll.fbx": ["roll_stand", false],
}


## The library built in _initialize, waiting for the charge pose.
var _library: AnimationLibrary = null


func _initialize() -> void:
	var library := AnimationLibrary.new()
	var stance_yaw := _idle_stance_yaw()
	for source: String in CLIPS:
		var clip_name: String = CLIPS[source][0]
		var loops: bool = CLIPS[source][1]
		var imported: AnimationLibrary = load(source)
		if imported == null or imported.get_animation_list().is_empty():
			push_error("Missing or empty: " + source)
			continue
		var animation: Animation = imported.get_animation(imported.get_animation_list()[0]).duplicate(true)
		animation.resource_name = clip_name
		animation.loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
		var strike_end: float = STRIKE_ENDS.get(clip_name, -1.0)
		# A cut wind-up takes the body's travel during it along; the root
		# motion makes that up with a quick lunge (see _extract_root_motion).
		var origin: Variant = null
		if WINDUPS.has(clip_name):
			var windup: Array = WINDUPS[clip_name]
			if windup[1] <= 0.0:
				origin = _hips_position(animation, 0.0)
			_shorten_windup(animation, windup[0], windup[1])
			if strike_end >= 0.0:
				strike_end = _retimed(strike_end, windup[0], windup[1])
		if clip_name in ROOT_MOTION_CLIPS:
			_extract_root_motion(animation, origin)
			if clip_name in ROOT_ROTATION_CLIPS:
				_extract_root_rotation(animation, stance_yaw)
		else:
			_make_in_place(animation)
		if strike_end >= 0.0:
			animation.set_meta(&"strike_end", strike_end)
		library.add_animation(StringName(clip_name), animation)
	_library = library


## The charge pose is baked on the first physics frame: posing the skeleton
## during _initialize reads stale bone transforms (the arms came out wrong).
func _physics_process(_delta: float) -> bool:
	if _library == null:
		return true
	var library := _library
	_library = null
	library.add_animation(CHARGE_CLIP, _bake_charge(library))
	var err := ResourceSaver.save(library, OUTPUT)
	print("Saved %d clips to %s (%s)" % [library.get_animation_list().size(), OUTPUT, error_string(err)])
	quit(0 if err == OK else 1)
	return true


## The charge attack's animation, authored by ChargePose on the warrior's
## skeleton (no Mixamo clip has it): every bone the base clip animates is
## keyed as posed, CHARGE_FPS times a second over ChargePose.LENGTH. It doesn't
## loop: a longer charge holds the last pose. The AnimationTree's cross-fades
## move into and out of it.
func _bake_charge(library: AnimationLibrary) -> Animation:
	var model: Node3D = load(MODEL_SCENE).instantiate()
	root.add_child(model)
	var body := model.get_node(^"Body")
	var player := AnimationPlayer.new()
	body.add_child(player)
	player.root_node = ^".."
	player.add_animation_library(&"sword", library)
	player.play(&"sword/" + ChargePose.BASE_CLIP)
	player.seek(ChargePose.BASE_TIME, true)
	player.active = false
	var skeleton: Skeleton3D = body.find_child("GeneralSkeleton", true, false)
	skeleton.force_update_all_bone_transforms()
	var base := library.get_animation(ChargePose.BASE_CLIP)
	var charge := Animation.new()
	charge.resource_name = CHARGE_CLIP
	charge.length = ChargePose.LENGTH
	charge.loop_mode = Animation.LOOP_NONE
	# The base frame's pose, restored before posing each sample.
	var rest_pose := {}  # bone -> [position, rotation, scale]
	for bone in skeleton.get_bone_count():
		rest_pose[bone] = [skeleton.get_bone_pose_position(bone), skeleton.get_bone_pose_rotation(bone), skeleton.get_bone_pose_scale(bone)]
	var tracks := []  # [track, type, bone]
	for source_track in base.get_track_count():
		var type := base.track_get_type(source_track)
		var path := base.track_get_path(source_track)
		var bone := skeleton.find_bone(path.get_concatenated_subnames())
		if bone < 0 or type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			continue
		var track := charge.add_track(type)
		charge.track_set_path(track, path)
		tracks.append([track, type, bone])
	var frames := ceili(ChargePose.LENGTH * CHARGE_FPS)
	for frame in frames + 1:
		var time := minf(frame / CHARGE_FPS, ChargePose.LENGTH)
		for bone: int in rest_pose:
			skeleton.set_bone_pose_position(bone, rest_pose[bone][0])
			skeleton.set_bone_pose_rotation(bone, rest_pose[bone][1])
			skeleton.set_bone_pose_scale(bone, rest_pose[bone][2])
		skeleton.force_update_all_bone_transforms()
		ChargePose.apply(skeleton, time)
		for entry: Array in tracks:
			var bone: int = entry[2]
			var value: Variant
			match entry[1]:
				# Clip positions are stored divided by the skeleton's motion
				# scale (retargeted clips are normalised; playback scales them
				# back).
				Animation.TYPE_POSITION_3D: value = skeleton.get_bone_pose_position(bone) / skeleton.motion_scale
				Animation.TYPE_ROTATION_3D: value = skeleton.get_bone_pose_rotation(bone)
				_: value = skeleton.get_bone_pose_scale(bone)
			charge.track_insert_key(entry[0], time, value)
	charge.set_meta(&"root_velocity", Vector3.ZERO)
	model.queue_free()
	return charge


## Where original clip time `time` lands once the wind-up (up to `end`) plays
## `speed` times faster, or is cut when `speed` is 0.
static func _retimed(time: float, end: float, speed: float) -> float:
	var windup := 0.0 if speed <= 0.0 else end / speed
	if time >= end:
		return time - end + windup
	return 0.0 if speed <= 0.0 else time / speed


## Plays the first `end` seconds `speed` times faster, or cuts them (speed 0):
## every track then starts with its pose at `end`.
static func _shorten_windup(animation: Animation, end: float, speed: float) -> void:
	for track in animation.get_track_count():
		var type := animation.track_get_type(track)
		var keys: Array = []  # [time, value]
		if speed <= 0.0:
			var at_end: Variant
			match type:
				Animation.TYPE_POSITION_3D: at_end = animation.position_track_interpolate(track, end)
				Animation.TYPE_ROTATION_3D: at_end = animation.rotation_track_interpolate(track, end)
				Animation.TYPE_SCALE_3D: at_end = animation.scale_track_interpolate(track, end)
				Animation.TYPE_BLEND_SHAPE: at_end = animation.blend_shape_track_interpolate(track, end)
				Animation.TYPE_VALUE: at_end = animation.value_track_interpolate(track, end)
				_:
					push_warning("%s: track %d (type %d) not retimed" % [animation.resource_name, track, type])
					continue
			if animation.track_get_key_count(track) > 0:
				keys.append([0.0, at_end])
		for i in animation.track_get_key_count(track):
			var time := animation.track_get_key_time(track, i)
			if speed <= 0.0 and time <= end:
				continue
			keys.append([_retimed(time, end, speed), animation.track_get_key_value(track, i)])
		for i in range(animation.track_get_key_count(track) - 1, -1, -1):
			animation.track_remove_key(track, i)
		for key: Array in keys:
			animation.track_insert_key(track, key[0], key[1])
	animation.length = _retimed(animation.length, end, speed)


## Removes the hips' average horizontal travel (a straight line from the first
## to the last key) and records it. Only the drift goes: the sway and surge
## within each step stay, or the feet would slide against the body.
static func _make_in_place(animation: Animation) -> void:
	var track := animation.find_track(NodePath(HIPS_TRACK), Animation.TYPE_POSITION_3D)
	if track < 0 or animation.track_get_key_count(track) == 0:
		animation.set_meta(&"root_velocity", Vector3.ZERO)
		return
	var keys := animation.track_get_key_count(track)
	var first: Vector3 = animation.track_get_key_value(track, 0)
	var last: Vector3 = animation.track_get_key_value(track, keys - 1)
	var first_time := animation.track_get_key_time(track, 0)
	var span := maxf(animation.track_get_key_time(track, keys - 1) - first_time, 0.001)
	var travel := Vector3(last.x - first.x, 0, last.z - first.z)
	animation.set_meta(&"root_velocity", travel / span)
	for i in keys:
		var value: Vector3 = animation.track_get_key_value(track, i)
		var drift := travel * ((animation.track_get_key_time(track, i) - first_time) / span)
		animation.track_set_key_value(track, i, Vector3(value.x - drift.x, value.y, value.z - drift.z))


## Pins the hips' x/z to where they start and stores the path they took as
## "root_motion" (x/z offsets from the start, ROOT_MOTION_FPS samples).
## With `origin` (the hips' position before a cut wind-up), the hips are pinned
## there instead, as in the uncut clip, and the path first lunges over
## WINDUP_LUNGE to where the wind-up had carried the body. Without that, the
## travel during the wind-up would be lost: clips that step forward and back
## would move the player back each time.
static func _extract_root_motion(animation: Animation, origin: Variant = null) -> void:
	var track := animation.find_track(NodePath(HIPS_TRACK), Animation.TYPE_POSITION_3D)
	if track < 0 or animation.track_get_key_count(track) == 0:
		_make_in_place(animation)
		return
	var start: Vector3 = animation.position_track_interpolate(track, 0.0) if origin == null else origin
	var first: Vector3 = animation.position_track_interpolate(track, 0.0)
	var skipped := Vector2(first.x - start.x, first.z - start.z)
	var path := PackedVector2Array()
	var samples := int(ceil(animation.length * ROOT_MOTION_FPS)) + 1
	for i in samples:
		var time := minf(i / ROOT_MOTION_FPS, animation.length)
		var p: Vector3 = animation.position_track_interpolate(track, time)
		var lunge := smoothstep(0.0, WINDUP_LUNGE, time)
		path.append(Vector2(p.x - start.x, p.z - start.z) - skipped * (1.0 - lunge))
	animation.set_meta(&"root_motion", path)
	animation.set_meta(&"root_motion_fps", ROOT_MOTION_FPS)
	var end := path[path.size() - 1]
	animation.set_meta(&"root_velocity", Vector3(end.x, 0, end.y) / maxf(animation.length, 0.001))
	for i in animation.track_get_key_count(track):
		var value: Vector3 = animation.track_get_key_value(track, i)
		animation.track_set_key_value(track, i, Vector3(start.x, value.y, start.z))


## Takes the hips' turn around the vertical axis out of the animation and
## stores it as "root_yaw" (radians from the start, ROOT_MOTION_FPS samples).
## These clips start in a different stance from idle (hips turned another
## way), so the turn isn't simply end minus start: the player turns by where
## the clip's end pose faces (its hips against the idle stance, `stance_yaw`),
## rounded to whole turns so the attack ends facing where it was aimed. The
## hips keep the rest, easing from the clip's start stance to the idle stance,
## so blending back to idle doesn't twist the body.
static func _extract_root_rotation(animation: Animation, stance_yaw: float) -> void:
	var track := animation.find_track(NodePath(HIPS_TRACK), Animation.TYPE_ROTATION_3D)
	if track < 0 or animation.track_get_key_count(track) == 0:
		return
	var start_yaw := _yaw_of(animation.rotation_track_interpolate(track, 0.0))
	var samples := int(ceil(animation.length * ROOT_MOTION_FPS)) + 1
	var turned := PackedFloat32Array()  # hips' turn from the start, unwrapped
	var previous := 0.0
	for i in samples:
		var raw := _yaw_of(animation.rotation_track_interpolate(track, minf(i / ROOT_MOTION_FPS, animation.length))) - start_yaw
		previous = previous + wrapf(raw - previous, -PI, PI)  # unwrapped (spins can pass 180°)
		turned.append(previous)
	var end_turn := turned[samples - 1]
	var facing := end_turn + start_yaw - stance_yaw
	var player_turn := roundf(facing / TAU) * TAU
	# The hips keep end_turn - player_turn by the end, spread over the clip.
	var kept := end_turn - player_turn
	var yaws := PackedFloat32Array()
	for i in samples:
		yaws.append(turned[i] - kept * minf(i / ROOT_MOTION_FPS / animation.length, 1.0))
	animation.set_meta(&"root_yaw", yaws)
	previous = 0.0
	for i in animation.track_get_key_count(track):
		var rotation: Quaternion = animation.track_get_key_value(track, i)
		var raw := _yaw_of(rotation) - start_yaw
		previous = previous + wrapf(raw - previous, -PI, PI)
		var taken := previous - kept * clampf(animation.track_get_key_time(track, i) / animation.length, 0.0, 1.0)
		animation.track_set_key_value(track, i, Quaternion(Vector3.UP, -taken) * rotation)


## The hips' heading in the idle pose: the stance a clip should end in.
static func _idle_stance_yaw() -> float:
	var idle: AnimationLibrary = load(IDLE_SOURCE)
	var animation := idle.get_animation(idle.get_animation_list()[0])
	var track := animation.find_track(NodePath(HIPS_TRACK), Animation.TYPE_ROTATION_3D)
	return _yaw_of(animation.rotation_track_interpolate(track, 0.0))


static func _hips_position(animation: Animation, time: float) -> Vector3:
	var track := animation.find_track(NodePath(HIPS_TRACK), Animation.TYPE_POSITION_3D)
	return animation.position_track_interpolate(track, time) if track >= 0 else Vector3.ZERO


## Heading of a hips rotation: where its forward (+Z) points on the ground.
static func _yaw_of(rotation: Quaternion) -> float:
	var forward := rotation * Vector3.BACK
	return atan2(forward.x, forward.z)
