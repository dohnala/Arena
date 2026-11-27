class_name FloorGrimeGenerator
extends RefCounted
## Builds a non-repeating "age and dirt" texture for a floor, to be used as a
## Decal on top of the floor tiles and floor ornaments.
##
## The tile grid is the world's 1 m grid (the same grid the world-triplanar
## floor materials use), so per-tile effects always line up with the tiles.
## Pixel (0, 0) is the floor's -X/-Z corner; +X goes right, +Z goes down,
## which matches how a Decal maps its texture.

const GRIME_COLOR := Color(0.09, 0.07, 0.06)   # dark soot / old dirt
const DUST_COLOR := Color(0.42, 0.39, 0.35)    # pale dust
const CRACK_COLOR := Color(0.04, 0.03, 0.03)   # crack lines and chips
const MAX_GRIME_ALPHA := 0.85


## size_m: floor size in metres (X, Z). center: floor centre in world X/Z.
## px_per_m: texture resolution. seed: change it for a different pattern.
## strength: overall amount of dirt (1.0 = default, higher = older/dirtier).
static func generate(size_m: Vector2, center: Vector2, px_per_m: int, seed: int, strength: float = 1.0) -> Image:
	var w := int(round(size_m.x * px_per_m))
	var h := int(round(size_m.y * px_per_m))
	var origin := center - size_m / 2.0

	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var tiles := _make_tiles(origin, size_m, rng)

	# Noise layers, generated natively (fast), sized in metres.
	var stains := _noise_image(seed + 1, 0.12, 4, px_per_m, w, h)   # big blotches, ~8 m
	var mottle := _noise_image(seed + 2, 0.6, 3, px_per_m, w, h)    # medium variation
	var dust := _noise_image(seed + 3, 0.2, 3, px_per_m, w, h)      # dusty patches
	var stains_d := stains.get_data()
	var mottle_d := mottle.get_data()
	var dust_d := dust.get_data()

	var out := PackedByteArray()
	out.resize(w * h * 4)

	var last_key := Vector2i(1 << 30, 0)
	var tile: Dictionary = {}

	for y in h:
		var wz := origin.y + (y + 0.5) / px_per_m
		var tz := int(floor(wz))
		var fz := wz - tz
		var edge_z: float = min(wz - origin.y, origin.y + size_m.y - wz)
		for x in w:
			var i := y * w + x
			var wx := origin.x + (x + 0.5) / px_per_m
			var tx := int(floor(wx))
			var fx := wx - tx

			var key := Vector2i(tx, tz)
			if key != last_key:
				tile = tiles.get(key, {})
				last_key = key

			var s := stains_d[i] / 255.0
			var m := mottle_d[i] / 255.0
			var du := dust_d[i] / 255.0

			# 1. Per-tile dirt level (clean / dusty / dirty / very dirty).
			var grime: float = tile.get("dirt", 0.2) * (0.55 + 0.45 * m)
			# 2. Big stains crossing many tiles (hides texture repetition).
			grime += smoothstep(0.55, 0.85, s) * 0.45
			# 3. Dirt collected in the grout between tiles.
			var e: float = min(min(fx, 1.0 - fx), min(fz, 1.0 - fz))
			grime += (1.0 - smoothstep(0.0, 0.07, e)) * (0.25 + 0.3 * m)
			# 4. Darker towards the walls / room edges.
			var edge: float = min(min(wx - origin.x, origin.x + size_m.x - wx), edge_z)
			grime += (1.0 - smoothstep(0.0, 3.0, edge)) * 0.35

			# Gritty, uneven alpha.
			grime *= (0.85 + 0.3 * _hash01(x, y, seed)) * strength
			grime = clamp(grime, 0.0, MAX_GRIME_ALPHA)

			var dust_a: float = clamp(smoothstep(0.5, 0.8, du) * 0.22 * strength, 0.0, 0.5) * (1.0 - grime)

			# 5. Damage: crack lines and chipped corners on some tiles.
			var damage := 0.0
			if tile.has("crack"):
				var c: Array = tile["crack"]
				var dist := _dist_to_segment(Vector2(fx, fz), c[0], c[1]) + (m - 0.5) * 0.02
				damage = max(damage, (1.0 - smoothstep(0.006, 0.014, dist)) * 0.9)
				damage = max(damage, (1.0 - smoothstep(0.0, 0.06, dist)) * 0.3)
			if tile.has("chip"):
				var corner: Vector2 = tile["chip"]
				var r: float = tile["chip_r"] * (0.8 + 0.4 * m)
				var cd := Vector2(fx, fz).distance_to(corner)
				damage = max(damage, (1.0 - smoothstep(r - 0.02, r, cd)) * 0.75)

			# Composite: dust, then grime, then damage on top.
			var col := Color(DUST_COLOR.r, DUST_COLOR.g, DUST_COLOR.b, dust_a)
			col = _over(col, Color(GRIME_COLOR.r, GRIME_COLOR.g, GRIME_COLOR.b, grime))
			col = _over(col, Color(CRACK_COLOR.r, CRACK_COLOR.g, CRACK_COLOR.b, damage))

			var o := i * 4
			out[o] = int(col.r * 255.0)
			out[o + 1] = int(col.g * 255.0)
			out[o + 2] = int(col.b * 255.0)
			out[o + 3] = int(col.a * 255.0)

	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)


static func _make_tiles(origin: Vector2, size_m: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var tiles := {}
	for tz in range(int(floor(origin.y)), int(ceil(origin.y + size_m.y))):
		for tx in range(int(floor(origin.x)), int(ceil(origin.x + size_m.x))):
			var t := {}
			var r := rng.randf()
			if r < 0.35:
				t["dirt"] = rng.randf_range(0.0, 0.08)    # clean
			elif r < 0.70:
				t["dirt"] = rng.randf_range(0.12, 0.25)   # dusty
			elif r < 0.90:
				t["dirt"] = rng.randf_range(0.30, 0.45)   # dirty
			else:
				t["dirt"] = rng.randf_range(0.50, 0.65)   # very dirty
			if rng.randf() < 0.10:
				t["crack"] = _random_crack(rng)
			if rng.randf() < 0.07:
				t["chip"] = Vector2(rng.randi_range(0, 1), rng.randi_range(0, 1))
				t["chip_r"] = rng.randf_range(0.12, 0.25)
			tiles[Vector2i(tx, tz)] = t
	return tiles


static func _random_crack(rng: RandomNumberGenerator) -> Array:
	# A line from one tile edge to a different edge, in tile-local 0..1 space.
	var edges := [0, 1, 2, 3]
	var a: int = edges.pop_at(rng.randi_range(0, 3))
	var b: int = edges[rng.randi_range(0, 2)]
	return [_point_on_edge(a, rng), _point_on_edge(b, rng)]


static func _point_on_edge(edge: int, rng: RandomNumberGenerator) -> Vector2:
	var t := rng.randf_range(0.15, 0.85)
	match edge:
		0: return Vector2(t, 0.0)
		1: return Vector2(1.0, t)
		2: return Vector2(t, 1.0)
		_: return Vector2(0.0, t)


static func _noise_image(seed: int, freq_per_m: float, octaves: int, px_per_m: int, w: int, h: int) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq_per_m / px_per_m
	n.fractal_octaves = octaves
	var img := n.get_image(w, h)
	img.convert(Image.FORMAT_L8)
	return img


static func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t: float = clamp((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _hash01(x: int, y: int, seed: int) -> float:
	var h := (x * 374761393 + y * 668265263 + seed * 2147483647) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0


static func _over(base: Color, top: Color) -> Color:
	var oa := top.a + base.a * (1.0 - top.a)
	if oa <= 0.0001:
		return Color(0, 0, 0, 0)
	return Color(
		(top.r * top.a + base.r * base.a * (1.0 - top.a)) / oa,
		(top.g * top.a + base.g * base.a * (1.0 - top.a)) / oa,
		(top.b * top.a + base.b * base.a * (1.0 - top.a)) / oa,
		oa)
