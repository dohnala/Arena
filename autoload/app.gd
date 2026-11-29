extends Node
## Autoload "App": things that apply to every scene.
##
## - Decides at startup whether this process is the dedicated server or a client.
## - Esc (the "quit_game" action) quits from any scene.
## - Quitting closes the network connection first, so the server sees the
##   player leave right away instead of waiting for a timeout.

enum Mode { CLIENT, DEDICATED_SERVER }

var mode: Mode = Mode.CLIENT
## The way into a match (connect, lobby, load arena). Only set on clients.
var client_session: ClientSession = null


func _init() -> void:
	# Exported with the "Dedicated Server" export mode, or launched with --server
	# (for running the server from the editor).
	if OS.has_feature("dedicated_server") or LaunchArgs.has_flag("server"):
		mode = Mode.DEDICATED_SERVER


func _ready() -> void:
	# Keep handling Esc even if the game is ever paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Run our own shutdown when the window's close button is pressed.
	get_tree().auto_accept_quit = false
	print("[App] %s, starting as %s" % [GameInfo.get_version_text(), "dedicated server" if is_dedicated_server() else "client"])
	# Deferred so the Network autoload (added after App) is ready first.
	if is_dedicated_server():
		add_child.call_deferred(DedicatedServer.new())
	else:
		client_session = ClientSession.new()
		add_child.call_deferred(client_session)


func is_dedicated_server() -> bool:
	return mode == Mode.DEDICATED_SERVER


## Quits the game cleanly from anywhere.
func quit() -> void:
	_close_connection()
	get_tree().quit()


func _input(event: InputEvent) -> void:
	# _input (not _unhandled_input) so focused UI controls can't swallow Esc.
	if event.is_action_pressed("quit_game"):
		get_viewport().set_input_as_handled()
		quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()


func _close_connection() -> void:
	Network.disconnect_from_server()
