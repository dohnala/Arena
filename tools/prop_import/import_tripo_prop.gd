@tool
extends EditorScript
## Imports a Tripo GLB as a ready-to-place prop.
## 1. Download the model from Tripo (the *_meshopt.glb file is fine).
## 2. Fill in the settings below.
## 3. Open this script in the Script editor and use File > Run (Ctrl+Shift+X).
## The editor freezes for a few seconds while the GLB is decoded.
## Needs Bun installed (it runs glTF Transform to decode Tripo's compression).

# Downloaded Tripo GLB (absolute path, or res:// if it's inside the project).
const SOURCE_GLB := "C:/Users/dohna/Downloads/tripo_model.glb"
# Where the prop folder goes, and its snake_case name.
const PROP_DIR := "res://levels/ancient_temple/props/vase"
const PROP_NAME := "vase"
# Final height in metres (width and depth keep the model's proportions).
const TARGET_HEIGHT_M := 1.1
# Optional exact width in metres (0 = keep the model's proportions).
# Use the same height + width for props that must be interchangeable.
const TARGET_WIDTH_M := 0.0
# Turn the model around Y before fitting if Tripo built it sideways (90 / -90 / 180).
const YAW_DEG := 0.0
# Material: stone/clay ~0.9 roughness, metallic 0. Bronze ~0.6 / 0.4.
const ROUGHNESS := 0.9
const METALLIC := 0.0


func _run() -> void:
	var err := TripoPropImporter.import_prop(SOURCE_GLB, PROP_DIR, PROP_NAME, TARGET_HEIGHT_M, ROUGHNESS, METALLIC, TARGET_WIDTH_M, YAW_DEG)
	if err != OK:
		push_error("Prop import failed (error %d). See the messages above." % err)
		return
	EditorInterface.get_resource_filesystem().scan()
	print("Done. Drag %s/%s.tscn into a level." % [PROP_DIR, PROP_NAME])
