class_name RavagerLanding
extends Node3D
## Rendered peers only. Short, branching fractures sit flat on the temple floor.
## Opaque dark cores and a gradual taper keep the outer branches readable at gameplay zoom.
## Each burst stays at the actual contact point as the Ravager moves away.

var _dust := DustPuffs.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_dust.emitting = false
	_dust.one_shot = true
	_dust.explosiveness = 1.0
	_dust.amount = 26
	_dust.lifetime = 0.85
	_dust.dust_color = Color(0.55, 0.48, 0.43, 0.25)
	_dust.puff_size = 0.9
	_dust.drift = Vector2(2.5, 5.2)
	_dust.spread = 88.0
	add_child(_dust)


func burst(point: Vector3, radius: float, count: int) -> void:
	_dust.burst(point, 1.05)
	if count > 0:
		var rocks := MoltenImpact.new()
		add_child(rocks)
		rocks.scatter_floor(point, count)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var angle := _rng.randf_range(0.0, TAU)
	for i in 9:
		angle += TAU / 9.0 + _rng.randf_range(-0.2, 0.2)
		var ray := Vector3.FORWARD.rotated(Vector3.UP, angle)
		_split(surface, point, Vector3.ZERO, ray, radius * _rng.randf_range(0.72, 1.0), 8)
	var mesh := surface.commit()
	if mesh.get_surface_count() == 0:
		return
	var mark := MeshInstance3D.new()
	mark.top_level = true
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.mesh = mesh
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color = Color(0.009, 0.006, 0.011, 1.0)
	mark.material_override = ink
	add_child(mark)
	mark.global_position = point + Vector3.UP * 0.035
	var fade := mark.create_tween()
	fade.tween_property(ink, "albedo_color:a", 0.0, 0.85).set_delay(1.35)
	fade.tween_callback(mark.queue_free)


## Taper strips to a point and stop them at gaps or raised obstacles.
func _split(surface: SurfaceTool, center: Vector3, start: Vector3, ray: Vector3, length: float, steps: int) -> void:
	var side := ray.cross(Vector3.UP)
	var p := start
	var width := 0.073 if steps == 8 else 0.031
	var edge := side * width
	var space := get_world_3d().direct_space_state
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var q := start + ray * length * t + side * length / steps * _rng.randf_range(-0.48, 0.48)
		var at := center + q
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				at + Vector3.UP * 0.5, at - Vector3.UP * 0.5, EnemyBody.WORLD_LAYER))
		if hit.is_empty() or absf(hit.position.y - center.y) > 0.2:
			break
		var tip := side * width * (1.0 - pow(t, 1.4)) * _rng.randf_range(0.65, 1.2)
		for v: Vector3 in [p - edge, p + edge, q - tip, q - tip, p + edge, q + tip]:
			surface.add_vertex(v)
		if steps == 8 and i == 4:
			var turn := _rng.randf_range(0.55, 1.15) * (-1.0 if _rng.randf() < 0.5 else 1.0)
			var fork := ray.rotated(Vector3.UP, turn)
			_split(surface, center, q, fork, length * 0.38, 4)
		p = q
		edge = tip
