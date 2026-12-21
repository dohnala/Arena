class_name EnemyHealthBar
extends Node3D
## Health bar shown above an enemy: a thin flat bar drawn on the screen
## (constant size, always facing the camera) by enemy_health_bar.gdshader,
## with antialiased edges so it glides with the enemy instead of hopping
## whole pixels. Place it as a child of the enemy
## at the height the bar should float at, and call set_health() whenever the
## health changes.
##
## Damage: the red fill drops at once and the lost part stays white (the
## "damage trail"); after trail_delay the trail slides left to the red fill.
## Hits that land before the trail moves add to the same trail, so a fast
## combo shows its total damage. Each hit also flashes and shakes the bar.
## Healing fills the red bar up smoothly.
## F4 adds a thin white meter below the same anchor, only for enemies with poise.

## Bar size in pixels on a 1920x1080 screen (the UI scales with the window).
@export var bar_width := 85.0
@export var bar_height := 9.0
## Thickness of the dark outline (px).
@export var border_width := 2.0
## Hide the bar while the enemy is at full health.
@export var hide_when_full := false
## How long the trail waits after the last hit before sliding (s).
@export var trail_delay := 0.4
## How long the trail takes to slide to the red fill (s).
@export var trail_duration := 0.35

@export_group("Colors")
@export var outline_color := Color(0.04, 0.02, 0.02)
@export var track_color := Color(0.16, 0.1, 0.1)
@export var fill_color := Color(0.66, 0.06, 0.05)
@export var trail_color := Color(1.0, 0.96, 0.9)

## Shown fractions (0..1) of the red fill and of the white trail behind it.
var fill_value := 1.0
var trail_value := 1.0

const SHADER := preload("res://ui/enemy_health_bar/enemy_health_bar.gdshader")
## Room around the bar (px) for its antialiased edges.
const EDGE := 1.0

var _bar: Control
var _poise_fraction := -1.0
var _material: ShaderMaterial
var _ratio := 1.0
var _trail_tween: Tween
var _fill_tween: Tween
var _flash_tween: Tween
var _shake := 0.0


func _ready() -> void:
	# Run after the camera has moved this frame (it moves in _process too), so
	# the bar is never placed with last frame's camera and doesn't jiggle.
	process_priority = 1000
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.visible = false
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_bar.material = _material
	_bar.draw.connect(_draw_bar)
	add_child(_bar)


## Both meters share one quad, so even fractional screen positions line up.
func set_debug_poise(fraction: float) -> void:
	if fraction == _poise_fraction:
		return
	if (fraction < 0.0) != (_poise_fraction < 0.0):
		_bar.queue_redraw()
	_poise_fraction = fraction
	_material.set_shader_parameter("poise_fraction", fraction)


## Shows `current` out of `maximum`. A drop is shown as damage (trail, flash,
## shake) unless `animate` is false, which jumps straight to the value.
func set_health(current: float, maximum: float, animate := true) -> void:
	var ratio := clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	if not animate:
		_kill_tweens()
		fill_value = ratio
		trail_value = ratio
	elif ratio < _ratio:
		_on_damage(ratio)
	elif ratio > _ratio:
		_on_heal(ratio)
	_ratio = ratio


func _on_damage(ratio: float) -> void:
	if _fill_tween:
		_fill_tween.kill()
	# The trail starts from wherever the red fill was (also mid-heal).
	trail_value = maxf(trail_value, fill_value)
	fill_value = ratio
	if _trail_tween:
		_trail_tween.kill()
	_trail_tween = create_tween()
	_trail_tween.tween_interval(trail_delay)
	_trail_tween.tween_property(self, "trail_value", ratio, trail_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	if _flash_tween:
		_flash_tween.kill()
	_bar.modulate = Color(1.8, 1.8, 1.8)
	_flash_tween = create_tween()
	_flash_tween.tween_property(_bar, "modulate", Color.WHITE, 0.15)
	_shake = 1.0


func _on_heal(ratio: float) -> void:
	_kill_tweens()
	_fill_tween = create_tween().set_parallel()
	_fill_tween.tween_property(self, "fill_value", ratio, 0.4).set_ease(Tween.EASE_OUT)
	_fill_tween.tween_property(self, "trail_value", ratio, 0.4).set_ease(Tween.EASE_OUT)


func _kill_tweens() -> void:
	for tween in [_trail_tween, _fill_tween]:
		if tween:
			tween.kill()


## One quad a little bigger than the bar; the shader draws the bar in it.
func _draw_bar() -> void:
	var size := _bar.size + Vector2.ONE * EDGE * 2.0
	if _poise_fraction >= 0.0:
		size.y += 7.0 # 2 px gap and 5 px meter
	_bar.draw_rect(Rect2(-Vector2.ONE * EDGE, size), Color.WHITE)


func _update_material() -> void:
	_material.set_shader_parameter("bar_size", _bar.size)
	_material.set_shader_parameter("border_width", border_width)
	_material.set_shader_parameter("fill_value", fill_value)
	_material.set_shader_parameter("trail_value", trail_value)
	_material.set_shader_parameter("outline_color", outline_color)
	_material.set_shader_parameter("track_color", track_color)
	_material.set_shader_parameter("fill_color", fill_color)
	_material.set_shader_parameter("trail_color", trail_color)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var full := is_equal_approx(trail_value, 1.0) and is_equal_approx(fill_value, 1.0)
	if camera == null or not is_visible_in_tree() or (hide_when_full and full):
		_bar.visible = false
		return
	# Where the enemy is drawn this frame (between physics ticks), not where
	# its last physics tick put it.
	var point := get_global_transform_interpolated().origin
	if camera.is_position_behind(point):
		_bar.visible = false
		return
	_bar.visible = true
	var shake_offset := Vector2.ZERO
	if _shake > 0.0:
		_shake = maxf(_shake - delta / 0.18, 0.0)
		shake_offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 2.0 * _shake
	# No rounding to whole pixels: the shader antialiases the edges, so the
	# bar follows the enemy's exact (fractional) screen position.
	var size := Vector2(bar_width, bar_height)
	if _bar.size != size:
		_bar.size = size
		_bar.queue_redraw()
	_bar.position = camera.unproject_position(point) - size / 2.0 + shake_offset
	_update_material()
