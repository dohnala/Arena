@tool
extends EditorScript
## Builds a seamless gold border strip (repeats along X) in two versions:
## clean, and weathered with TextureWear.
## Open in the Script editor and use File > Run (Ctrl+Shift+X).

const OUT_CLEAN := "res://levels/ancient_temple/textures/gold_border_clean.png"
const OUT_WORN := "res://levels/ancient_temple/textures/gold_border.png"

const LENGTH_M := 16.0          # one repeat of the texture along X
const WIDTH_M := 1.0            # strip width (Y)
const PX_PER_M := 128.0
# Gold band across the strip, in metres from the top edge (UV v = 0, the
# strip's local -Z side). 30 cm thick, same as the ornament's outer border.
const BAND_FROM_M := 0.0
const BAND_TO_M := 0.3
const GOLD := Color(0.74, 0.54, 0.27)   # same gold as the centre ornament

const SEED := 2                 # change for a different wear pattern
const STRENGTH := 0.7           # same wear as the centre ornament


func _run() -> void:
	var clean := build_clean()
	clean.save_png(OUT_CLEAN)
	# Cracks only across the strip (vertical lines every 1 m), never along it.
	var worn := TextureWear.weather(clean, PX_PER_M, Vector2.ZERO, SEED, STRENGTH, true, true, false)
	worn.save_png(OUT_WORN)
	var fs := EditorInterface.get_resource_filesystem()
	fs.scan()
	fs.reimport_files(PackedStringArray([OUT_CLEAN, OUT_WORN]))
	print("Gold border saved: ", OUT_CLEAN, ", ", OUT_WORN)


static func build_clean() -> Image:
	var w := int(LENGTH_M * PX_PER_M)
	var h := int(WIDTH_M * PX_PER_M)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var m := (y + 0.5) / PX_PER_M
		# Anti-aliased band edges (about 1 px soft).
		var px := 1.0 / PX_PER_M
		var a: float = clamp((m - BAND_FROM_M) / px + 0.5, 0.0, 1.0) * clamp((BAND_TO_M - m) / px + 0.5, 0.0, 1.0)
		var c := Color(GOLD.r, GOLD.g, GOLD.b, a)
		for x in w:
			img.set_pixel(x, y, c)
	return img
