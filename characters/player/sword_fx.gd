class_name SwordFx
extends Node3D
## Fire effect of the sword swings: a flaming trail left behind by the blade.
## PlayerModel turns it on (set_active()) during each attack's hit windows
## (AttackHits), so it shows exactly when the sword deals damage.
##
## The trail is a ribbon in world space: every frame the blade's hilt end and
## tip are recorded, and the strip between the records (smoothed, so fast
## spins stay round) is drawn with sword_trail.gdshader and fades out after
## trail_lifetime. Purely visual: nothing here is simulated or synced; every
## machine draws it from the animation it plays. Off on the headless server.
##
## Also draws other trails: give it another node to follow (its +Y line from
## blade_start to blade_end is recorded like the blade) and another texture
## and shader, e.g. the charge's dust trail behind the feet.

const TRAIL_SHADER := preload("res://assets/shaders/sword_trail.gdshader")
const TRAIL_TEXTURE := preload("res://assets/vfx/sword_trail.png")
## Second pass: a dark border around the flame (the texture's alpha).
const BORDER_SHADER := preload("res://assets/shaders/sword_trail_border.gdshader")

## The sword (its origin is the grip, +Y runs to the tip, in metres).
@export var sword_path: NodePath
## Part of the blade the trail covers: distance (m) from the grip to its hilt
## end, and to its outer end (past the tip at 1.14, so the flame flares out
## beyond the blade).
@export var blade_start := 0.15
@export var blade_end := 1.5

@export_group("Trail")
## The trail's texture and shader; empty: the sword's flame. The flame's dark
## border pass (sword_trail_border.gdshader) is added with dark_border.
@export var texture: Texture2D
@export var shader: Shader
@export var dark_border := true
## How long (s) a piece of the trail burns before it's gone.
@export var trail_lifetime := 0.24
## Brightness; above 1 the core blooms with the level's glow.
@export_range(0.0, 6.0) var trail_intensity := 1.8
## Extra points drawn between two frames' records (smooths fast swings).
@export_range(0, 8) var smoothing := 4
## Turns the trail to face the camera: it follows the path of the blade's
## middle and spreads the blade's length across it towards the camera, like a
## brush stroke on the screen (seen from any side). Off: the trail is the
## surface the blade sweeps through, so swings seen edge-on look thin.
@export var face_camera := true
## With face_camera: the trail's width, as a part of the blade it covers
## (blade_start to blade_end).
@export_range(0.1, 1.5) var trail_width := 0.9
## How far back along the trail (0..1) it widens from nothing at the sword
## to its full width.
@export_range(0.0, 1.0) var taper := 0.35

## One record per frame: [hilt end, tip, time (s)].
var _records: Array = []
var _active := false
var _time := 0.0
var _sword: Node3D
var _mesh := ImmediateMesh.new()
var _trail: MeshInstance3D
## The border pass's material (front_age is set on it every frame), if any.
var _border: ShaderMaterial
## Camera position while the trail is rebuilt (face_camera).
var _eye := Vector3.ZERO
var _has_eye := false
## Last cross-section's side (face_camera), so the ribbon doesn't twist.
var _last_side := Vector3.ZERO
## Time of the newest record (the trail's front) while it is rebuilt.
var _front_time := 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_sword = get_node_or_null(sword_path)
	_trail = MeshInstance3D.new()
	_trail.top_level = true  # World space: the trail stays where the blade was.
	_trail.mesh = _mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.extra_cull_margin = 16384.0  # Rebuilt every frame; never cull it.
	var trail_texture: Texture2D = texture if texture else TRAIL_TEXTURE
	var material := ShaderMaterial.new()
	material.shader = shader if shader else TRAIL_SHADER
	material.set_shader_parameter(&"trail_texture", trail_texture)
	material.set_shader_parameter(&"intensity", trail_intensity)
	if dark_border:
		_border = ShaderMaterial.new()
		_border.shader = BORDER_SHADER
		_border.set_shader_parameter(&"trail_texture", trail_texture)
		material.next_pass = _border
	_trail.material_override = material
	add_child(_trail)


## Starts (true) or stops (false) burning: the trail grows while active and
## burns away after.
func set_active(value: bool) -> void:
	if value == _active:
		return
	_active = value


func _process(delta: float) -> void:
	_time += delta
	if _active and _sword:
		var grip := _sword.global_transform
		_records.append([grip * Vector3(0, blade_start, 0), grip * Vector3(0, blade_end, 0), _time])
	while not _records.is_empty() and _time - _records[0][2] > trail_lifetime:
		_records.pop_front()
	_rebuild()


## Rebuilds the ribbon from the records, oldest to newest (turned to the
## camera with face_camera).
func _rebuild() -> void:
	_mesh.clear_surfaces()
	if _records.size() < 2:
		return
	var camera := get_viewport().get_camera_3d()
	_has_eye = face_camera and camera != null
	if _has_eye:
		_eye = camera.global_position
	_last_side = Vector3.ZERO
	_front_time = _records[_records.size() - 1][2]
	# How long ago the front stopped growing, as a part of the lifetime: the
	# border pass works out each point's freshness as UV.x minus this.
	if _border:
		_border.set_shader_parameter(&"front_age", (_time - _front_time) / trail_lifetime)
	var sections: Array = []
	var count := _records.size()
	for i in count - 1:
		var steps := smoothing + 1
		for s in steps:
			sections.append(_section(i, float(s) / steps))
	sections.append(_section(count - 2, 1.0))
	# Where a turn is tighter than the trail is wide, the inner edge is pulled
	# in (else it would fold back over itself). Smoothed along the trail
	# (the tightest pull nearby, then averaged) so the edge doesn't jump.
	var reach := smoothing + 1
	var tip_pull := _smoothed(sections.map(func(x: Dictionary) -> float: return x.tip_pull), reach)
	var hilt_pull := _smoothed(sections.map(func(x: Dictionary) -> float: return x.hilt_pull), reach)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in sections.size():
		var x: Dictionary = sections[k]
		# Everything fades as it ages.
		var color := Color(1, 1, 1, pow(x.fresh, 1.3))
		_mesh.surface_set_color(color)
		_mesh.surface_set_uv(Vector2(x.u, 0.0))
		_mesh.surface_add_vertex(x.middle + x.to_tip * tip_pull[k])
		_mesh.surface_set_color(color)
		_mesh.surface_set_uv(Vector2(x.u, 1.0))
		_mesh.surface_add_vertex(x.middle + x.to_hilt * hilt_pull[k])
	_mesh.surface_end()


## The trail's cross-section at `t` (0..1) between records `i` and i + 1
## (Catmull-Rom through the neighbours): its middle, the offsets to its tip
## and hilt edges, how far each edge may reach before folding over a tight
## turn (tip_pull, hilt_pull: 0..1 of its offset), its place along the flame
## texture (u) and how fresh it is.
func _section(i: int, t: float) -> Dictionary:
	var a: Array = _records[maxi(i - 1, 0)]
	var b: Array = _records[i]
	var c: Array = _records[i + 1]
	var d: Array = _records[mini(i + 2, _records.size() - 1)]
	var hilt := _spline(a[0], b[0], c[0], d[0], t)
	var tip := _spline(a[1], b[1], c[1], d[1], t)
	var middle := (hilt + tip) / 2.0
	var to_tip := tip - middle
	var tip_pull := 1.0
	var hilt_pull := 1.0
	if _has_eye:
		# Same middle and width, but turned across the path towards the
		# camera. The tip stays on the side the blade's tip was on at the
		# start, then on the previous section's side (no twists).
		var ahead := _spline(a[0] + a[1], b[0] + b[1], c[0] + c[1], d[0] + d[1], t + 0.02) / 2.0
		var behind := _spline(a[0] + a[1], b[0] + b[1], c[0] + c[1], d[0] + d[1], t - 0.02) / 2.0
		var side := (ahead - behind).cross(_eye - middle)
		if side.length_squared() > 1e-8:
			var half := hilt.distance_to(tip) * trail_width / 2.0
			side = side.normalized() * half
			var keep := tip - hilt if _last_side == Vector3.ZERO else _last_side
			if side.dot(keep) < 0.0:
				side = -side
			_last_side = side
			to_tip = side
			# The edge on the inside of the turn reaches at most (almost)
			# to the turn's centre, as the camera sees it.
			var limit := clampf(_turn_radius(behind, middle, ahead, middle - _eye) * 0.9 / half, 0.0, 1.0)
			if side.dot(ahead - 2.0 * middle + behind) > 0.0:
				tip_pull = limit
			else:
				hilt_pull = limit
	var time := lerpf(b[2], c[2], t)
	# Along the flame texture: measured from the trail's front, so the front
	# keeps the flame's pointed head even after the swing stops adding to it.
	var u := clampf(1.0 - (_front_time - time) / trail_lifetime, 0.0, 1.0)
	# Narrow to a point at the sword, widening along the trail.
	if taper > 0.0:
		to_tip *= sqrt(clampf((1.0 - u) / taper, 0.0, 1.0))
	return {
		"middle": middle, "to_tip": to_tip, "to_hilt": -to_tip,
		"tip_pull": tip_pull, "hilt_pull": hilt_pull, "u": u,
		"fresh": clampf(1.0 - (_time - time) / trail_lifetime, 0.0, 1.0),
	}


## `values` eased along the trail: each the lowest within `reach` either
## side, then averaged over the same reach.
static func _smoothed(values: Array, reach: int) -> PackedFloat32Array:
	var n := values.size()
	var lowest := PackedFloat32Array()
	lowest.resize(n)
	for k in n:
		var low: float = values[k]
		for m in range(maxi(k - reach, 0), mini(k + reach + 1, n)):
			low = minf(low, values[m])
		lowest[k] = low
	var out := PackedFloat32Array()
	out.resize(n)
	for k in n:
		var sum := 0.0
		var from := maxi(k - reach, 0)
		var to := mini(k + reach + 1, n)
		for m in range(from, to):
			sum += lowest[m]
		out[k] = sum / (to - from)
	return out


## Radius of the path through `p0`, `p1`, `p2` (evenly spaced) as seen
## along `view`: the path flattened onto the screen plane.
static func _turn_radius(p0: Vector3, p1: Vector3, p2: Vector3, view: Vector3) -> float:
	var n := view.normalized()
	var v := p2 - p0
	var bend := p2 - 2.0 * p1 + p0
	v -= n * n.dot(v)
	bend -= n * n.dot(bend)
	var cross := v.cross(bend).length()
	if cross < 1e-12:
		return INF
	# |v|^3 / |v x a| with v = (p2 - p0) / 2h and a = bend / h^2.
	return pow(v.length(), 3.0) / (4.0 * cross)


static func _spline(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	return p1.cubic_interpolate(p2, p0, p3, t)
