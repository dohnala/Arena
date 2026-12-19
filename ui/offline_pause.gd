class_name OfflinePause
extends CanvasLayer
## Temporary pause for offline play (main.tscn run alone in the editor): P
## pauses the whole scene tree and shows "Paused" in the middle of the screen;
## P again resumes. Main adds it only when offline, because online the server
## decides and a local pause would leave it and the other players running.
## A proper pause menu for keyboard and controller will replace this, so the
## key is read directly instead of adding an input action to project.godot.

const FONT := preload("res://assets/fonts/AlegreyaSansSC-ExtraBold.ttf")
## Height of the "Paused" text, in pixels.
@export var font_size := 72


func _ready() -> void:
	# Keeps reading P while everything else is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 95
	var label := Label.new()
	label.text = "Paused"
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 12)
	add_child(label)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == KEY_P:
		get_viewport().set_input_as_handled()
		get_tree().paused = not get_tree().paused
		visible = get_tree().paused
		print("[OfflinePause] %s" % ("Paused" if visible else "Resumed"))


func _exit_tree() -> void:
	# Leaving the arena must not leave the next scene paused.
	if visible:
		get_tree().paused = false
