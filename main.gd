extends Node
## Root of the game scene: FPS overlay and display settings.

## 3D is rendered at most this many pixels tall, then scaled up to the window.
## Keeps high-resolution screens (e.g. a Retina MacBook running fullscreen at
## 2-3x the pixels of Full HD) from overloading the GPU. 2D/UI stays sharp.
## 0 = always render 3D at the full window resolution.
@export var max_3d_render_height: int = 1080

var _fps_label: Label


func _ready() -> void:
	$PlayerSpawner.player_added.connect(_on_player_added)
	if App.is_dedicated_server():
		return  # Nothing is rendered on the headless server.
	get_window().size_changed.connect(_update_3d_scale)
	_update_3d_scale()
	_create_fps_label()


func _unhandled_input(event: InputEvent) -> void:
	# Esc (quit_game) is handled globally by the App autoload.
	if event.is_action_pressed("toggle_fps") and _fps_label:
		_fps_label.visible = not _fps_label.visible


func _on_player_added(player: Player, is_local: bool) -> void:
	if is_local:
		$Camera.target = player


func _process(_delta: float) -> void:
	if _fps_label and _fps_label.visible:
		var vp := get_viewport()
		var win := get_window().size
		var render_h := int(round(win.y * vp.scaling_3d_scale))
		_fps_label.text = "FPS %d   window %dx%d   3D %d px (x%.2f)" % [
			Engine.get_frames_per_second(), win.x, win.y, render_h, vp.scaling_3d_scale]


func _update_3d_scale() -> void:
	var vp := get_viewport()
	var height := get_window().size.y
	if max_3d_render_height <= 0 or height <= max_3d_render_height:
		vp.scaling_3d_scale = 1.0
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	else:
		vp.scaling_3d_scale = float(max_3d_render_height) / float(height)
		# FSR 1.0 upscales with sharpening, so the scaled image stays crisp.
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR


func _create_fps_label() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_fps_label = Label.new()
	_fps_label.position = Vector2(12, 8)
	_fps_label.add_theme_font_size_override("font_size", 20)
	_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps_label.add_theme_constant_override("outline_size", 6)
	_fps_label.visible = false
	layer.add_child(_fps_label)
