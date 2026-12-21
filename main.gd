extends Node
## Root of the game scene: camera target, stats overlay, the player health
## and ability HUDs and display settings.
## Only the local player drives camera impulses, including the rendered slam landing.
## Bind outgoing damage numbers only to that same player's confirmed hits.
## Esc (quit_game) is handled globally by the App autoload. Offline, P pauses
## (OfflinePause, a temporary stand-in for a pause menu).
##
## The arena stays hidden behind a LoadingCover until this machine's player
## has spawned (it arrives from the server a moment after the scene loads);
## then the camera jumps straight to the player and the cover fades away.

## 3D is rendered at most this many pixels tall, then scaled up to the window.
## Keeps high-resolution screens (e.g. a Retina MacBook running fullscreen at
## 2-3x the pixels of Full HD) from overloading the GPU. 2D/UI stays sharp.
## 0 = always render 3D at the full window resolution.
@export var max_3d_render_height: int = 1080

const LoadingCoverScript := preload("res://ui/loading_cover.gd")
const PlayerHealthHudScript := preload("res://ui/player_hud/player_health_hud.gd")
const AbilityHudScript := preload("res://ui/ability_hud/ability_hud.gd")

var _cover: LoadingCoverScript
var _health_hud: PlayerHealthHudScript
var _ability_hud: AbilityHudScript


func _ready() -> void:
	$PlayerSpawner.player_added.connect(_on_player_added)
	if App.is_dedicated_server():
		return  # Nothing is rendered on the headless server.
	get_window().size_changed.connect(_update_3d_scale)
	_update_3d_scale()
	add_child(StatsOverlay.new())
	_health_hud = PlayerHealthHudScript.new()
	add_child(_health_hud)
	_ability_hud = AbilityHudScript.new()
	add_child(_ability_hud)
	_cover = LoadingCoverScript.new()
	add_child(_cover)
	if not Network.is_online():
		add_child(OfflinePause.new())
	# Offline (main.tscn run alone) the player spawns before this runs.
	for player in $Players.get_children():
		if player is Player and player.is_local():
			_on_player_added(player, true)


func _on_player_added(player: Player, is_local: bool) -> void:
	if not is_local:
		return
	$Camera.target = player
	$Camera.snap_to_target()
	if DisplayServer.get_name() != "headless":
		player.impact_confirmed.connect($Camera.play_impact)
		player.damage_dealt.connect($CombatText/Numbers.show_hit)
		player.get_node("Pivot/PlayerModel").slam_landed.connect(
			$Camera.play_impact.bind(Player.Impact.SLAM, Vector3.ZERO))
	if _health_hud:
		_health_hud.set_player(player)
	if _ability_hud:
		_ability_hud.set_player(player)
	if _cover:
		var cover := _cover
		_cover = null
		# A couple of frames for the player's model and animation to settle.
		await get_tree().process_frame
		await get_tree().process_frame
		cover.fade_out()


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
