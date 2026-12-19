extends CanvasLayer
## The local player's health in the top-left corner: the warrior portrait
## frame with a red bar and the health number in the dark slot at its right end.
##
## Local health loss also restarts a screen-edge fade below the HUD.
## Works like the enemy health bars: on damage the red drops at once, the lost
## part shows white for a moment and then shrinks away to the left; the bar
## also flashes and shakes a little. Healing slides the bar back up.
##
## The frame texture has a see-through hole where the bar goes; the bar is
## drawn underneath it by player_health_bar.gdshader. Every position below is
## in frame-texture pixels; hud_scale sizes the whole thing on screen.

const FRAME := preload("res://assets/ui/hud/warrior_health_frame.png")
const FILL := preload("res://assets/ui/hud/warrior_health_fill.png")
const BAR_SHADER := preload("res://ui/player_hud/player_health_bar.gdshader")
## Font of the gameplay HUD (SIL Open Font License, see assets/fonts).
const FONT := preload("res://assets/fonts/AlegreyaSansSC-ExtraBold.ttf")

## The bar hole in the frame (a little larger, the frame covers the edges).
const BAR_RECT := Rect2(246, 186, 603, 65)
const BAR_TOP := 189.0
const BAR_HEIGHT := 58.5
## Where the bar's slanted edge meets its top when empty (hidden behind the
## portrait) and when full (the frame's slanted right end).
const EMPTY_X := 262.0
const FULL_X := 846.0
const SLANT := 0.662
## The dark slot at the bar's right end, for the number.
const NUMBER_RECT := Rect2(828, 186, 244, 68)

## On-screen size of the frame texture (it's drawn at 2x for sharp scaling).
@export var hud_scale := 0.42
## Distance from the left and top edges of the screen.
@export var margin := Vector2(16, 12)
@export var trail_delay := 0.4
@export var trail_duration := 0.35
## Fade from the hit to clear edges (16 frames at 60 FPS).
@export_range(0.05, 1.0, 0.001, "suffix:s") var vignette_duration := 16.0 / 60.0
## Peak opacity of the damage overlay. Zero disables it.
@export_range(0.0, 1.0, 0.01) var vignette_opacity := 0.88

var _vignette: TextureRect
var _vignette_left := 0.0

var fill_value := 1.0:
	set(value):
		fill_value = value
		_material.set_shader_parameter("fill_value", value)
var trail_value := 1.0:
	set(value):
		trail_value = value
		_material.set_shader_parameter("trail_value", value)
var flash := 0.0:
	set(value):
		flash = value
		_material.set_shader_parameter("fill_flash", value)

var _player: Player
var _ratio := 1.0
var _shake := 0.0
var _root: Control
var _material: ShaderMaterial
var _number: Label
var _trail_tween: Tween
var _flash_tween: Tween


func _init() -> void:
	layer = 80
	visible = false

	if DisplayServer.get_name() != "headless":
		var backdrop := CanvasLayer.new()
		backdrop.layer = 1
		add_child(backdrop)
		_vignette = TextureRect.new()
		_vignette.texture = preload("res://assets/ui/hud/damage_vignette.png")
		_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.add_child(_vignette)
		_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_vignette.hide()

	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_root.size = FRAME.get_size()
	add_child(_root)

	_material = ShaderMaterial.new()
	_material.shader = BAR_SHADER
	_material.set_shader_parameter("fill_texture", FILL)
	_material.set_shader_parameter("rect_position", BAR_RECT.position)
	_material.set_shader_parameter("rect_size", BAR_RECT.size)
	_material.set_shader_parameter("empty_x", EMPTY_X)
	_material.set_shader_parameter("full_x", FULL_X)
	_material.set_shader_parameter("bar_top", BAR_TOP)
	_material.set_shader_parameter("bar_height", BAR_HEIGHT)
	_material.set_shader_parameter("slant", SLANT)
	var bar := ColorRect.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.material = _material
	bar.position = BAR_RECT.position
	bar.size = BAR_RECT.size
	_root.add_child(bar)

	var frame := TextureRect.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.texture = FRAME
	_root.add_child(frame)

	_number = Label.new()
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_number.position = NUMBER_RECT.position
	_number.size = NUMBER_RECT.size
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_number.add_theme_font_override("font", FONT)
	_number.add_theme_font_size_override("font_size", 56)
	_number.add_theme_color_override("font_color", Color(0.96, 0.9, 0.78))
	_number.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.03))
	_number.add_theme_constant_override("outline_size", 10)
	_root.add_child(_number)


## Shows `player`'s health from now on.
func set_player(player: Player) -> void:
	if _player and _player.health_changed.is_connected(_on_health_changed):
		_player.health_changed.disconnect(_on_health_changed)
	_vignette_left = 0.0
	if _vignette:
		_vignette.hide()
	_player = player
	visible = player != null
	if player == null:
		return
	player.health_changed.connect(_on_health_changed)
	_set_health(player.health, player.max_health, false)


func _on_health_changed(health: float, max_health: float) -> void:
	_set_health(health, max_health, true)


func _set_health(health: float, max_health: float, animate: bool) -> void:
	_number.text = "%d / %d" % [ceili(health), ceili(max_health)]
	var ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	var previous := _ratio
	_ratio = ratio
	if not animate:
		_kill_tweens()
		fill_value = ratio
		trail_value = ratio
	elif ratio < previous:
		_on_damage(ratio)
	elif ratio > previous:
		_on_heal(ratio)


func _on_damage(ratio: float) -> void:
	if _vignette and vignette_opacity > 0.0:
		_vignette_left = vignette_duration
		_vignette.modulate.a = vignette_opacity
		_vignette.show()
	# Hits in quick succession grow one white trail rather than restarting it.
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
	flash = 0.9
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "flash", 0.0, 0.2)
	_shake = 1.0


func _on_heal(ratio: float) -> void:
	_kill_tweens()
	_trail_tween = create_tween().set_parallel()
	_trail_tween.tween_property(self, "fill_value", ratio, 0.4).set_ease(Tween.EASE_OUT)
	_trail_tween.tween_property(self, "trail_value", ratio, 0.4).set_ease(Tween.EASE_OUT)


func _kill_tweens() -> void:
	if _trail_tween:
		_trail_tween.kill()
		_trail_tween = null


func _process(delta: float) -> void:
	if not visible:
		return
	if _vignette and _vignette.visible:
		if _vignette_left <= 0.0:
			_vignette.hide()
		else:
			_vignette.modulate.a = vignette_opacity * smoothstep(0.0, vignette_duration, _vignette_left)
			_vignette_left = move_toward(_vignette_left, 0.0, delta)
	var shake_offset := Vector2.ZERO
	if _shake > 0.0:
		shake_offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 3.0 * _shake
		_shake = maxf(_shake - delta / 0.2, 0.0)
	_root.scale = Vector2.ONE * hud_scale
	_root.position = margin + shake_offset
