class_name DedicatedServer
extends Node
## Runs when the game starts as the dedicated server (App.is_dedicated_server()).
## Starts listening for players; lobbies and loading the arena come next.


func _ready() -> void:
	Network.peer_joined.connect(_on_peer_joined)
	Network.peer_left.connect(_on_peer_left)

	var err := Network.start_server()
	if err != OK:
		push_error("[Server] Could not start the server (%s). Shutting down." % error_string(err))
		get_tree().quit(1)
		return
	print("[Server] Ready. Close this window or press Ctrl+C to stop the server.")


func _on_peer_joined(peer_id: int) -> void:
	print("[Server] Player %d connected. Players: %s" % [peer_id, Network.get_player_peer_ids()])


func _on_peer_left(peer_id: int) -> void:
	print("[Server] Player %d disconnected. Players: %s" % [peer_id, Network.get_player_peer_ids()])
