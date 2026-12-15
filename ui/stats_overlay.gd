class_name StatsOverlay
extends CanvasLayer
## Performance and network info in the bottom-left corner. Visible by default;
## the "toggle_fps" action (F3) shows / hides it.
##
##   FPS 60 · Ping 12 ms
##   Window 1920×1080 · 3D 1920×1080 (100%)
##   F4  Enemy debug: off
##
## "Window" is the game window's size in pixels. "3D" is the resolution the 3D
## scene is actually rendered at before it's scaled up to the window (Main caps
## it on very large screens); the percentage is that scale.

## How often the text refreshes, in seconds (every frame would flicker).
const UPDATE_INTERVAL := 0.25
## Distance from the left and bottom edges of the screen.
const MARGIN := Vector2(16, 12)

const PING_GOOD_MS := 60
const PING_OK_MS := 120
const COLOR_GOOD := Color(0.55, 0.85, 0.45)
const COLOR_OK := Color(0.95, 0.8, 0.3)
const COLOR_BAD := Color(0.95, 0.4, 0.35)
const COLOR_DIM := Color(0.75, 0.72, 0.68)

var _label: RichTextLabel
var _time_to_update := 0.0
## EnemyDebug.enabled as last shown.
var _shown_enemy_debug := false


func _ready() -> void:
	layer = 90
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = true
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.scroll_active = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.custom_minimum_size = Vector2(600, 0)
	# Pinned to the bottom-left corner; it grows upwards as the text changes.
	_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.offset_left = MARGIN.x
	_label.offset_bottom = -MARGIN.y
	_label.add_theme_font_size_override("normal_font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fps"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_time_to_update -= delta
	# The enemy debug line follows F4 at once.
	if _time_to_update <= 0.0 or EnemyDebug.enabled != _shown_enemy_debug:
		_time_to_update = UPDATE_INTERVAL
		_refresh()


func _refresh() -> void:
	var viewport := get_viewport()
	var window := get_window().size
	var render_scale := viewport.scaling_3d_scale
	var render := Vector2i(roundi(window.x * render_scale), roundi(window.y * render_scale))

	_shown_enemy_debug = EnemyDebug.enabled
	_label.text = "FPS %d  ·  %s\n[font_size=15][color=#%s]Window %d×%d  ·  3D %d×%d (%d%%)\nF4  Enemy debug: %s[/color][/font_size]" % [
		Engine.get_frames_per_second(), _ping_text(),
		COLOR_DIM.to_html(false), window.x, window.y, render.x, render.y, roundi(render_scale * 100.0),
		"on" if EnemyDebug.enabled else "off"]


func _ping_text() -> String:
	var ping := Network.get_ping_ms()
	if ping < 0:
		return "[color=#%s]Offline[/color]" % COLOR_DIM.to_html(false)
	var color := COLOR_GOOD if ping <= PING_GOOD_MS else (COLOR_OK if ping <= PING_OK_MS else COLOR_BAD)
	return "Ping [color=#%s]%d ms[/color]" % [color.to_html(false), ping]
