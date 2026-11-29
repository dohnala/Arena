class_name DedicatedServer
extends Node
## Runs when the game starts as the dedicated server (App.is_dedicated_server()).
## Listens for players and loads the arena while a lobby is open.


func _ready() -> void:
	# The project's main scene is the client's connection screen; the server
	# stays empty until a lobby opens.
	get_tree().unload_current_scene()
	# Headless, nothing limits the frame rate, so the server would spin a CPU
	# core and send state far more often than it simulates. One frame per
	# physics tick is enough.
	Engine.max_fps = Engine.physics_ticks_per_second

	Network.peer_joined.connect(_on_peer_joined)
	Network.peer_left.connect(_on_peer_left)

	var err := Network.start_server()
	if err != OK:
		push_error("[Server] Could not start the server (%s). Shutting down." % error_string(err))
		get_tree().quit(1)
		return

	var lobby_service := Network.lobby as ServerLobbyService
	lobby_service.start_hosting()
	lobby_service.lobby_server.lobby_opened.connect(_on_lobby_opened)
	lobby_service.lobby_server.lobby_closed.connect(_on_lobby_closed)
	print("[Server] Ready. Close this window or press Ctrl+C to stop the server.")


func _on_peer_joined(peer_id: int) -> void:
	print("[Server] Player %d connected. Players: %s" % [peer_id, Network.get_player_peer_ids()])


func _on_peer_left(peer_id: int) -> void:
	print("[Server] Player %d disconnected. Players: %s" % [peer_id, Network.get_player_peer_ids()])


func _on_lobby_opened(lobby: LobbyInfo) -> void:
	print("[Server] Lobby %s opened, loading the arena" % lobby.name)
	get_tree().change_scene_to_file(GameScenes.ARENA)


func _on_lobby_closed(lobby: LobbyInfo) -> void:
	print("[Server] Lobby %s closed, unloading the arena" % lobby.name)
	get_tree().unload_current_scene()
