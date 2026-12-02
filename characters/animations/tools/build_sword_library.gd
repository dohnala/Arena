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
##
## Run again after changing the mapping below or the import settings:
##   Godot --headless --path . --script res://characters/animations/tools/build_sword_library.gd

const PACK := "res://characters/animations/mixamo/sword_and_shield/"
const ROLLS := "res://characters/animations/mixamo/rolls/"
const OUTPUT := "res://characters/animations/sword_and_shield.res"
const HIPS_TRACK := "%GeneralSkeleton:Hips"
const ROOT_MOTION_FPS := 30.0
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


func _initialize() -> void:
	var library := AnimationLibrary.new()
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
		if clip_name in ROOT_MOTION_CLIPS:
			_extract_root_motion(animation)
			if clip_name in ROOT_ROTATION_CLIPS:
				_extract_root_rotation(animation)
		else:
			_make_in_place(animation)
		if STRIKE_ENDS.has(clip_name):
			animation.set_meta(&"strike_end", STRIKE_ENDS[clip_name])
		library.add_animation(StringName(clip_name), animation)
	var err := ResourceSaver.save(library, OUTPUT)
	print("Saved %d clips to %s (%s)" % [library.get_animation_list().size(), OUTPUT, error_string(err)])
	quit(0 if err == OK else 1)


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
static func _extract_root_motion(animation: Animation) -> void:
	var track := animation.find_track(NodePath(HIPS_TRACK), Animation.TYPE_POSITION_3D)
	if track < 0 or animation.track_get_key_count(track) == 0:
		_make_in_place(animation)
		return
	var start: Vector3 = animation.position_track_interpolate(track, 0.0)
	var path := PackedVector2Array()
	var samples := int(ceil(animation.length * ROOT_MOTION_FPS)) + 1
	for i in samples:
		var p: Vector3 = animation.position_track_interpolate(track, minf(i / ROOT_MOTION_FPS, animation.length))
		path.append(Vector2(p.x - start.x, p.z - start.z))
	animation.set_meta(&"root_motion", path)
	animation.set_meta(&"root_motion_fps", ROOT_MOTION_FPS)
	var end := path[path.size() - 1]
	animation.set_meta(&"root_velocity", Vector3(end.x, 0, end.y) / maxf(animation.length, 0.001))
	for i in animation.track_get_key_count(track):
		var value: Vector3 = animation.track_get_key_value(track, i)
		animation.track_set_key_value(track, i, Vector3(start.x, value.y, start.z))


## Takes the hips' turn around the vertical axis out of the animation and
## stores it as "root_yaw" (radians from the start, ROOT_MOTION_FPS samples).
static func _extract_root_rotation(animation: Animation) -> void:
	var track := animation.find_track(NodePath(HIPS_TRACK), Animation.TYPE_ROTATION_3D)
	if track < 0 or animation.track_get_key_count(track) == 0:
		return
	var start_yaw := _yaw_of(animation.rotation_track_interpolate(track, 0.0))
	var yaws := PackedFloat32Array()
	var previous := 0.0
	var samples := int(ceil(animation.length * ROOT_MOTION_FPS)) + 1
	for i in samples:
		var raw := _yaw_of(animation.rotation_track_interpolate(track, minf(i / ROOT_MOTION_FPS, animation.length))) - start_yaw
		previous = previous + wrapf(raw - previous, -PI, PI)  # unwrapped (spins can pass 180°)
		yaws.append(previous)
	animation.set_meta(&"root_yaw", yaws)
	previous = 0.0
	for i in animation.track_get_key_count(track):
		var rotation: Quaternion = animation.track_get_key_value(track, i)
		var raw := _yaw_of(rotation) - start_yaw
		previous = previous + wrapf(raw - previous, -PI, PI)
		animation.track_set_key_value(track, i, Quaternion(Vector3.UP, -previous) * rotation)


## Heading of a hips rotation: where its forward (+Z) points on the ground.
static func _yaw_of(rotation: Quaternion) -> float:
	var forward := rotation * Vector3.BACK
	return atan2(forward.x, forward.z)
