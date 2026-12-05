extends SceneTree
## Bakes res://characters/player/sword_arcs.gd: the clean arc each attack's
## sword trail is drawn along (see SwordArcs).
##
## For every hit window of AttackHits (and the jump attack's downswing) it
## plays the clip on the player model and samples the trail's edges along the
## sword (SwordFx.blade_start / blade_end) in the model's own space. Then, for
## the window:
##   - the plane the swing lies in: level at the tip's average height, and
##     around the character, for the primary attacks (so every slash reads as the same even curve from
##     the camera), the plane closest to the tip's points for the jump's
##     overhead chop; and the circle in it closest to them; its radius is the outer
##     edge's average distance from the centre, the inner edge's likewise,
##   - the swing's angle around the centre over time, smoothed and never
##     turning back, so the trail's front keeps up with the blade.
## The jump attack's window runs from the tip's highest point (after
## JUMP_FROM) until it reaches the floor (within JUMP_FLOOR).
##
## Run from the project folder:
##   godot --headless --path . --script res://characters/animations/tools/bake_sword_arcs.gd
## Re-run it when the clips, their wind-ups or AttackHits change.

const MODEL := "res://characters/player/player_model.tscn"
const OUTPUT := "res://characters/player/sword_arcs.gd"
## The trail burns from a little before a hit window to a little after it
## (clip seconds), while the blade is already moving fast.
const LEAD := 0.05
const LAG := 0.02
## How far past the trail window (clip seconds) the angle is baked, so the
## window can be widened by hand in sword_arcs.gd.
const MARGIN := 0.1
## The jump attack's clip; its downswing starts after JUMP_FROM (clip seconds,
## while the blade is still being raised) and ends when the tip (TIP, m along
## the sword) is within JUMP_FLOOR (m) of the floor.
const JUMP_CLIP := &"attack_jump"
const JUMP_FROM := 0.6
const JUMP_FLOOR := 0.15
const TIP := 1.14

var _model: Node3D
var _player: AnimationPlayer
var _sword: Node3D
var _blade := Vector2(0.15, 1.5)
var _floor_y := 0.0
## [name (clip), from, to (clip s), sampling from, to]; the jump's window is
## found from its samples (from = to = -1).
var _jobs: Array = []
var _job := 0
var _time := 0.0
var _samples: Array = []
var _wait := 0
## The latest pose read: [inner edge, outer edge, tip].
var _pose: Array = []
var _arcs := {}
## Raw samples and fits, dumped as JSON to $ARC_DEBUG when set.
var _debug := []


func _initialize() -> void:
	_model = load(MODEL).instantiate()
	root.add_child(_model)
	var tree: AnimationTree = _model.get_node("AnimationTree")
	tree.active = false
	_player = AnimationPlayer.new()
	_model.add_child(_player)
	_player.root_node = NodePath("../Body")
	for library in tree.get_animation_library_list():
		_player.add_animation_library(library, tree.get_animation_library(library))
	_sword = _model.get_node("Body/Armature/GeneralSkeleton/RightHandSocket/Sword")
	var skeleton: Skeleton3D = _model.get_node("Body/Armature/GeneralSkeleton")
	# Read once the skeleton (and its modifiers, the hand grip) is posed.
	skeleton.skeleton_updated.connect(_read)
	var fx: SwordFx = _model.get_node("SwordFx")
	_blade = Vector2(fx.blade_start, fx.blade_end)
	_floor_y = (_model.get_node("Body") as Node3D).position.y
	for clip: StringName in AttackHits.HITS:
		for hit: Array in AttackHits.HITS[clip]:
			_jobs.append([clip, hit[0] - LEAD, hit[1] + LAG])
	_jobs.append([JUMP_CLIP, -1.0, -1.0])
	_start()


func _start() -> void:
	var job: Array = _jobs[_job]
	var length := _player.get_animation(_clip_path(job[0])).length
	if job[1] < 0.0:
		job.append(JUMP_FROM)
		job.append(length)
	else:
		job.append(maxf(job[1] - MARGIN, 0.0))
		job.append(minf(job[2] + MARGIN, length))
	_time = job[3]
	_samples = []
	_player.play(_clip_path(job[0]))
	_player.pause()
	_seek()


func _seek() -> void:
	_player.seek(_time, true)
	_wait = 2


func _read() -> void:
	var grip := _model.global_transform.affine_inverse() * _sword.global_transform
	_pose = [grip * Vector3(0, _blade.x, 0), grip * Vector3(0, _blade.y, 0), grip * Vector3(0, TIP, 0)]


func _process(_delta: float) -> bool:
	_wait -= 1
	if _wait > 0:
		return false
	var job: Array = _jobs[_job]
	_samples.append([_time] + _pose)
	_time += 1.0 / SwordArcs.FPS
	if _time <= job[4] + 1e-4:
		_seek()
		return false
	var clip: StringName = job[0]
	if not _arcs.has(clip):
		_arcs[clip] = []
	_arcs[clip].append(_fit(job))
	_job += 1
	if _job < _jobs.size():
		_start()
		return false
	_write()
	if OS.get_environment("ARC_DEBUG") != "":
		FileAccess.open(OS.get_environment("ARC_DEBUG"), FileAccess.WRITE).store_string(JSON.stringify(_debug))
	quit()
	return true


static func _clip_path(clip: StringName) -> String:
	return "sword/" + String(clip)


## The arc for one window (see SwordArcs.ARCS).
func _fit(job: Array) -> Dictionary:
	var from: float = job[1]
	var to: float = job[2]
	if from < 0.0:
		# The jump: from the tip's peak until it reaches the floor.
		var best := -INF
		for s: Array in _samples:
			if s[3].y > best:
				best = s[3].y
				from = s[0]
		to = _samples[_samples.size() - 1][0]
		for s: Array in _samples:
			if s[0] > from and s[3].y - _floor_y <= JUMP_FLOOR:
				to = s[0]
				break
	var points: Array[Vector3] = []
	for s: Array in _samples:
		if s[0] >= from - 1e-4 and s[0] <= to + 1e-4:
			points.append(s[2])
	# The plane: through the points' middle, across their two widest spreads.
	var middle := Vector3.ZERO
	for p in points:
		middle += p
	middle /= points.size()
	var spread := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	for p in points:
		var d := p - middle
		for i in 3:
			for j in 3:
				spread[i][j] += d[i] * d[j]
	var axes := _axes(spread)
	var u: Vector3 = axes[0]
	var v: Vector3 = axes[2].cross(u).normalized()
	if job[0] != JUMP_CLIP:
		# Level swings: a flat circle around the character at the tip's
		# average height reads as the same even curve from the camera for
		# every slash.
		u = Vector3.RIGHT
		v = Vector3.BACK
	# The circle in it (least squares: x² + y² + a x + b y + c = 0).
	var m := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	var rhs := [0.0, 0.0, 0.0]
	for p in points:
		var x := (p - middle).dot(u)
		var y := (p - middle).dot(v)
		var row := [x, y, 1.0]
		for i in 3:
			rhs[i] -= row[i] * (x * x + y * y)
			for j in 3:
				m[i][j] += row[i] * row[j]
	var abc := _solve(m, rhs)
	var centre: Vector3 = middle - u * abc[0] / 2.0 - v * abc[1] / 2.0
	if job[0] != JUMP_CLIP:
		# Around the character itself: steep swings flatten to almost a line,
		# whose own circle would be huge and far off.
		centre = Vector3(0.0, middle.y, 0.0)
	# Radii (average over the window) and the angle over the whole sampling.
	var outer := 0.0
	var inner := 0.0
	for s: Array in _samples:
		if s[0] >= from - 1e-4 and s[0] <= to + 1e-4:
			outer += _flat(s[2] - centre, u, v).length()
			inner += _flat(s[1] - centre, u, v).length()
	outer /= points.size()
	inner /= points.size()
	var angles := PackedFloat32Array()
	var previous := 0.0
	for s: Array in _samples:
		var d := _flat(s[2] - centre, u, v)
		var angle := atan2(d.y, d.x)
		if not angles.is_empty():
			angle = previous + wrapf(angle - previous, -PI, PI)
		previous = angle
		angles.append(angle)
	# Smoothed, then never turning back against the swing's direction.
	angles = _smoothed(angles, 3)
	var first := int(round((from - job[3]) * SwordArcs.FPS))
	var last := int(round((to - job[3]) * SwordArcs.FPS))
	var way := signf(angles[clampi(last, 0, angles.size() - 1)] - angles[clampi(first, 0, angles.size() - 1)])
	for i in range(1, angles.size()):
		if (angles[i] - angles[i - 1]) * way < 0.0:
			angles[i] = angles[i - 1]
	if OS.get_environment("ARC_DEBUG") != "":
		var raw := []
		for s: Array in _samples:
			raw.append([s[0], [s[1].x, s[1].y, s[1].z], [s[2].x, s[2].y, s[2].z]])
		_debug.append({"clip": String(job[0]), "from": from, "to": to, "start": job[3], "centre": [centre.x, centre.y, centre.z], "u": [u.x, u.y, u.z], "v": [v.x, v.y, v.z], "inner": inner, "outer": outer, "angles": Array(angles), "samples": raw})
	print("%-20s %.2f-%.2f s  sweep %3d deg  radius %.2f / %.2f m" % [job[0], from, to, int(rad_to_deg(absf(angles[clampi(last, 0, angles.size() - 1)] - angles[clampi(first, 0, angles.size() - 1)]))), inner, outer])
	return {"from": from, "to": to, "start": job[3], "centre": centre, "u": u, "v": v, "inner": inner, "outer": outer, "angles": angles}


static func _flat(d: Vector3, u: Vector3, v: Vector3) -> Vector2:
	return Vector2(d.dot(u), d.dot(v))


static func _smoothed(values: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in values.size():
		var sum := 0.0
		var count := 0
		for k in range(maxi(i - reach, 0), mini(i + reach, values.size() - 1) + 1):
			sum += values[k]
			count += 1
		out.append(sum / count)
	return out


## Writes the arcs as sword_arcs.gd.
func _write() -> void:
	var text := FileAccess.get_file_as_string(OUTPUT)
	var begin := text.find("const ARCS := {")
	var end := text.find("\n}\n", begin) + 3
	var body := "const ARCS := {\n"
	for clip: StringName in _arcs:
		body += "\t&\"%s\": [\n" % clip
		for arc: Dictionary in _arcs[clip]:
			var angles := PackedStringArray()
			for a in arc.angles:
				angles.append("%.3f" % a)
			body += "\t\t{\"from\": %.3f, \"to\": %.3f, \"start\": %.3f,\n" % [arc.from, arc.to, arc.start]
			body += "\t\t\t\"centre\": %s, \"u\": %s, \"v\": %s,\n" % [_vec(arc.centre), _vec(arc.u), _vec(arc.v)]
			body += "\t\t\t\"inner\": %.3f, \"outer\": %.3f,\n" % [arc.inner, arc.outer]
			body += "\t\t\t\"angles\": [%s]},\n" % ", ".join(angles)
		body += "\t],\n"
	body += "}\n"
	text = text.substr(0, begin) + body + text.substr(end)
	var file := FileAccess.open(OUTPUT, FileAccess.WRITE)
	file.store_string(text)
	print("wrote ", OUTPUT)


static func _vec(v: Vector3) -> String:
	return "Vector3(%.3f, %.3f, %.3f)" % [v.x, v.y, v.z]


## Solves the 3x3 system m x = r.
static func _solve(m: Array, r: Array) -> Array:
	var a := []
	for i in 3:
		a.append(m[i].duplicate() + [r[i]])
	for i in 3:
		var pivot := i
		for k in range(i + 1, 3):
			if absf(a[k][i]) > absf(a[pivot][i]):
				pivot = k
		var swap = a[i]
		a[i] = a[pivot]
		a[pivot] = swap
		for k in range(i + 1, 3):
			var f: float = a[k][i] / a[i][i]
			for j in range(i, 4):
				a[k][j] -= f * a[i][j]
	var x := [0.0, 0.0, 0.0]
	for i in range(2, -1, -1):
		var s: float = a[i][3]
		for j in range(i + 1, 3):
			s -= a[i][j] * x[j]
		x[i] = s / a[i][i]
	return x


## The axes of a symmetric 3x3 matrix (its eigenvectors), widest first
## (Jacobi rotations).
static func _axes(matrix: Array) -> Array:
	var a := [matrix[0].duplicate(), matrix[1].duplicate(), matrix[2].duplicate()]
	var e := [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
	for sweep in 50:
		for p in 3:
			for q in range(p + 1, 3):
				if absf(a[p][q]) < 1e-12:
					continue
				var theta: float = (a[q][q] - a[p][p]) / (2.0 * a[p][q])
				var t: float = 1.0 if theta == 0.0 else signf(theta) / (absf(theta) + sqrt(theta * theta + 1.0))
				var c := 1.0 / sqrt(t * t + 1.0)
				var s := t * c
				for k in 3:
					var kp: float = a[k][p]
					var kq: float = a[k][q]
					a[k][p] = c * kp - s * kq
					a[k][q] = s * kp + c * kq
				for k in 3:
					var pk: float = a[p][k]
					var qk: float = a[q][k]
					a[p][k] = c * pk - s * qk
					a[q][k] = s * pk + c * qk
				for k in 3:
					var kp: float = e[k][p]
					var kq: float = e[k][q]
					e[k][p] = c * kp - s * kq
					e[k][q] = s * kp + c * kq
	var order := [0, 1, 2]
	order.sort_custom(func(i: int, j: int) -> bool: return a[i][i] > a[j][j])
	var out := []
	for i: int in order:
		out.append(Vector3(e[0][i], e[1][i], e[2][i]).normalized())
	return out
