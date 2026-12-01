extends Node
## Autoload "Network": owns the connection between this game and the server.
##
## Client: connect_to_server() connects, retries with increasing delays when it
## can't, checks versions with the server, and reports a lost connection.
## Server: start_server() listens and accepts or rejects players.
##
## UI and game code only listen to the signals below; they never touch the
## MultiplayerPeer directly. Without a connection the game uses Godot's
## OfflineMultiplayerPeer, where this game is both server and player (peer 1),
## so scenes can be tested alone.

## The connection state changed.
signal state_changed(new_state: State)
## Client: connected to the server and accepted by it.
signal connected
## Client: an attempt failed; another one starts in `delay` seconds.
signal retry_scheduled(next_attempt: int, max_attempts: int, delay: float)
## Client: gave up (all attempts failed, or the server rejected us).
signal connection_failed(reason: String)
## Client: was connected, then the connection dropped.
signal connection_lost(reason: String)
## Server: a player connected and was accepted.
signal peer_joined(peer_id: int)
## Server: an accepted player left.
signal peer_left(peer_id: int)

enum State {
	OFFLINE,          ## No connection (or offline testing).
	CONNECTING,       ## Client: waiting for the server to answer.
	AUTHENTICATING,   ## Client: connected, checking versions with the server.
	WAITING_TO_RETRY, ## Client: an attempt failed, the next one is scheduled.
	CONNECTED,        ## Client: accepted by the server.
	HOSTING,          ## Server: listening for players.
}

## Game and protocol versions live in GameInfo; clients whose versions differ
## from the server's are rejected.

const MAX_CONNECT_ATTEMPTS := 5
## Delay before the 2nd attempt; doubles after each failure (1, 2, 4, 8 s...).
const RETRY_BASE_DELAY := 1.0
const RETRY_MAX_DELAY := 10.0
## An attempt the server doesn't answer within this many seconds has failed.
const CONNECT_TIMEOUT := 5.0
## How long the server waits for a new client to finish the version check.
const AUTH_TIMEOUT := 3.0

var state: State = State.OFFLINE
## How the game connects. Swap for a Steam transport later.
var transport: NetworkTransport = ENetTransport.new()
## Finds, creates and joins lobbies. Lives at /root/Network/Lobby on every
## peer so its RPCs line up. Swap for a Steam lobby service later.
var lobby: LobbyService

var _attempt := 0
var _accepted_peers: Dictionary[int, bool] = {}
var _retry_timer: Timer
var _connect_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_retry_timer = _make_timer(_try_connect)
	_connect_timer = _make_timer(func() -> void: _on_attempt_failed("the server did not answer"))

	var scene_multiplayer := multiplayer as SceneMultiplayer
	scene_multiplayer.auth_callback = _on_auth_data
	scene_multiplayer.auth_timeout = AUTH_TIMEOUT
	scene_multiplayer.peer_authenticating.connect(_on_peer_authenticating)
	scene_multiplayer.peer_authentication_failed.connect(_on_peer_authentication_failed)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)

	lobby = ServerLobbyService.new()
	lobby.name = "Lobby"
	add_child(lobby)


## True while connected to a server or hosting one (not offline).
func is_online() -> bool:
	return state == State.CONNECTED or state == State.HOSTING


## Client: round-trip time to the server in milliseconds, including any
## --fake-lag. -1 when not connected.
func get_ping_ms() -> int:
	if state != State.CONNECTED:
		return -1
	var rtt := transport.get_round_trip_ms(multiplayer.multiplayer_peer, MultiplayerPeer.TARGET_PEER_SERVER)
	return rtt + NetworkConfig.get_fake_lag_ms() if rtt >= 0 else -1


#region Client

## Connects to the server from NetworkConfig, retrying up to
## MAX_CONNECT_ATTEMPTS times. Listen to `connected` / `connection_failed`.
func connect_to_server() -> void:
	if state != State.OFFLINE:
		_log("connect_to_server() ignored, already %s" % State.keys()[state])
		return
	_attempt = 0
	_try_connect()


## Leaves the server (or stops trying to connect / stops hosting).
func disconnect_from_server() -> void:
	_retry_timer.stop()
	_connect_timer.stop()
	_close_peer()
	_accepted_peers.clear()
	_set_state(State.OFFLINE)


func _try_connect() -> void:
	_attempt += 1
	var address := NetworkConfig.get_server_address()
	var port := NetworkConfig.get_server_port()
	_log("Connecting to %s:%d via %s (attempt %d/%d)" % [
		address, port, transport.get_transport_name(), _attempt, MAX_CONNECT_ATTEMPTS])
	_set_state(State.CONNECTING)

	var peer := transport.create_client(address, port)
	if peer == null:
		_on_attempt_failed(transport.last_error)
		return
	multiplayer.multiplayer_peer = peer
	_connect_timer.start(CONNECT_TIMEOUT)


func _on_attempt_failed(reason: String) -> void:
	if state != State.CONNECTING and state != State.AUTHENTICATING:
		return
	_connect_timer.stop()
	_close_peer()
	_log("Attempt %d failed: %s" % [_attempt, reason])

	if _attempt >= MAX_CONNECT_ATTEMPTS:
		_set_state(State.OFFLINE)
		connection_failed.emit("Could not connect to the server (%s)." % reason)
		return

	var delay := minf(RETRY_BASE_DELAY * pow(2.0, _attempt - 1), RETRY_MAX_DELAY)
	_set_state(State.WAITING_TO_RETRY)
	retry_scheduled.emit(_attempt + 1, MAX_CONNECT_ATTEMPTS, delay)
	_retry_timer.start(delay)


## The server refused us (wrong version, full...). Retrying won't help.
func _on_rejected(reason: String) -> void:
	_log("Rejected by the server: %s" % reason)
	_connect_timer.stop()
	_close_peer()
	_set_state(State.OFFLINE)
	connection_failed.emit(reason)


func _on_connected_to_server() -> void:
	_connect_timer.stop()
	_attempt = 0
	_log("Connected, my peer id is %d" % multiplayer.get_unique_id())
	_set_state(State.CONNECTED)
	connected.emit()


func _on_connection_failed() -> void:
	_on_attempt_failed("connection failed")


func _on_server_disconnected() -> void:
	if state != State.CONNECTED:
		_on_attempt_failed("the server closed the connection")
		return
	_close_peer()
	_set_state(State.OFFLINE)
	connection_lost.emit("Lost connection to the server.")

#endregion


#region Server

## Starts listening on the port from NetworkConfig.
func start_server() -> Error:
	if state != State.OFFLINE:
		return ERR_ALREADY_IN_USE
	var port := NetworkConfig.get_server_port()
	# A few extra slots so players over the limit still connect and get a
	# "Server is full" message instead of a silent timeout.
	var max_clients := NetworkConfig.get_max_players() + 4
	var peer := transport.create_server(port, max_clients)
	if peer == null:
		push_error("[Network] " + transport.last_error)
		return ERR_CANT_CREATE
	multiplayer.multiplayer_peer = peer
	_set_state(State.HOSTING)
	_log("Server listening on port %d via %s (max %d players)" % [
		port, transport.get_transport_name(), NetworkConfig.get_max_players()])
	return OK


## Server: ids of accepted players.
func get_player_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_accepted_peers.keys())
	return ids


func _check_join_request(request: Dictionary) -> String:
	if request.get("protocol", -1) != GameInfo.PROTOCOL_VERSION or request.get("version", "") != GameInfo.get_version():
		# Protocol included: during development the game version often stays
		# the same while the protocol changes.
		return "Version mismatch: you have %s (protocol %s), the server has %s (protocol %d). Please update the game." % [
			request.get("version", "?"), request.get("protocol", "?"), GameInfo.get_version(), GameInfo.PROTOCOL_VERSION]
	if _accepted_peers.size() >= NetworkConfig.get_max_players():
		return "The server is full."
	return ""


func _on_peer_connected(id: int) -> void:
	# SceneMultiplayer reports peers only after they pass the version check.
	if state != State.HOSTING:
		return
	_accepted_peers[id] = true
	_log("Player %d joined (%d/%d)" % [id, _accepted_peers.size(), NetworkConfig.get_max_players()])
	peer_joined.emit(id)


func _on_peer_disconnected(id: int) -> void:
	if state != State.HOSTING or not _accepted_peers.has(id):
		return
	_accepted_peers.erase(id)
	_log("Player %d left (%d/%d)" % [id, _accepted_peers.size(), NetworkConfig.get_max_players()])
	peer_left.emit(id)

#endregion


#region Version check (SceneMultiplayer authentication)
# 1. Both sides get peer_authenticating; the client sends its versions.
# 2. The server answers {ok, reason}; if ok it completes auth for that client.
# 3. The client completes auth when ok, or closes the connection when not.
# A client that never finishes is dropped by the server after AUTH_TIMEOUT.

func _on_peer_authenticating(id: int) -> void:
	if state == State.CONNECTING and id == MultiplayerPeer.TARGET_PEER_SERVER:
		_set_state(State.AUTHENTICATING)
		var request := {"protocol": GameInfo.PROTOCOL_VERSION, "version": GameInfo.get_version()}
		(multiplayer as SceneMultiplayer).send_auth(id, var_to_bytes(request))


func _on_auth_data(id: int, data: PackedByteArray) -> void:
	var scene_multiplayer := multiplayer as SceneMultiplayer
	var message: Variant = bytes_to_var(data)
	if not message is Dictionary:
		_log("Peer %d sent an invalid version check" % id)
		return

	if state == State.HOSTING:
		var reason := _check_join_request(message)
		scene_multiplayer.send_auth(id, var_to_bytes({"ok": reason.is_empty(), "reason": reason}))
		if reason.is_empty():
			scene_multiplayer.complete_auth(id)
		else:
			_log("Refusing peer %d: %s" % [id, reason])
	elif state == State.AUTHENTICATING:
		if message.get("ok", false):
			scene_multiplayer.complete_auth(id)
		else:
			_on_rejected(str(message.get("reason", "The server refused the connection.")))


func _on_peer_authentication_failed(id: int) -> void:
	if state == State.HOSTING:
		_log("Peer %d did not pass the version check in time" % id)
	else:
		_on_attempt_failed("the version check did not finish")

#endregion


func _close_peer() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer and not peer is OfflineMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	lobby.reset()


func _set_state(new_state: State) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(new_state)


func _make_timer(on_timeout: Callable) -> Timer:
	var timer := Timer.new()
	timer.one_shot = true
	timer.timeout.connect(on_timeout)
	add_child(timer)
	return timer


func _log(text: String) -> void:
	print("[Network] " + text)
