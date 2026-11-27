class_name TextureWear
extends RefCounted
## Weathers a painted floor ornament (an RGBA texture where alpha = paint).
## Only painted pixels are changed; transparent areas stay transparent.
##
## Effects, each scaled by `strength`:
##   - uneven fading: large soft patches that are lighter or darker,
##   - grime: brownish dirt patches darkening the paint,
##   - chipped paint: holes where the floor shows through,
##   - grout cracks: paint broken along the 1 m tile grid,
##   - scratches: thin random lines of worn-off paint,
##   - grain: fine speckle so nothing looks airbrushed.
##
## px_per_m and grid_offset_px place the tile grid: a grout line runs at
## every grid_offset_px + k * px_per_m.
## seamless: make every effect tile across the image edges (for repeating
## textures such as border strips).
## crack_x / crack_y: draw grout cracks across X (vertical lines) / across Y
## (horizontal lines).

const GRIME_COLOR := Color(0.22, 0.15, 0.09)
const SCRATCHES_PER_M2 := 0.4


static func weather(src: Image, px_per_m: float, grid_offset_px: Vector2 = Vector2.ZERO,
		seed: int = 1, strength: float = 1.0, seamless: bool = false,
		crack_x: bool = true, crack_y: bool = true) -> Image:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()

	var fade := _noise(seed + 1, 0.5, 3, px_per_m, w, h, seamless)    # ~2 m patches
	var grime := _noise(seed + 2, 0.9, 4, px_per_m, w, h, seamless)   # ~1 m patches
	var chips := _noise(seed + 3, 2.5, 4, px_per_m, w, h, seamless)   # small flakes
	var area_m2 := (w / px_per_m) * (h / px_per_m)
	var scratch_mask := _scratches(w, h, px_per_m, seed + 4,
			int(round(area_m2 * SCRATCHES_PER_M2 * strength)), seamless)

	for y in h:
		var gy := _grid_dist(y + 0.5 - grid_offset_px.y, px_per_m) / px_per_m if crack_y else 1.0
		for x in w:
			var i := y * w + x
			var o := i * 4
			var a := data[o + 3] / 255.0
			if a <= 0.0:
				continue
			var col := Color(data[o] / 255.0, data[o + 1] / 255.0, data[o + 2] / 255.0)

			# Uneven fading: 0.7x .. 1.05x brightness.
			var f := fade[i] / 255.0
			col *= lerp(1.0, 0.7 + 0.35 * f, clamp(strength, 0.0, 1.0))
			# Grime patches.
			var g := smoothstep(0.55, 0.85, grime[i] / 255.0) * 0.55 * strength
			col = col.lerp(GRIME_COLOR, clamp(g, 0.0, 0.8))

			# Chipped paint: holes.
			var chip: float = smoothstep(0.64, 0.7, chips[i] / 255.0) * clamp(strength, 0.0, 1.0)
			a *= 1.0 - chip * 0.9
			# Cracks along the tile grid (grout).
			var gx := _grid_dist(x + 0.5 - grid_offset_px.x, px_per_m) / px_per_m if crack_x else 1.0
			var gd: float = min(gx, gy)
			a *= 1.0 - (1.0 - smoothstep(0.012, 0.025, gd)) * 0.7 * clamp(strength, 0.0, 1.0)
			col = col.lerp(GRIME_COLOR, (1.0 - smoothstep(0.02, 0.06, gd)) * 0.4 * clamp(strength, 0.0, 1.0))
			# Scratches.
			a *= 1.0 - scratch_mask[i] / 255.0 * 0.6
			# Grain.
			a *= 0.9 + 0.1 * _hash01(x, y, seed)

			data[o] = int(clamp(col.r, 0.0, 1.0) * 255.0)
			data[o + 1] = int(clamp(col.g, 0.0, 1.0) * 255.0)
			data[o + 2] = int(clamp(col.b, 0.0, 1.0) * 255.0)
			data[o + 3] = int(clamp(a, 0.0, 1.0) * 255.0)

	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)


static func _noise(seed: int, freq_per_m: float, octaves: int, px_per_m: float, w: int, h: int,
		seamless: bool = false) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq_per_m / px_per_m
	n.fractal_octaves = octaves
	var img := n.get_seamless_image(w, h) if seamless else n.get_image(w, h)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


## Distance (in pixels) from p to the nearest grid line.
static func _grid_dist(p: float, period: float) -> float:
	var m := fposmod(p, period)
	return min(m, period - m)


## Mask (0..255) of thin random scratch lines.
static func _scratches(w: int, h: int, px_per_m: float, seed: int, count: int,
		seamless: bool = false) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(w * h)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for s in count:
		var start := Vector2(rng.randf() * w, rng.randf() * h)
		var length := rng.randf_range(0.3, 1.2) * px_per_m
		var dir := Vector2.from_angle(rng.randf() * TAU)
		var steps := int(length)
		for t in steps:
			var p := start + dir * t
			var px := int(floor(p.x))
			var py := int(floor(p.y))
			if seamless:
				px = posmod(px, w)
				py = posmod(py, h)
			elif px < 0 or py < 0 or px >= w or py >= h:
				break
			# Taper at both ends.
			var k := sin(PI * float(t) / steps)
			mask[py * w + px] = max(mask[py * w + px], int(255 * k))
	return mask


static func _hash01(x: int, y: int, seed: int) -> float:
	var hh := (x * 374761393 + y * 668265263 + seed * 2147483647) & 0x7fffffff
	hh = ((hh ^ (hh >> 13)) * 1274126177) & 0x7fffffff
	return float(hh & 0xffff) / 65535.0
