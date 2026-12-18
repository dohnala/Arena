class_name MoltenImpact
extends MultiMeshInstance3D
## One world-space hit. Reuse the Warrior's sparks at a smaller scale and
## fling angular chips along the sword sweep. They tumble, bounce once on
## the temple floor and shrink away. No physics bodies or gameplay RNG.
## Landings scatter cold chips in the dark plum tones of the Ravager's armour.

const LIFETIME := 1.05
const GRAVITY := 19.0
static var _stone: ArrayMesh
static var _spark_mesh: QuadMesh

var _velocities := PackedVector3Array()
var _spin := PackedVector3Array()
var _poses: Array[Transform3D] = []
var _age := 0.0
var _floor_y := 0.0
var _rng := RandomNumberGenerator.new()


func launch(point: Vector3, direction: Vector3, floor_y: float, heavy: bool, sparks: int, chips: int) -> void:
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	_place(point)
	_floor_y = floor_y - point.y + 0.045
	var share := 1.0 if heavy else 0.55
	if sparks > 0:
		_sparks(ceili(sparks * share), heavy)
	if chips == 0:
		set_process(false)
		get_tree().create_timer(LIFETIME).timeout.connect(queue_free)
		return
	_scatter(direction, ceili(chips * share), heavy, false)


func _place(point: Vector3) -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D(Basis.IDENTITY, point)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func scatter_floor(point: Vector3, count: int) -> void:
	_place(point)
	_floor_y = 0.06
	var rock := ShaderMaterial.new()
	rock.shader = preload("res://assets/shaders/molten_chip.gdshader")
	rock.set_shader_parameter(&"cold", true)
	material_override = rock
	_scatter(Vector3.FORWARD, count, false, true)


func _scatter(direction: Vector3, count: int, heavy: bool, radial: bool) -> void:
	if _stone == null:
		_stone = _make_stone()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _stone
	multimesh.instance_count = count
	var angle := PI if radial else 1.6
	for i in multimesh.instance_count:
		# Distribute chips across the fan even on hits with very few chips.
		var fraction := (i + _rng.randf()) / multimesh.instance_count
		var ray := direction.normalized().rotated(Vector3.UP, lerpf(-angle, angle, fraction))
		var speed := _rng.randf_range(3.0, 5.8) * (1.25 if heavy else 1.0)
		if radial:
			speed *= 0.72
		_velocities.append(ray * speed + Vector3.UP * _rng.randf_range(2.4, 6.2))
		_spin.append(Vector3(_rng.randf_range(-1, 1), 0.6, _rng.randf_range(-1, 1)).normalized())
		var size := _rng.randf_range(0.075, 0.135)
		if radial:
			size *= 1.35
		var basis := Basis(_spin[i], _rng.randf_range(0, TAU)).scaled(Vector3.ONE * size)
		var origin := ray * _rng.randf_range(0.55, 1.1) + Vector3.UP * 0.08 if radial else ray * 0.06
		_poses.append(Transform3D(basis, origin))
		multimesh.set_instance_transform(i, _poses[i])


func _sparks(count: int, heavy: bool) -> void:
	var spray := ImpactSparks.new()
	spray.spark_count = count
	spray.spark_size = Vector2(0.085, 0.42)
	spray.spark_lifetime = 0.43
	add_child(spray)
	if _spark_mesh == null:
		_spark_mesh = spray.draw_pass_1
	spray.draw_pass_1 = _spark_mesh
	var motion := spray.process_material as ShaderMaterial
	motion.set_shader_parameter(&"speed_min", 6.0)
	motion.set_shader_parameter(&"speed_max", 15.0 if heavy else 12.0)
	motion.set_shader_parameter(&"elevation", 25.0)
	motion.set_shader_parameter(&"elevation_jitter", 45.0)
	motion.set_shader_parameter(&"gravity", 13.0)
	spray.burst(global_position)


func _process(delta: float) -> void:
	var previous := _age
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	var shrink := minf(1.0, (LIFETIME - _age) / 0.32) / minf(1.0, (LIFETIME - previous) / 0.32)
	for i in _velocities.size():
		var pose := _poses[i]
		var v := _velocities[i]
		if not v.is_zero_approx():
			v.y -= GRAVITY * delta
			pose.origin += v * delta
			pose.basis = pose.basis.rotated(_spin[i], delta * (12.0 + i))
			if pose.origin.y < _floor_y:
				pose.origin.y = _floor_y
				v = v.bounce(Vector3.UP) * 0.36 if v.y < -5.0 else Vector3.ZERO
			_velocities[i] = v
		pose.basis = pose.basis.scaled(Vector3.ONE * shrink)
		_poses[i] = pose
		multimesh.set_instance_transform(i, pose)


## Flat facets with a freshly exposed hot tip (red vertex channel).
static func _make_stone() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := [Vector3(-1, 0, 0), Vector3(0, 0.2, 0.65), Vector3(0.8, 0, 0), Vector3(0, -0.2, -0.8)]
	for i in 4:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % 4]
		surface.set_color(Color.RED)
		surface.add_vertex(Vector3(0.32, 1.35, 0.18))
		surface.set_color(Color.BLACK)
		for vertex: Vector3 in [b, a, a, b, Vector3(-0.25, -0.85, 0)]:
			surface.add_vertex(vertex)
	surface.generate_normals()
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/molten_chip.gdshader")
	surface.set_material(material)
	return surface.commit()
