class_name LobbyServer
extends RefCounted
## Lobby state on the dedicated server.
##
## One server process hosts one lobby (one match): the first player creates it,
## the next ones join it, and it closes when the last player leaves. To host
## more matches, run more server processes.

## The first player created the lobby; the server should load the arena.
signal lobby_opened(lobby: LobbyInfo)
## The last player left; the server should unload the arena.
signal lobby_closed(lobby: LobbyInfo)
signal member_joined(lobby: LobbyInfo, peer_id: int)
signal member_left(lobby: LobbyInfo, peer_id: int)

var _lobby: LobbyInfo = null
var _next_lobby_number := 1


func list_lobbies() -> Array[LobbyInfo]:
	var lobbies: Array[LobbyInfo] = []
	if _lobby:
		lobbies.append(_lobby)
	return lobbies


func get_lobby() -> LobbyInfo:
	return _lobby


## Returns {error: LobbyError, reason: String, lobby: LobbyInfo or null}.
func create_lobby(peer_id: int) -> Dictionary:
	if _lobby:
		if _lobby.member_peer_ids.has(peer_id):
			return _result(LobbyService.LobbyError.ALREADY_IN_LOBBY, "You are already in a lobby.")
		return _result(LobbyService.LobbyError.ALREADY_EXISTS, "This server already hosts a lobby.")

	_lobby = LobbyInfo.new()
	_lobby.id = str(_next_lobby_number)
	_lobby.name = "Arena #%d" % _next_lobby_number
	_lobby.owner_peer_id = peer_id
	_lobby.max_players = NetworkConfig.get_max_players()
	_lobby.member_peer_ids.append(peer_id)
	_next_lobby_number += 1
	_log("Player %d created lobby %s" % [peer_id, _lobby])
	lobby_opened.emit(_lobby)
	member_joined.emit(_lobby, peer_id)
	return _result(LobbyService.LobbyError.NONE, "", _lobby)


## Returns {error: LobbyError, reason: String, lobby: LobbyInfo or null}.
func join_lobby(peer_id: int, lobby_id: String) -> Dictionary:
	if _lobby == null or _lobby.id != lobby_id:
		return _result(LobbyService.LobbyError.NOT_FOUND, "The lobby no longer exists.")
	if _lobby.member_peer_ids.has(peer_id):
		return _result(LobbyService.LobbyError.ALREADY_IN_LOBBY, "You are already in this lobby.")
	if _lobby.is_full():
		return _result(LobbyService.LobbyError.FULL, "The lobby is full (%d/%d)." % [_lobby.get_player_count(), _lobby.max_players])

	_lobby.member_peer_ids.append(peer_id)
	_log("Player %d joined lobby %s" % [peer_id, _lobby])
	member_joined.emit(_lobby, peer_id)
	return _result(LobbyService.LobbyError.NONE, "", _lobby)


## Removes the player from the lobby (left or disconnected).
func leave_lobby(peer_id: int) -> void:
	if _lobby == null or not _lobby.member_peer_ids.has(peer_id):
		return
	var lobby := _lobby
	lobby.member_peer_ids.erase(peer_id)
	_log("Player %d left lobby %s" % [peer_id, lobby])
	member_left.emit(lobby, peer_id)

	if lobby.member_peer_ids.is_empty():
		_lobby = null
		_log("Lobby %s closed" % lobby.name)
		lobby_closed.emit(lobby)
	elif lobby.owner_peer_id == peer_id:
		lobby.owner_peer_id = lobby.member_peer_ids[0]


func _result(error: LobbyService.LobbyError, reason: String, lobby: LobbyInfo = null) -> Dictionary:
	return {"error": error, "reason": reason, "lobby": lobby}


func _log(text: String) -> void:
	print("[LobbyServer] " + text)
