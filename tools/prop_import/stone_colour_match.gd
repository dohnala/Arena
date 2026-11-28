class_name StoneColourMatch
extends RefCounted
## Recolours the STONE in a prop texture so it matches a reference stone
## texture (e.g. the level's wall texture), leaving wood, metal and other
## clearly coloured or very dark parts alone.
##
## Method: per-channel colour transfer (match mean and spread of R, G, B to
## the reference), applied with a soft "stone mask": pixels that are fairly
## unsaturated and not too dark count as stone.

## Saturation below which a pixel counts as stone (fades out above).
const STONE_MAX_SAT := 0.32
## Value (brightness) above which a pixel counts as stone (fades in above).
const STONE_MIN_VAL := 0.14


static func stone_weight(c: Color) -> float:
	var sat := 1.0 - smoothstep(STONE_MAX_SAT - 0.08, STONE_MAX_SAT + 0.08, c.s)
	var val := smoothstep(STONE_MIN_VAL - 0.04, STONE_MIN_VAL + 0.06, c.v)
	return sat * val


## Mean and standard deviation per channel; weights optional.
static func _stats(img: Image, use_weights: bool, skip_dark: float = 0.0) -> Array:
	var sum := Vector3.ZERO; var sq := Vector3.ZERO; var wsum := 0.0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.a < 0.5 or c.v < skip_dark: continue
			var w := stone_weight(c) if use_weights else 1.0
			if w <= 0.01: continue
			var v := Vector3(c.r, c.g, c.b)
			sum += v * w; sq += v * v * w; wsum += w
	var mean := sum / wsum
	var var_ := sq / wsum - mean * mean
	return [mean, Vector3(sqrt(max(var_.x, 1e-6)), sqrt(max(var_.y, 1e-6)), sqrt(max(var_.z, 1e-6)))]


## Returns a recoloured copy of `src`. `strength` 0..1 blends the result.
static func match(src: Image, reference: Image, strength: float = 1.0) -> Image:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var ref := reference.duplicate() as Image
	ref.convert(Image.FORMAT_RGBA8)
	var ref_stats := _stats(ref, false, 0.12)   # skip dark mortar joints
	var src_stats := _stats(img, true)
	var rm: Vector3 = ref_stats[0]; var rs: Vector3 = ref_stats[1]
	var sm: Vector3 = src_stats[0]; var ss: Vector3 = src_stats[1]
	print("stone colour: prop mean ", sm, " -> wall mean ", rm)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var w := stone_weight(c) * strength
			if w <= 0.0: continue
			var v := Vector3(c.r, c.g, c.b)
			var t := (v - sm) / ss * rs + rm
			var o := v.lerp(t, w)
			img.set_pixel(x, y, Color(clamp(o.x, 0.0, 1.0), clamp(o.y, 0.0, 1.0), clamp(o.z, 0.0, 1.0), c.a))
	return img
