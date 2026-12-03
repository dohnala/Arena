extends CanvasLayer
## Full-screen cover that hides the arena while it gets ready (until the
## local player has spawned), styled like the connection screen. fade_out()
## reveals the game and removes the cover.

const BACKGROUND := Color(0.06, 0.05, 0.08)
const TEXT_COLOR := Color(0.95, 0.9, 0.8)

var _root: Control


func _init(text := "Loading the arena...") -> void:
	layer = 100
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var background := ColorRect.new()
	background.color = BACKGROUND
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(background)
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.add_theme_font_size_override("font_size", 44)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(label)


## Fades the cover away over `duration` seconds, then removes it.
func fade_out(duration := 0.3) -> void:
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, duration)
	tween.tween_callback(queue_free)
