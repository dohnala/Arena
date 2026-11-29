class_name ClientSession
extends Node
## The client's way into a match: connect → find a lobby → create or join it
## → load the arena. Reports each step through status_changed so the
## connection screen can show it, and brings the player back to that screen
## (and reconnects) if the connection drops during the game.
##
## Created by App on clients; reach it through App.client_session.
## A Steam version of this flow (lobby first, then connect to its host) can
## replace the steps here without changing the connection screen.

## Show `status` as the main message and `detail` below it.
signal status_changed(status: String, detail: String)
## The flow stopped; the player can retry with start().
signal failed(reason: String)

enum Step { IDLE, CONNECTING, FINDING_LOBBY, CREATING_LOBBY, JOINING_LOBBY, IN_GAME, FAILED }

## Rounds of "look for a lobby" when lobbies appear or vanish between requests.
const MAX_FIND_ROUNDS := 3

var step: Step = Step.IDLE

var _find_rounds := 0
## A message to show after coming back to the connection screen.
var _pending_notice := ""


func _ready() -> void:
	Network.retry_scheduled.connect(_on_retry_scheduled)
	Network.connected.connect(_on_connected)
	Network.connection_failed.connect(_on_connection_failed)
	Network.connection_lost.connect(_on_connection_lost)
	Network.lobby.lobbies_found.connect(_on_lobbies_found)
	Network.lobby.lobby_joined.connect(_on_lobby_joined)
	Network.lobby.lobby_failed.connect(_on_lobby_failed)


## Starts (or restarts after a failure) the way into a match.
func start() -> void:
	_find_rounds = 0
	var notice := _pending_notice
	_pending_notice = ""
	if Network.state == Network.State.CONNECTED:
		_find_lobby()
		return
	_set_step(Step.CONNECTING, "Connecting to the server...", notice)
	Network.connect_to_server()


func _find_lobby() -> void:
	_find_rounds += 1
	if _find_rounds > MAX_FIND_ROUNDS:
		_fail("Could not find or create a lobby. Please try again.")
		return
	_set_step(Step.FINDING_LOBBY, "Looking for a lobby...")
	Network.lobby.request_lobby_list()


func _on_retry_scheduled(next_attempt: int, max_attempts: int, delay: float) -> void:
	if step == Step.CONNECTING:
		_set_step(Step.CONNECTING, "Connecting to the server...",
			"No answer. Retrying in %d s (attempt %d of %d)" % [ceili(delay), next_attempt, max_attempts])


func _on_connected() -> void:
	if step == Step.CONNECTING:
		_find_lobby()


func _on_connection_failed(reason: String) -> void:
	if step == Step.CONNECTING:
		_fail(reason)


func _on_connection_lost(reason: String) -> void:
	if step == Step.IDLE or step == Step.FAILED:
		return
	_log("Connection lost: %s" % reason)
	_pending_notice = reason
	if step == Step.IN_GAME:
		# The connection screen calls start() again when it opens.
		step = Step.IDLE
		get_tree().change_scene_to_file(GameScenes.CONNECTION_SCREEN)
	else:
		start()


func _on_lobbies_found(lobbies: Array[LobbyInfo]) -> void:
	if step != Step.FINDING_LOBBY:
		return
	if lobbies.is_empty():
		_set_step(Step.CREATING_LOBBY, "Creating a new lobby...")
		Network.lobby.create_lobby()
		return
	for lobby in lobbies:
		if not lobby.is_full():
			_set_step(Step.JOINING_LOBBY, "Joining a lobby...", str(lobby))
			Network.lobby.join_lobby(lobby.id)
			return
	_fail("All lobbies are full. Please try again later.")


func _on_lobby_joined(lobby: LobbyInfo, created: bool) -> void:
	if step != Step.CREATING_LOBBY and step != Step.JOINING_LOBBY:
		return
	_log("%s lobby %s" % ["Created" if created else "Joined", lobby])
	_set_step(Step.IN_GAME, "Loading the arena...", str(lobby))
	get_tree().change_scene_to_file(GameScenes.ARENA)


func _on_lobby_failed(error: LobbyService.LobbyError, reason: String) -> void:
	if step != Step.FINDING_LOBBY and step != Step.CREATING_LOBBY and step != Step.JOINING_LOBBY:
		return
	match error:
		LobbyService.LobbyError.ALREADY_EXISTS, LobbyService.LobbyError.NOT_FOUND:
			# Someone else created the lobby first, or it closed meanwhile: look again.
			_log("Lobby changed while joining (%s), looking again" % reason)
			_find_lobby()
		_:
			_fail(reason)


func _fail(reason: String) -> void:
	_set_step(Step.FAILED, "Could not join a game", reason)
	failed.emit(reason)


func _set_step(new_step: Step, status: String, detail: String = "") -> void:
	step = new_step
	_log("%s %s" % [status, detail])
	status_changed.emit(status, detail)


func _log(text: String) -> void:
	print("[ClientSession] " + text)
