class_name ENetTransport
extends NetworkTransport
## Plain UDP networking through Godot's ENetMultiplayerPeer. Used for the
## dedicated server (localhost for now).

## How quickly a silent peer (crashed game, pulled cable) counts as gone.
## ENet's own default can take up to 30 seconds.
const DISCONNECT_TIMEOUT_MIN_MS := 3000
const DISCONNECT_TIMEOUT_MAX_MS := 8000
## ENet default; the number of unacknowledged packets before the timeout runs.
const DISCONNECT_TIMEOUT_LIMIT := 32


func get_transport_name() -> String:
	return "ENet"


func create_client(address: String, port: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		last_error = "ENet could not create a client for %s:%d (%s)" % [address, port, error_string(err)]
		return null
	# In client mode the server is always peer 1.
	_apply_timeout(peer, 1)
	return peer


func create_server(port: int, max_clients: int) -> MultiplayerPeer:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_clients)
	if err != OK:
		last_error = "ENet could not listen on port %d (%s). Is another server already running?" % [port, error_string(err)]
		return null
	peer.peer_connected.connect(func(id: int) -> void: _apply_timeout(peer, id))
	return peer


func get_round_trip_ms(peer: MultiplayerPeer, peer_id: int) -> int:
	var enet_peer := peer as ENetMultiplayerPeer
	if enet_peer == null:
		return -1
	var packet_peer := enet_peer.get_peer(peer_id)
	if packet_peer == null:
		return -1
	# ENet's smoothed round-trip time.
	return int(packet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func _apply_timeout(peer: ENetMultiplayerPeer, id: int) -> void:
	var packet_peer := peer.get_peer(id)
	if packet_peer:
		packet_peer.set_timeout(DISCONNECT_TIMEOUT_LIMIT, DISCONNECT_TIMEOUT_MIN_MS, DISCONNECT_TIMEOUT_MAX_MS)
