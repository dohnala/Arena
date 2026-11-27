@tool
extends EditorScript
## Rebuilds a weathered ornament texture from its clean source.
## Open in the Script editor and use File > Run (Ctrl+Shift+X).
## Edit INPUT/OUTPUT and the grid settings for other ornaments.

const INPUT := "res://levels/ancient_temple/textures/floor_ornament_center_clean.png"
const OUTPUT := "res://levels/ancient_temple/textures/floor_ornament_center.png"
# The ornament covers 10 m in 1024 px, centred on the world origin, so the
# 1 m grout lines fall exactly on multiples of 102.4 px.
const PX_PER_M := 102.4
const GRID_OFFSET_PX := Vector2(0, 0)
const SEED := 1          # change for a different wear pattern
const STRENGTH := 0.7    # 0 = clean, 1 = heavy wear, >1 = heavier still


func _run() -> void:
	var src := Image.load_from_file(INPUT)
	var out := TextureWear.weather(src, PX_PER_M, GRID_OFFSET_PX, SEED, STRENGTH)
	var err := out.save_png(OUTPUT)
	if err != OK:
		push_error("Could not save %s (error %d)" % [OUTPUT, err])
		return
	EditorInterface.get_resource_filesystem().reimport_files(PackedStringArray([OUTPUT]))
	print("Weathered ornament saved to ", OUTPUT)
