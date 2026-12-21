extends SceneTree
## Builds the Ravager's retargeted mutant library and custom in-place stagger.
## Run after importing the FBXs:
## Godot --headless --path . --script res://enemies/ravager/tools/build_ravager_library.gd
## The body drives horizontal jump travel and turning on the server. Keep
## vertical motion and local pivot sway on the rig. Record the apex so the
## AI can accelerate only the descent without changing the wind-up.
## Run was supplied in place. Planted toes travel 1.089 m (frames 10-17)
## and 1.108 m (23-4) at 30 fps on the 6x rig. Average 4.71 m/s divided by
## 6 * motion_scale (0.33679) gives 2.33 normalized units/s.

const SOURCE := "res://enemies/animations/mixamo/mutant/"
const OUTPUT := "res://enemies/ravager/ravager_animations.res"
const CLIPS := [
	"Idle", "Run", "Turn_Left_90", "Turn_Right_90", "Die", "Roar",
	"Attack_Swipe_Left", "Attack_Swipe_Right", "Attack_Jump",
]
## Clip seconds at maximum swipe reach or ground contact, sampled at 30 fps.
const HIT_TIMES := {
	"attack_swipe_left": 40.0 / 30.0,
	"attack_swipe_right": 40.0 / 30.0,
	"attack_jump": 50.0 / 30.0,
}


func _initialize() -> void:
	var library := AnimationLibrary.new()
	for source: String in CLIPS:
		var imported := load(SOURCE + source + ".fbx") as AnimationLibrary
		if not imported or imported.get_animation_list().size() != 1:
			push_error("Expected one animation in " + source)
			quit(1)
			return
		var clip := imported.get_animation(imported.get_animation_list()[0]).duplicate(true) as Animation
		var hips := clip.find_track(^"%GeneralSkeleton:Hips", Animation.TYPE_POSITION_3D)
		if hips < 0:
			push_error("Missing retargeted hips in " + source)
			quit(1)
			return
		var key := source.to_lower()
		clip.resource_name = key
		clip.loop_mode = Animation.LOOP_LINEAR if key in ["idle", "run"] else Animation.LOOP_NONE
		clip.set_meta(&"root_velocity", Vector3(0, 0, 2.33) if key == "run" else Vector3.ZERO)
		if HIT_TIMES.has(key):
			clip.set_meta(&"hit_time", HIT_TIMES[key])
		if key == "attack_jump":
			var highest := -INF
			for i in clip.track_get_key_count(hips):
				var pos: Vector3 = clip.track_get_key_value(hips, i)
				if pos.y > highest:
					highest = pos.y
					clip.set_meta(&"apex", clip.track_get_key_time(hips, i))
				clip.track_set_key_value(hips, i, Vector3.UP * pos.y)
		if key.begins_with("turn_"):
			var angle := PI / 2 if key == "turn_left_90" else -PI / 2
			clip.set_meta(&"turn_angle", angle)
			var rotation := clip.find_track(^"%GeneralSkeleton:Hips", Animation.TYPE_ROTATION_3D)
			# The main pivot is between frames 9 and 42. Apply its inverse
			# to the skeleton so the body's yaw doesn't turn the mesh twice.
			clip.set_meta(&"pivot", Vector2(0.3, 1.4))
			for track in [rotation, hips]:
				for i in clip.track_get_key_count(track):
					var time := clip.track_get_key_time(track, i)
					var undo := Quaternion(Vector3.UP, -angle * smoothstep(0.3, 1.4, time))
					clip.track_set_key_value(track, i, undo * clip.track_get_key_value(track, i))
		library.add_animation(key, clip)
	var stagger := preload("res://enemies/ravager/tools/bake_stagger.gd").bake(library.get_animation(&"idle"))
	library.add_animation(&"stagger", stagger)
	var err := ResourceSaver.save(library, OUTPUT)
	print("[Ravager] Saved %d clips (%s)" % [library.get_animation_list().size(), error_string(err)])
	quit(0 if err == OK else 1)
