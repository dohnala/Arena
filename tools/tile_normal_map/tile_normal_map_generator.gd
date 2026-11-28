class_name TileNormalMapGenerator
extends RefCounted
## Builds a subtle, seamless normal map for a square-grid tile texture
## (N x N equal tiles separated by grout lines).
##
## Height is built from the tile layout, not from raw brightness, so dark
## stains and grime don't turn into fake dents:
##   - grout lines are found automatically (darkest row/column near each
##     expected tile boundary) and become grooves,
##   - tile edges get a bevel sloping down into the grout,
##   - a heavily blurred copy of the texture adds very gentle surface waves,
##   - thin dark lines inside tiles (cracks) become shallow grooves.
## Output uses Godot's (OpenGL-style, green = up) normal map convention.


## albedo: the colour texture. tiles: tiles per side (4 for a 4x4 texture).
## grout_half_px / bevel_px: groove half-width and bevel width in pixels.
## detail / crack: strength of surface waves and crack grooves (0 = off).
## strength: overall steepness of the normals.
static func generate(albedo: Image, tiles: int = 4, grout_half_px: float = 5.0,
		bevel_px: float = 18.0, detail: float = 0.15, crack: float = 1.5,
		strength: float = 12.0) -> Image:
	var src := albedo.duplicate() as Image
	src.convert(Image.FORMAT_RGBA8)
	var w := src.get_width()
	var h := src.get_height()

	# Luminance at full size, plus large and small blurs (resize = fast blur).
	var lum_img := src.duplicate() as Image
	lum_img.convert(Image.FORMAT_L8)
	var lum := lum_img.get_data()
	var big := lum_img.duplicate() as Image
	big.resize(maxi(w / 16, 1), maxi(h / 16, 1), Image.INTERPOLATE_BILINEAR)
	big.resize(w, h, Image.INTERPOLATE_CUBIC)
	var lum_big := big.get_data()
	var small := lum_img.duplicate() as Image
	small.resize(maxi(w / 4, 1), maxi(h / 4, 1), Image.INTERPOLATE_BILINEAR)
	small.resize(w, h, Image.INTERPOLATE_CUBIC)
	var lum_small := small.get_data()

	# Find the grout lines and each pixel's distance to the nearest one.
	var grout_x := _find_grout(lum, w, h, tiles, true)
	var grout_y := _find_grout(lum, w, h, tiles, false)
	var dist_x := _distance_to_lines(grout_x, w)
	var dist_y := _distance_to_lines(grout_y, h)

	# Height field 0 (grout bottom) .. ~1 (tile top).
	var height := PackedFloat32Array()
	height.resize(w * h)
	for y in h:
		for x in w:
			var i := y * w + x
			var d: float = min(dist_x[x], dist_y[y])
			var tile_top := smoothstep(grout_half_px, grout_half_px + bevel_px, d)
			var waves := (lum_big[i] / 255.0 - 0.5) * 2.0 * detail
			var crack_depth: float = min(0.0, (lum[i] - lum_small[i]) / 255.0) * crack
			height[i] = tile_top * (1.0 + waves + crack_depth)

	# Normals from wrapped central differences (keeps the map seamless).
	var out := PackedByteArray()
	out.resize(w * h * 3)
	for y in h:
		var yu := (y - 1 + h) % h
		var yd := (y + 1) % h
		for x in w:
			var xl := (x - 1 + w) % w
			var xr := (x + 1) % w
			var dhdx := (height[y * w + xr] - height[y * w + xl]) * 0.5
			var dhdy := (height[yd * w + x] - height[yu * w + x]) * 0.5
			# Image y runs down; tangent-space Y (green) points up.
			var n := Vector3(-dhdx * strength, dhdy * strength, 1.0).normalized()
			var o := (y * w + x) * 3
			out[o] = int((n.x * 0.5 + 0.5) * 255.0)
			out[o + 1] = int((n.y * 0.5 + 0.5) * 255.0)
			out[o + 2] = int((n.z * 0.5 + 0.5) * 255.0)

	return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, out)


## Darkest column (or row) within a window around each expected tile boundary.
static func _find_grout(lum: PackedByteArray, w: int, h: int, tiles: int, columns: bool) -> PackedInt32Array:
	var size := w if columns else h
	var other := h if columns else w
	var mean := PackedFloat32Array()
	mean.resize(size)
	for a in size:
		var s := 0.0
		for b in other:
			s += lum[b * w + a] if columns else lum[a * w + b]
		mean[a] = s / other

	var cell := float(size) / tiles
	var window := int(cell * 0.15)
	var lines := PackedInt32Array()
	for k in tiles:
		var expected := int(round(k * cell))
		var best := expected
		var best_val := INF
		for off in range(-window, window + 1):
			var p := (expected + off + size) % size
			if mean[p] < best_val:
				best_val = mean[p]
				best = p
		lines.append(best)
	return lines


## Wrapped distance from every pixel index to the nearest line.
static func _distance_to_lines(lines: PackedInt32Array, size: int) -> PackedFloat32Array:
	var dist := PackedFloat32Array()
	dist.resize(size)
	for p in size:
		var best := float(size)
		for l in lines:
			var d: int = abs(p - l)
			best = min(best, float(min(d, size - d)))
		dist[p] = best
	return dist


## Normal map for ANY joint pattern (staggered bricks, slabs, flagstones):
## joints are found as thin lines darker than their surroundings, so no grid
## has to be known. Broad stains stay flat because they are compared with a
## local average. All blurs wrap around the edges, keeping the map seamless.
## threshold: how much darker than the surroundings counts as a joint (0..1).
## bevel_px: width of the slope from a block's face down into the joint.
static func generate_from_grooves(albedo: Image, threshold: float = 0.08,
		bevel_px: int = 10, detail: float = 0.12, strength: float = 10.0) -> Image:
	var src := albedo.duplicate() as Image
	src.convert(Image.FORMAT_L8)
	var w := src.get_width()
	var h := src.get_height()
	var raw := src.get_data()
	var lum := PackedFloat32Array()
	lum.resize(w * h)
	for i in w * h:
		lum[i] = raw[i] / 255.0

	var local_mean := _wrap_blur(lum, w, h, 16, 2)
	var waves := _wrap_blur(lum, w, h, maxi(w / 16, 1), 2)

	# Joint mask: 1 inside a joint, 0 on a block face.
	var mask := PackedFloat32Array()
	mask.resize(w * h)
	for i in w * h:
		mask[i] = smoothstep(threshold, threshold + 0.06, local_mean[i] - lum[i])

	# Spread the mask into a bevel around every joint.
	var spread := _wrap_blur(mask, w, h, bevel_px, 2)
	var height := PackedFloat32Array()
	height.resize(w * h)
	for i in w * h:
		var face: float = 1.0 - clamp(spread[i] * 3.0, 0.0, 1.0)
		height[i] = min(face, 1.0 - mask[i]) + (waves[i] - 0.5) * 2.0 * detail

	var out := PackedByteArray()
	out.resize(w * h * 3)
	for y in h:
		var yu := (y - 1 + h) % h
		var yd := (y + 1) % h
		for x in w:
			var xl := (x - 1 + w) % w
			var xr := (x + 1) % w
			var dhdx := (height[y * w + xr] - height[y * w + xl]) * 0.5
			var dhdy := (height[yd * w + x] - height[yu * w + x]) * 0.5
			var n := Vector3(-dhdx * strength, dhdy * strength, 1.0).normalized()
			var o := (y * w + x) * 3
			out[o] = int((n.x * 0.5 + 0.5) * 255.0)
			out[o + 1] = int((n.y * 0.5 + 0.5) * 255.0)
			out[o + 2] = int((n.z * 0.5 + 0.5) * 255.0)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, out)


## Separable box blur with wrap-around edges, repeated `passes` times
## (2-3 passes approximate a Gaussian).
static func _wrap_blur(src: PackedFloat32Array, w: int, h: int, radius: int, passes: int) -> PackedFloat32Array:
	var a := src.duplicate()
	var b := PackedFloat32Array()
	b.resize(w * h)
	var size := float(radius * 2 + 1)
	for p in passes:
		for y in h:
			var row := y * w
			var sum := 0.0
			for k in range(-radius, radius + 1):
				sum += a[row + posmod(k, w)]
			for x in w:
				b[row + x] = sum / size
				sum += a[row + posmod(x + radius + 1, w)] - a[row + posmod(x - radius, w)]
		for x in w:
			var sum := 0.0
			for k in range(-radius, radius + 1):
				sum += b[posmod(k, h) * w + x]
			for y in h:
				a[y * w + x] = sum / size
				sum += b[posmod(y + radius + 1, h) * w + x] - b[posmod(y - radius, h) * w + x]
	return a
