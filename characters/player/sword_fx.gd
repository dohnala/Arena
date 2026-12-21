class_name SwordFx
extends Node3D
## Silver and enchanted swings join the posed blade to a smooth baked tail.
## Only the leading section follows the hand so jitter never enters the history.
## Enchanted blades carry a narrow noise-driven aura even between attacks. The legacy flame
## ribbon keeps its own texture mapping and taper.
## PlayerModel turns it on (set_active()) during each attack's hit windows
## (AttackHits), so it shows exactly when the sword deals damage.
##
## The trail is a ribbon in world space: every frame the blade's hilt end and
## tip are recorded, and the strip between the records (smoothed, so fast
## spins stay round) is drawn with sword_trail.gdshader and fades out after
## trail_lifetime. The flame texture is never stretched: it's laid along the
## trail by distance at its own proportions, so it covers only the newest
## stretch behind the blade (as long as the flame is at the trail's width),
## and a shorter trail (a quick stroke) shows the whole flame scaled down. Purely visual: nothing here is simulated or synced; every
## machine draws it from the animation it plays. Off on the headless server.

const TRAIL_SHADER := preload("res://assets/shaders/sword_trail.gdshader")
const ARC_SHADER := preload("res://assets/shaders/sword_air.gdshader")
const BLADE_TIP := 1.14 # m from grip, before the flame extension
var _crescent := false
var _head_shift := Vector3.ZERO
var _head_stretch := Vector3.ZERO
var _flame: ShaderMaterial
var _arc_material: ShaderMaterial
var _aura: MeshInstance3D
const TRAIL_TEXTURE := preload("res://assets/vfx/sword_trail.png")
## Second pass: a dark border around the flame (the texture's alpha).
const BORDER_SHADER := preload("res://assets/shaders/sword_trail_border.gdshader")
## Part of the texture's length the flame is drawn from (the shaders' head
## minus tail).
const TEXTURE_SPAN := 0.98

## The sword (its origin is the grip, +Y runs to the tip, in metres).
@export var sword_path: NodePath
## Part of the blade the trail covers: distance (m) from the grip to its hilt
## end, and to its outer end (past the tip at 1.14, so the flame flares out
## beyond the blade).
@export var blade_start := 0.15
@export var blade_end := 1.5

@export_group("Trail")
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
## With face_camera: where the trail turns tighter than it is wide, pull its
## inner edge in so it doesn't fold over itself (see _section()).
@export var limit_folds := true
## How long the flame is drawn, as a part of its own proportions (1: as in
## the texture; above 1 it's stretched longer along the trail).
@export_range(0.5, 2.0) var flame_length := 1.0

## Where the trail's edges are now, instead of the blade's (inner, outer;
## world space), e.g. along a clean arc of the swing (see SwordArcs): set by
## PlayerModel. While it returns them, they're recorded each frame (after
## the owner's _process); while it returns none, the blade is.
var edges := Callable()

## One record per frame: [hilt end, tip, time (s)].
var _records: Array = []
var _active := false
var _time := 0.0
var _sword: Node3D
## The skeleton the sword hangs from (records are taken when it's posed).
var _skeleton: Skeleton3D
var _mesh := ImmediateMesh.new()
var _trail: MeshInstance3D
## The border pass's material.
var _border: ShaderMaterial
## Camera position while the trail is rebuilt (face_camera).
var _eye := Vector3.ZERO
var _has_eye := false
## Last cross-section's side (face_camera), so the ribbon doesn't twist.
var _last_side := Vector3.ZERO


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_sword = get_node_or_null(sword_path)
	RenderingServer.frame_pre_draw.connect(_fit_blade)
	# The blade is recorded once its skeleton has been posed for this frame:
	# read earlier (in _process), it would be a frame behind, which at the
	# speed of a slam leaves the trail's front a metre short of the blade.
	_skeleton = _skeleton_of(_sword)
	if _skeleton:
		_skeleton.skeleton_updated.connect(_on_skeleton_updated)
	_trail = MeshInstance3D.new()
	_trail.top_level = true  # World space: the trail stays where the blade was.
	_trail.mesh = _mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.extra_cull_margin = 16384.0  # Rebuilt every frame; never cull it.
	var material := ShaderMaterial.new()
	material.shader = TRAIL_SHADER
	material.set_shader_parameter(&"trail_texture", TRAIL_TEXTURE)
	material.set_shader_parameter(&"intensity", trail_intensity)
	_border = ShaderMaterial.new()
	var border := _border
	border.shader = BORDER_SHADER
	border.set_shader_parameter(&"trail_texture", TRAIL_TEXTURE)
	material.next_pass = border
	_trail.material_override = material
	_flame = material
	add_child(_trail)


func configure_arc(enabled: bool, tint: Color, silver: bool) -> void:
	if not _trail:
		return
	_crescent = enabled
	if not _arc_material:
		_arc_material = ShaderMaterial.new()
		_arc_material.shader = ARC_SHADER
	_arc_material.set_shader_parameter(&"tint", tint)
	_arc_material.set_shader_parameter(&"silver", silver)
	_trail.material_override = _arc_material if enabled else _flame
	if enabled and _sword:
		if not _aura:
			_aura = MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(0.34, 1.24)
			_aura.mesh = quad
			_aura.position.y = 0.7
			_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_aura.material_override = ShaderMaterial.new()
			_aura.material_override.shader = ARC_SHADER
			_aura.material_override.set_shader_parameter(&"aura", true)
			_sword.add_child(_aura)
		_aura.material_override.set_shader_parameter(&"tint", tint)
		_aura.material_override.set_shader_parameter(&"silver", silver)
	if _aura:
		_aura.visible = enabled


## Starts (true) or stops (false) burning: the trail grows while active and
## burns away after.
func set_active(value: bool) -> void:
	if value == _active:
		return
	_active = value


func _process(delta: float) -> void:
	_time += delta
	if _skeleton == null or edges.is_valid():
		_update()


func _on_skeleton_updated() -> void:
	if not edges.is_valid():
		_update()


## Records the blade (while active), drops what has burnt out and rebuilds.
func _update() -> void:
	# (At most one record per frame, should the skeleton update twice.)
	if _active and _sword and (_records.is_empty() or _records[-1][2] < _time):
		var given: PackedVector3Array = edges.call() if edges.is_valid() else PackedVector3Array()
		if given.size() == 2:
			_records.append([given[0], given[1], _time])
		else:
			var grip := _sword.global_transform
			_records.append([grip * Vector3(0, blade_start, 0), grip * Vector3(0, blade_end, 0), _time])
	while not _records.is_empty() and _time - _records[0][2] > trail_lifetime:
		_records.pop_front()
	if not _crescent or not _active or not _sword:
		_rebuild()


func _fit_blade() -> void:
	# Both the animation and bone attachment must have finished for this frame.
	if _crescent and _active and _sword and not get_tree().paused:
		_rebuild()


## Rebuilds the ribbon from the records, oldest to newest (turned to the
## camera with face_camera).
func _rebuild() -> void:
	_mesh.clear_surfaces()
	if _records.size() < 2:
		return
	var camera := get_viewport().get_camera_3d()
	# Keep the long, ragged edge on the baked tip even for reversed swings.
	_has_eye = not _crescent and face_camera and camera != null
	if _has_eye:
		_eye = camera.global_position
	_last_side = Vector3.ZERO
	var sections: Array = []
	var count := _records.size()
	for i in count - 1:
		var steps := smoothing + 1
		for s in steps:
			sections.append(_section(i, float(s) / steps))
	sections.append(_section(count - 2, 1.0))
	if _crescent and _active and _sword:
		var grip := _sword.global_transform
		var hilt := grip * (Vector3.UP * blade_start)
		var tip := grip * (Vector3.UP * BLADE_TIP)
		var head: Dictionary = sections[-1]
		_head_shift = (tip + hilt) * 0.5 - head.middle
		_head_stretch = (tip - hilt) * 0.5 - head.to_tip
	if _crescent:
		# Keep the last correction through fade-out instead of snapping back.
		var newest: float = sections[-1].fresh
		for section: Dictionary in sections:
			var weight := smoothstep(newest - 0.5, newest, section.fresh)
			section.middle += _head_shift * weight
			section.to_tip += _head_stretch * weight
	# The flame along the trail, by distance back from the front (the blade):
	# at its own proportions it's `full` long; a shorter trail shows all of it
	# scaled down (narrower too), a longer one only its newest `full` metres.
	var n := sections.size()
	var back := PackedFloat32Array()
	back.resize(n)
	for k in range(n - 2, -1, -1):
		back[k] = back[k + 1] + sections[k].middle.distance_to(sections[k + 1].middle)
	var aspect := float(TRAIL_TEXTURE.get_width()) / TRAIL_TEXTURE.get_height() * TEXTURE_SPAN
	var full: float = sections[n - 1].half * 2.0 * aspect * flame_length
	if _crescent:
		full = sections[n - 1].half * 7.0
	var shown := minf(back[0], full)
	if shown <= 0.0:
		return
	var first := 0  # The oldest section drawn (the one just past the flame's tail).
	while first < n - 2 and back[first + 1] >= shown:
		first += 1
	var widths := PackedFloat32Array()
	widths.resize(n)
	var tip_pulls := []
	var hilt_pulls := []
	for k in n:
		var x: Dictionary = sections[k]
		x.u = clampf(1.0 - back[k] / shown, 0.0, 1.0)
		# Scaled down with a short flame, and narrowing to a point at the sword.
		var width := shown / full
		if _crescent:
			width = 1.0
		elif taper > 0.0:
			width *= sqrt(clampf((1.0 - x.u) / taper, 0.0, 1.0))
		widths[k] = width
		# Where a turn is tighter than the trail is wide, the inner edge is
		# pulled in (else it would fold back over itself).
		var half: float = maxf(x.half * width, 1e-4)
		tip_pulls.append(clampf(x.tip_reach / half, 0.0, 1.0))
		hilt_pulls.append(clampf(x.hilt_reach / half, 0.0, 1.0))
	# The pulls smoothed along the trail (the tightest nearby, then averaged)
	# so the edge doesn't jump.
	var reach := smoothing + 1
	var tip_pull := _smoothed(tip_pulls, reach)
	var hilt_pull := _smoothed(hilt_pulls, reach)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in range(first, n):
		var x: Dictionary = sections[k]
		# Everything fades as it ages.
		# Red: how fresh it is (for the border pass's fade).
		var color := Color(x.fresh, 1, 1, pow(x.fresh, 1.3))
		_mesh.surface_set_color(color)
		_mesh.surface_set_uv(Vector2(x.u, 0.0))
		_mesh.surface_add_vertex(x.middle + x.to_tip * widths[k] * tip_pull[k])
		_mesh.surface_set_color(color)
		_mesh.surface_set_uv(Vector2(x.u, 1.0))
		_mesh.surface_add_vertex(x.middle - x.to_tip * widths[k] * hilt_pull[k])
	_mesh.surface_end()


## The trail's cross-section at `t` (0..1) between records `i` and i + 1
## (Catmull-Rom through the neighbours): its middle, the offset to its tip
## edge at full width (the hilt edge is opposite) and its length (half), how
## far (m) each edge may reach before folding over a tight turn (tip_reach,
## hilt_reach) and how fresh it is.
func _section(i: int, t: float) -> Dictionary:
	var a: Array = _records[maxi(i - 1, 0)]
	var b: Array = _records[i]
	var c: Array = _records[i + 1]
	var d: Array = _records[mini(i + 2, _records.size() - 1)]
	var hilt := _spline(a[0], b[0], c[0], d[0], t)
	var tip := _spline(a[1], b[1], c[1], d[1], t)
	var middle := (hilt + tip) / 2.0
	var to_tip := tip - middle
	var half := to_tip.length()
	var tip_reach := INF
	var hilt_reach := INF
	if _has_eye:
		# Same middle and width, but turned across the path towards the
		# camera. The tip stays on the side the blade's tip was on at the
		# start, then on the previous section's side (no twists).
		var ahead := _spline(a[0] + a[1], b[0] + b[1], c[0] + c[1], d[0] + d[1], t + 0.02) / 2.0
		var behind := _spline(a[0] + a[1], b[0] + b[1], c[0] + c[1], d[0] + d[1], t - 0.02) / 2.0
		var side := (ahead - behind).cross(_eye - middle)
		if side.length_squared() > 1e-8:
			half = hilt.distance_to(tip) * trail_width / 2.0
			side = side.normalized() * half
			var keep := tip - hilt if _last_side == Vector3.ZERO else _last_side
			if side.dot(keep) < 0.0:
				side = -side
			_last_side = side
			to_tip = side
			# The edge on the inside of the turn reaches at most (almost)
			# to the turn's centre, as the camera sees it.
			if limit_folds:
				var limit := _turn_radius(behind, middle, ahead, middle - _eye) * 0.9
				if side.dot(ahead - 2.0 * middle + behind) > 0.0:
					tip_reach = limit
				else:
					hilt_reach = limit
	var time := lerpf(b[2], c[2], t)
	return {
		"middle": middle, "to_tip": to_tip, "half": half,
		"tip_reach": tip_reach, "hilt_reach": hilt_reach, "u": 0.0,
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


## The skeleton `node` hangs from (through bone attachments), if any.
static func _skeleton_of(node: Node) -> Skeleton3D:
	while node != null and not node is Skeleton3D:
		node = node.get_parent()
	return node as Skeleton3D
