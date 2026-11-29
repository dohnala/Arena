class_name ServerLobbyService
extends LobbyService
## Lobbies hosted by the dedicated server, reached through RPCs.
##
## The same node lives at /root/Network/Lobby on the server and on every
## client, which is what Godot's RPCs need. Clients call the _rpc_request_*
## methods on the server; the server answers with the _rpc_*_result methods.
## On the server the actual lobby state lives in a LobbyServer.
##
## Uses only Godot's MultiplayerAPI, not the Network / App autoloads: the
## Network autoload creates this node, so referring back to it would be a
## circular script dependency.

## How long a client waits for the server to answer a lobby request.
const REQUEST_TIMEOUT := 5.0

## Only set on the dedicated server, after start_hosting().
var lobby_server: LobbyServer = null

var _pending_request := ""
var _timeout_timer: Timer


func _ready() -> void:
	_timeout_timer = Timer.new()
	_timeout_timer.one_shot = true
	_timeout_timer.timeout.connect(_on_request_timeout)
	add_child(_timeout_timer)


## Server: start answering lobby requests from clients.
func start_hosting() -> void:
	if lobby_server:
		return
	lobby_server = LobbyServer.new()
	# Players who disconnect leave their lobby.
	multiplayer.peer_disconnected.connect(lobby_server.leave_lobby)


func reset() -> void:
	super.reset()
	_pending_request = ""
	_timeout_timer.stop()


#region Client API

func request_lobby_list() -> void:
	if _begin_request("list"):
		_rpc_request_list.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)


func create_lobby() -> void:
	if _begin_request("join"):
		_rpc_request_create.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)


func join_lobby(lobby_id: String) -> void:
	if _begin_request("join"):
		_rpc_request_join.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, lobby_id)


func leave_lobby() -> void:
	if current_lobby and _is_connected_to_server():
		_rpc_request_leave.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)
	current_lobby = null


func _is_connected_to_server() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not peer is OfflineMultiplayerPeer \
		and not multiplayer.is_server() \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _begin_request(request: String) -> bool:
	if not _is_connected_to_server():
		lobby_failed.emit(LobbyError.NOT_CONNECTED, "Not connected to the server.")
		return false
	if not _pending_request.is_empty():
		lobby_failed.emit(LobbyError.BUSY, "Still waiting for the server to answer.")
		return false
	_pending_request = request
	_timeout_timer.start(REQUEST_TIMEOUT)
	return true


## False when the answer is not the one we wait for (e.g. it came after the timeout).
func _finish_request(request: String) -> bool:
	if _pending_request != request:
		return false
	_pending_request = ""
	_timeout_timer.stop()
	return true


func _on_request_timeout() -> void:
	_pending_request = ""
	lobby_failed.emit(LobbyError.TIMEOUT, "The server did not answer the lobby request.")

#endregion


#region Server side (requests from clients)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_list() -> void:
	if lobby_server == null:
		return
	var lobbies: Array = []
	for lobby in lobby_server.list_lobbies():
		lobbies.append(lobby.to_dict())
	_rpc_list_result.rpc_id(multiplayer.get_remote_sender_id(), lobbies)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_create() -> void:
	if lobby_server == null:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	_send_join_result(peer_id, lobby_server.create_lobby(peer_id), true)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_join(lobby_id: String) -> void:
	if lobby_server == null:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	_send_join_result(peer_id, lobby_server.join_lobby(peer_id, lobby_id), false)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_leave() -> void:
	if lobby_server:
		lobby_server.leave_lobby(multiplayer.get_remote_sender_id())


func _send_join_result(peer_id: int, result: Dictionary, created: bool) -> void:
	var lobby: LobbyInfo = result.lobby
	var lobby_data := lobby.to_dict() if lobby else {}
	_rpc_join_result.rpc_id(peer_id, result.error, result.reason, lobby_data, created)

#endregion


#region Client side (answers from the server)

@rpc("authority", "call_remote", "reliable")
func _rpc_list_result(lobbies: Array) -> void:
	# RPC arguments arrive as plain Arrays, so the parameter is untyped.
	if not _finish_request("list"):
		return
	var infos: Array[LobbyInfo] = []
	for data in lobbies:
		infos.append(LobbyInfo.from_dict(data))
	lobbies_found.emit(infos)


@rpc("authority", "call_remote", "reliable")
func _rpc_join_result(error: int, reason: String, lobby_data: Dictionary, created: bool) -> void:
	if not _finish_request("join"):
		return
	if error != LobbyError.NONE:
		lobby_failed.emit(error as LobbyError, reason)
		return
	current_lobby = LobbyInfo.from_dict(lobby_data)
	lobby_joined.emit(current_lobby, created)

#endregion
