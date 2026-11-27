@tool
extends EditorScript
## Regenerates a floor grime texture.
## Open this script in the Script editor and use File > Run (Ctrl+Shift+X).
## Edit the settings below for a different level, size or random pattern.

const FLOOR_SIZE_M := Vector2(32, 32)   # floor width (X) and depth (Z) in metres
const FLOOR_CENTER := Vector2(0, 0)     # floor centre in world X / Z
const PX_PER_M := 64                    # texture resolution
const SEED := 1                         # change for a different dirt pattern
const STRENGTH := 1.4                   # 1.0 = light, higher = older and dirtier
const OUTPUT := "res://levels/ancient_temple/textures/floor_grime.png"


func _run() -> void:
	var img := FloorGrimeGenerator.generate(FLOOR_SIZE_M, FLOOR_CENTER, PX_PER_M, SEED, STRENGTH)
	var err := img.save_png(OUTPUT)
	if err != OK:
		push_error("Could not save %s (error %d)" % [OUTPUT, err])
		return
	var fs := EditorInterface.get_resource_filesystem()
	if fs.get_file_type(OUTPUT) == "":
		fs.scan()
	else:
		fs.reimport_files(PackedStringArray([OUTPUT]))
	print("Floor grime saved to ", OUTPUT)
