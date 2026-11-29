class_name PlayerSpawner
extends MultiplayerSpawner
## Spawns one Player per peer in the arena and removes it when they leave.
##
## Server: a client's player is created once that client reports its arena is
## loaded (client_ready). Each player's synchronizer is only visible to ready
## clients, so nobody receives spawns before their arena exists. The
## MultiplayerSpawner then creates / removes the players on every client.
## Offline (running main.tscn alone in the editor): spawns player 1 for us.

## A player appeared (on any machine). `is_local` = it's this machine's player.
signal player_added(player: Player, is_local: bool)

const PLAYER_SCENE := "res://characters/player/player.tscn"

## Players start on a circle around the arena centre, one spot per color slot.
@export var spawn_center := Vector3(0, 1, 0)
@export var spawn_radius := 3.0

## Server: peers whose arena is loaded and who may receive spawns.
var _ready_peers: Dictionary[int, bool] = {}


func _ready() -> void:
	add_spawnable_scene(PLAYER_SCENE)
	spawned.connect(_on_spawned)
	despawned.connect(func(node: Node) -> void: print("[PlayerSpawner] Player %s left" % node.name))

	if not Network.is_online():
		_start_offline()
	elif multiplayer.is_server():
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	else:
		_rpc_client_ready.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)


func _start_offline() -> void:
	if not OS.has_feature("editor"):
		# Exported games only play online.
		get_tree().change_scene_to_file.call_deferred(GameScenes.CONNECTION_SCREEN)
		return
	print("[PlayerSpawner] Offline test: spawning the local player")
	_spawn_player(multiplayer.get_unique_id())


## Client → server: my arena is loaded, send me the players.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if _ready_peers.has(peer_id) or not _is_in_lobby(peer_id):
		return
	_ready_peers[peer_id] = true
	_spawn_player(peer_id)
	# Existing players become visible to the new peer (spawned on its side).
	for player in _get_players():
		player.get_node("ServerSync").update_visibility()


func _spawn_player(peer_id: int) -> void:
	var player: Player = (load(PLAYER_SCENE) as PackedScene).instantiate()
	player.name = str(peer_id)
	player.color_index = _free_color_index()
	var angle := TAU * player.color_index / PlayerColors.PALETTE.size()
	player.position = spawn_center + Vector3(sin(angle), 0, cos(angle)) * spawn_radius
	player.get_node("ServerSync").add_visibility_filter(_is_peer_ready)
	get_node(spawn_path).add_child(player, true)
	print("[PlayerSpawner] Spawned player %d with color %d" % [peer_id, player.color_index])
	_on_spawned(player)


func _on_peer_disconnected(peer_id: int) -> void:
	_ready_peers.erase(peer_id)
	var player := get_node(spawn_path).get_node_or_null(str(peer_id))
	if player:
		# The spawner removes it on every client too.
		player.queue_free()
		print("[PlayerSpawner] Removed player %d" % peer_id)


## Called for players we spawned and, on clients, for players the server spawned.
func _on_spawned(node: Node) -> void:
	var player := node as Player
	if player:
		if not multiplayer.is_server():
			print("[PlayerSpawner] Player %s appeared%s" % [player.name, " (me)" if player.is_local() else ""])
		player_added.emit(player, player.is_local())


func _is_peer_ready(peer_id: int) -> bool:
	return _ready_peers.has(peer_id)


func _is_in_lobby(peer_id: int) -> bool:
	var lobby_server := (Network.lobby as ServerLobbyService).lobby_server
	var lobby := lobby_server.get_lobby() if lobby_server else null
	return lobby != null and lobby.member_peer_ids.has(peer_id)


func _free_color_index() -> int:
	var used := {}
	for player in _get_players():
		used[player.color_index] = true
	for i in PlayerColors.PALETTE.size():
		if not used.has(i):
			return i
	return 0


func _get_players() -> Array[Player]:
	var players: Array[Player] = []
	for child in get_node(spawn_path).get_children():
		if child is Player and not child.is_queued_for_deletion():
			players.append(child)
	return players
