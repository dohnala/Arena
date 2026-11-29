extends Node
## Root of the game scene: camera target, stats overlay and display settings.
## Esc (quit_game) is handled globally by the App autoload.

## 3D is rendered at most this many pixels tall, then scaled up to the window.
## Keeps high-resolution screens (e.g. a Retina MacBook running fullscreen at
## 2-3x the pixels of Full HD) from overloading the GPU. 2D/UI stays sharp.
## 0 = always render 3D at the full window resolution.
@export var max_3d_render_height: int = 1080


func _ready() -> void:
	$PlayerSpawner.player_added.connect(_on_player_added)
	if App.is_dedicated_server():
		return  # Nothing is rendered on the headless server.
	get_window().size_changed.connect(_update_3d_scale)
	_update_3d_scale()
	add_child(StatsOverlay.new())


func _on_player_added(player: Player, is_local: bool) -> void:
	if is_local:
		$Camera.target = player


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
