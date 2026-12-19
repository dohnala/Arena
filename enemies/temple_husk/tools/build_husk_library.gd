extends SceneTree
## Builds res://enemies/temple_husk/temple_husk_animations.res: one
## AnimationLibrary with the Temple Husk's Mixamo zombie clips under readable
## names.
##
## Each source FBX in enemies/animations/mixamo/zombie/ is imported on its own
## as an AnimationLibrary, retargeted to Godot's humanoid profile with
## enemies/animations/mixamo_bone_map_rig5.tres (these clips came off a rig
## Mixamo named "mixamorig5"; see their .import files). Die_Forward and
## Die_Backward came off a plain "mixamorig" rig and use the Warrior's
## characters/animations/mixamo_bone_map.tres instead. Per clip, this script:
##   - renames it (Mixamo names every clip "mixamo_com"),
##   - sets looping for the idles, the walk and the run,
##   - except for the deaths (KEEP_TRAVEL: the body falls where the clip
##     takes it, so the feet don't slide back), removes the hips' average
##     horizontal travel, so it plays in place (the
##     husk's script moves the body), keeping the sway within each step, and
##     stores that travel as metadata "root_velocity" (humanoid-normalised
##     units per second, x/z; × the skeleton's motion_scale × the body's scale
##     = m/s), so the walk and the run can play at the speed the husk moves,
##   - stores HIT_TIMES as metadata "hit_time" (clip seconds): when an attack
##     lands. Measured from the striking hand: the moment it is furthest
##     forward, at the end of its fastest stretch,
##   - cuts the attacks at CUT_TIMES, dropping most of their recovery.
##
## Run again after adding clips or changing the import settings:
##   Godot --headless --path . --script res://enemies/temple_husk/tools/build_husk_library.gd

const SOURCE := "res://enemies/animations/mixamo/zombie/"
const OUTPUT := "res://enemies/temple_husk/temple_husk_animations.res"
const HIPS_TRACK := "%GeneralSkeleton:Hips"
## Source file (without .fbx) -> [clip name, loops].
const CLIPS := {
	"Idle_1": ["idle_1", true],
	"Idle_2": ["idle_2", true],
	"Walk": ["walk", true],
	"Run": ["run", true],
	"Scream": ["scream", false],
	"Reaction_Hit_Small": ["hit_small", false],
	"Reaction_Hit_Big": ["hit_big", false],
	"Attack_1": ["attack_1", false],
	"Attack_2": ["attack_2", false],
	"Attack_3": ["attack_3", false],
	"Die_Forward": ["die_forward", false],
	"Die_Backward": ["die_backward", false],
}
## Clips that keep their hips travel (root_velocity is left zero).
const KEEP_TRAVEL := ["die_forward", "die_backward"]
## Clips downloaded in place (no hips travel to read): their ground speed,
## measured from the feet instead (how fast a planted foot moves back under
## the body), in humanoid-normalised units per second like root_velocity.
## run: 3.6 m/s on the husk (body ×2.75, skeleton motion_scale 0.51), its
## stride every 0.8 s. The same measure gives the walk's 0.46 m/s, matching
## its hips travel.
const IN_PLACE_SPEEDS := {
	"run": Vector3(0, 0, 2.57),
}
## When each attack lands (clip seconds). attack_1: a right-handed swipe
## across; attack_2: a right-handed claw from above; attack_3: both hands
## slammed down.
const HIT_TIMES := {
	"attack_1": 1.03,
	"attack_2": 1.28,
	"attack_3": 1.47,
}
## Where each attack clip is cut (clip seconds): the full wind-up stays, but
## the long recovery after the hit doesn't, so the husk gets moving again
## (it blends from here into its run, walk or idle). Measured after the hit:
## the moment the pose is nearest to an idle or run pose (mean bone offset
## from the hips, on the husk), with the follow-through mostly spent; the
## clips' own last frames are no nearer. Recovery left after the hit:
## attack_1 0.64 s (was 1.60), attack_2 0.87 s (was 2.55), attack_3 1.00 s
## (was 3.16; the slam stays down a moment, then rises).
const CUT_TIMES := {
	"attack_1": 1.67,
	"attack_2": 2.15,
	"attack_3": 2.47,
}


func _initialize() -> void:
	var library := AnimationLibrary.new()
	for source: String in CLIPS:
		var clip_name: String = CLIPS[source][0]
		var imported: AnimationLibrary = load(SOURCE + source + ".fbx")
		if imported == null or imported.get_animation_list().is_empty():
			push_error("Missing or empty: " + source)
			continue
		var animation: Animation = imported.get_animation(imported.get_animation_list()[0]).duplicate(true)
		animation.resource_name = clip_name
		animation.loop_mode = Animation.LOOP_LINEAR if CLIPS[source][1] else Animation.LOOP_NONE
		if clip_name in KEEP_TRAVEL:
			animation.set_meta(&"root_velocity", Vector3.ZERO)
		else:
			_make_in_place(animation)
		if IN_PLACE_SPEEDS.has(clip_name):
			animation.set_meta(&"root_velocity", IN_PLACE_SPEEDS[clip_name])
		if HIT_TIMES.has(clip_name):
			animation.set_meta(&"hit_time", HIT_TIMES[clip_name])
		if CUT_TIMES.has(clip_name):
			animation.length = minf(animation.length, CUT_TIMES[clip_name])
		library.add_animation(StringName(clip_name), animation)
	var err := ResourceSaver.save(library, OUTPUT)
	print("Saved %d clips to %s (%s)" % [library.get_animation_list().size(), OUTPUT, error_string(err)])
	quit(0 if err == OK else 1)


## Removes the hips' average horizontal travel (a straight line from the first
## to the last key) and records it as "root_velocity". Only the drift goes:
## the sway and surge within each step stay, or the feet would slide.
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
