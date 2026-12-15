extends SceneTree
## Paints the floor splats IchorSpray leaves: assets/vfx/ichor_splat_<n>.png,
## VARIANTS of them. Each is a dark ichor stain: a lumpy main blob a little
## off centre, satellite drops flung further along +X (IchorSpray turns that
## the way the spray flew) and a few thin streaks. Near-black green, thicker
## (darker, more opaque) in the middle, with a faint wet sheen at the rims.
## Colour is baked in; alpha is the shape.
##
##   Godot --headless --path . --script res://effects/tools/make_ichor_splats.gd

const OUT := "res://assets/vfx/ichor_splat_%d.png"
const VARIANTS := 3
const SIZE := 256
## Ichor colour at its thickest and at its thin, wet rim.
const DEEP := Color(0.02, 0.035, 0.02)
const RIM := Color(0.09, 0.15, 0.06)


func _initialize() -> void:
	for variant in VARIANTS:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7919 * (variant + 1)
		var noise := FastNoiseLite.new()
		noise.seed = rng.randi()
		noise.frequency = 0.045
		# Blobs: [centre (px), radius (px)]; their union is the stain.
		var blobs: Array = [[Vector2(SIZE * 0.42, SIZE * 0.5), SIZE * rng.randf_range(0.17, 0.21)]]
		for i in rng.randi_range(5, 8):
			var along := rng.randf_range(0.2, 0.46) * SIZE
			var aside := rng.randf_range(-0.16, 0.16) * SIZE
			blobs.append([Vector2(SIZE * 0.42 + along, SIZE * 0.5 + aside), rng.randf_range(0.012, 0.035) * SIZE])
		for i in rng.randi_range(3, 5):
			var angle := rng.randf_range(-0.6, 0.6)
			var start := rng.randf_range(0.12, 0.2) * SIZE
			var length := rng.randf_range(0.12, 0.26) * SIZE
			for s in 12:
				var t := s / 11.0
				var at := Vector2(SIZE * 0.42, SIZE * 0.5) + Vector2.from_angle(angle) * (start + length * t)
				blobs.append([at, lerpf(0.022, 0.006, t) * SIZE])
		var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		for y in SIZE:
			for x in SIZE:
				var p := Vector2(x + 0.5, y + 0.5)
				# How far inside the stain (px; > 0 inside), lumpy edged.
				var inside := -INF
				for blob: Array in blobs:
					inside = maxf(inside, blob[1] - p.distance_to(blob[0]))
				inside += noise.get_noise_2d(x, y) * 7.0
				var alpha := clampf(inside / 3.0, 0.0, 1.0)
				if alpha <= 0.0:
					image.set_pixel(x, y, Color(RIM, 0.0))
					continue
				# Thick in the middle: darker and fully opaque; thin at the rim.
				var thick := clampf(inside / 18.0, 0.0, 1.0)
				var color := RIM.lerp(DEEP, thick)
				image.set_pixel(x, y, Color(color, alpha * lerpf(0.75, 0.97, thick)))
		var err := image.save_png(OUT % variant)
		print("Saved %s (%s)" % [OUT % variant, error_string(err)])
	quit()
