extends Node2D
## Local outgoing damage in viewport pixels. Project the bar's position at
## contact afresh each frame so camera motion works even after an enemy dies.
## Short upward arcs keep numbers near the bar. Reuse entries for area attacks.
## Older hits keep their place. Reserve space for the pop and horizontal drift.
## A smaller light-blue line above damage announces a shared stagger opening.

const FONT := preload("res://assets/fonts/AlegreyaSansSC-ExtraBold.ttf")
const MAX_HITS := 32

## Font sizes at the reference resolution of 1920 × 1080.
@export_range(16, 80, 1, "suffix:px") var slash_size := 36
@export_range(16, 80, 1, "suffix:px") var heavy_size := 44
@export_range(16, 80, 1, "suffix:px") var slam_size := 48
## Total time including the initial pop and fade.
@export_range(0.25, 1.5, 0.01, "suffix:s") var slash_duration := 0.58
@export_range(0.25, 1.5, 0.01, "suffix:s") var heavy_duration := 0.70
## Distance above the spawn point at the end of the fade.
@export_range(0, 150, 1, "suffix:px") var slash_rise := 27
@export_range(0, 150, 1, "suffix:px") var heavy_rise := 30
## Maximum size relative to the resting size.
@export_range(1.0, 1.6, 0.05) var peak_scale := 1.25
@export var ink := Color("#fff6df")
@export var outline := Color("#1b1017")
## Shared opening for the whole party. Keep the label smaller than a hit.
@export_range(16, 48, 1, "suffix:px") var stagger_size := 24
@export_range(0.25, 1.5, 0.05, "suffix:s") var stagger_duration := 1.1
@export var stagger_ink := Color("#8addff")

class Hit:
	var stagger_target: EnemyBody
	var text: String
	var anchor: Vector3
	var side: float
	var size: int
	var duration: float
	var rise: float
	var age: float
	var width: float
	var offset: Vector2

var _hits: Array[Hit] = []
var _next := 0
var _occupied: Array[Rect2] = []


func _ready() -> void:
	add_to_group(&"combat_text")
	set_process(false)


func _entry(anchor: Vector3, target: EnemyBody = null) -> Hit:
	if _next == _hits.size():
		_hits.append(Hit.new())
	var hit := _hits[_next]
	_next = (_next + 1) % MAX_HITS
	hit.stagger_target = target
	hit.anchor = anchor
	hit.offset = Vector2.ZERO
	hit.age = 0.0
	set_process(true)
	queue_redraw()
	return hit


func show_stagger(target: EnemyBody) -> void:
	var hit := _entry(target.get_node("HealthBar").global_position, target)
	hit.text = "Staggered"
	hit.side = 0.0
	hit.size = stagger_size
	hit.duration = stagger_duration
	hit.rise = 12.0
	hit.width = FONT.get_string_size(hit.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hit.size).x


func show_hit(amount: int, anchor: Vector3, kind: Player.Impact, drift: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(anchor):
		return
	var hit := _entry(anchor)
	var slash := kind == Player.Impact.SLASH
	hit.text = str(amount)
	hit.side = drift.x if slash else drift.dot(camera.global_basis.x)
	hit.size = slash_size if slash else heavy_size
	if kind == Player.Impact.SLAM:
		hit.size = slam_size
	hit.duration = slash_duration if slash else heavy_duration
	hit.rise = slash_rise if slash else heavy_rise
	hit.width = FONT.get_string_size(hit.text, HORIZONTAL_ALIGNMENT_LEFT, -1, hit.size).x


func _process(delta: float) -> void:
	var active := false
	for hit in _hits:
		if hit.age < hit.duration:
			if hit.stagger_target != null and (not is_instance_valid(hit.stagger_target) \
					or hit.stagger_target.is_dead or hit.stagger_target.poise > 0.0):
				hit.age = hit.duration
				continue
			hit.age += delta
			active = true
	set_process(active)
	queue_redraw()


## Prefer nearby columns, then stack rows above (below at the top edge).
## Keep the previous offset when a neighbour expires to avoid snapping back.
func _place(hit: Hit, origin: Vector2, screen: Vector2) -> Vector2:
	var half := Vector2(hit.width, hit.size) * (peak_scale * 0.5) + Vector2.ONE * 6.0
	half.x += absf(hit.side) * 6.5
	var preferred := (origin + hit.offset).clamp(half, screen - half)
	var box := Rect2(preferred - half, half * 2.0)
	if _free(box):
		_occupied.append(box)
		return preferred
	var step := box.size + Vector2.ONE * 4.0
	var vertical := -1.0 if origin.y > screen.y * 0.5 else 1.0
	var start := origin.clamp(half, screen - half)
	for row in 12:
		for column in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5]:
			var candidate := start + Vector2(column, row * vertical) * step
			candidate = candidate.clamp(half, screen - half)
			box.position = candidate - half
			if _free(box):
				hit.offset = candidate - origin
				_occupied.append(box)
				return candidate
	_occupied.append(Rect2(preferred - half, half * 2.0))
	return preferred


func _free(box: Rect2) -> bool:
	for other in _occupied:
		if box.intersects(other):
			return false
	return true


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var screen := get_viewport_rect()
	_occupied.clear()
	for i in _hits.size():
		var hit := _hits[(_next + i) % _hits.size()]
		if hit.age >= hit.duration or camera.is_position_behind(hit.anchor):
			continue
		var point := camera.unproject_position(hit.anchor)
		if not screen.has_point(point):
			continue
		var t := hit.age / hit.duration
		var fade := smoothstep(0.5, 1.0, t)
		var zoom := 0.85 + (peak_scale - 0.85) * smoothstep(0.0, 0.06, hit.age)
		zoom -= (peak_scale - 1.0) * smoothstep(0.06, 0.15, hit.age)
		zoom -= 0.25 * fade
		var origin := point + Vector2(hit.side * 14.5, -16.0 - hit.size * 0.5 - hit.rise * t * (2.0 - t))
		if hit.stagger_target != null:
			origin.y -= 94.0
		var centre := _place(hit, origin, screen.size)
		centre.x += hit.side * 13.0 * (t - 0.5)
		var baseline := Vector2(-hit.width * 0.5, (FONT.get_ascent(hit.size) - FONT.get_descent(hit.size)) * 0.5)
		draw_set_transform(centre, 0.0, Vector2.ONE * zoom)
		draw_string_outline(FONT, baseline, hit.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				hit.size, 4, Color(outline, 1.0 - fade))
		draw_string(FONT, baseline, hit.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				hit.size, Color(stagger_ink if hit.stagger_target != null else ink, 1.0 - fade))
