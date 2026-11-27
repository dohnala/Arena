@tool
extends EditorScript
## Regenerates normal maps for grid tile textures.
## Open in the Script editor and use File > Run (Ctrl+Shift+X).
## Each output is saved next to its texture as <name>_normal.png.

const TEXTURES := [
	"res://levels/ancient_temple/textures/ancient_floor_tiles.png",
	"res://levels/ancient_temple/textures/ancient_floor_tiles_painted.png",
]
const TILES := 4             # tiles per side in each texture
const GROUT_HALF_PX := 5.0   # groove half-width
const BEVEL_PX := 18.0       # bevel width at tile edges
const DETAIL := 0.15         # gentle surface waves
const CRACK := 1.5           # crack groove depth
const STRENGTH := 12.0       # overall steepness (use the material's normal scale to fine-tune)


func _run() -> void:
	var outputs := PackedStringArray()
	for path in TEXTURES:
		var albedo := Image.load_from_file(path)
		var normal := TileNormalMapGenerator.generate(albedo, TILES, GROUT_HALF_PX, BEVEL_PX, DETAIL, CRACK, STRENGTH)
		var out_path: String = path.get_basename() + "_normal.png"
		var err := normal.save_png(out_path)
		if err != OK:
			push_error("Could not save %s (error %d)" % [out_path, err])
			continue
		outputs.append(out_path)
		print("Saved ", out_path)
	EditorInterface.get_resource_filesystem().scan()
	EditorInterface.get_resource_filesystem().reimport_files(outputs)
