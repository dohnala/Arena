class_name EnemySpawner
extends Node3D
## Brings enemies into the fight in waves: after first_wave s, and then
## every `interval` s while there are players in the arena, up to per_wave
## enemies appear at its spawn points (its Marker3D children, turned the
## way the enemy should face), as long as there are fewer than max_alive
## enemies (the level's own included). Each spawned enemy first burns a
## rift into the floor for `telegraph` s, then rises out of it (see
## TempleHusk.spawned). Points close to a player or another enemy are
## skipped.
##
## Server-authoritative: the server picks the waves; a MultiplayerSpawner
## (made here, on every machine) creates the enemies on the clients. Each
## enemy reaches only peers whose player is in the arena (their arena is
## loaded), late joiners included; its own updates (TempleHusk._audience())
## wait a moment more, until the peer surely has it.

const HUSK_SCENE := preload("res://enemies/temple_husk/temple_husk.tscn")
## How long (ms) after a peer could first get a spawned enemy before that
## enemy sends it updates (its spawn arrives first).
const GRACE_MSEC := 400

## Spawns waves (server); off: none.
@export var enabled := true
## The enemy it spawns.
@export var enemy_scene: PackedScene = HUSK_SCENE
## Seconds from the first player in the arena to the first wave, and
## between waves.
@export var first_wave := 6.0
@export var interval := 18.0
## Enemies per wave, and the most alive at once (spawned or not).
@export var per_wave := 2
@export var max_alive := 8
## How long (s) an enemy's rift burns before it rises.
@export var telegraph := 1.5
## Points nearer (m) than this to a player or another enemy are skipped.
@export var clearance := 3.0

var _points: Array[Marker3D] = []
var _spawned_root: Node3D
var _replicator: MultiplayerSpawner
var _next_wave := 0.0
var _made := 0
## Server: peers whose player is in the arena, and since when (msec).
var _peers_since: Dictionary[int, int] = {}


func _ready() -> void:
	for child in get_children():
		if child is Marker3D:
			_points.append(child)
	_spawned_root = Node3D.new()
	_spawned_root.name = "Spawned"
	add_child(_spawned_root)
	_replicator = MultiplayerSpawner.new()
	_replicator.name = "Replicator"
	_replicator.spawn_path = NodePath("../Spawned")
	_replicator.spawn_function = _build
	add_child(_replicator)
	_next_wave = first_wave
	if multiplayer.is_server():
		get_tree().node_added.connect(_on_node_added)
		multiplayer.peer_disconnected.connect(func(peer: int) -> void: _peers_since.erase(peer))
	else:
		set_physics_process(false)


func _physics_process(delta: float) -> void:
	if not enabled or _points.is_empty() or get_tree().get_nodes_in_group(Player.GROUP).is_empty():
		return
	_next_wave -= delta
	if _next_wave > 0.0:
		return
	_next_wave = interval
	_wave()


## Server: spawns a wave (as many as fit under max_alive).
func _wave() -> void:
	var count := mini(per_wave, max_alive - _alive())
	var points := _points.duplicate()
	points.shuffle()
	for point: Marker3D in points:
		if count <= 0:
			break
		if not _clear(point.global_position):
			continue
		count -= 1
		_made += 1
		var data := [_made, point.global_position, point.global_rotation.y]
		if Network.is_online():
			_replicator.spawn(data)
		else:
			_spawned_root.add_child(_build(data))


## Enemies alive now: in the fight, or still rising.
func _alive() -> int:
	var alive := get_tree().get_nodes_in_group(AttackTargeting.ENEMY_GROUP).size()
	for enemy in _spawned_root.get_children():
		if not enemy.is_dead and not enemy.is_in_group(AttackTargeting.ENEMY_GROUP):
			alive += 1
	return alive


## Whether nobody stands within `clearance` of `at`.
func _clear(at: Vector3) -> bool:
	var bodies := get_tree().get_nodes_in_group(Player.GROUP) + _spawned_root.get_children()
	bodies += get_tree().get_nodes_in_group(AttackTargeting.ENEMY_GROUP)
	for body: Node3D in bodies:
		var offset := body.global_position - at
		offset.y = 0.0
		if offset.length() < clearance:
			return false
	return true


## Makes spawn number data[0] at data[1] facing data[2] (yaw), on every
## machine (the MultiplayerSpawner calls it on the clients).
func _build(data: Array) -> Node:
	var enemy := enemy_scene.instantiate() as Node3D
	enemy.name = "Spawned%d" % data[0]
	enemy.position = data[1]
	enemy.rotation.y = data[2]
	enemy.spawned = true
	enemy.emerge_after = telegraph
	# Its place, and how long its rift has still to burn, as they are when a
	# peer gets it (a late joiner gets it where it is now, already risen).
	var config := SceneReplicationConfig.new()
	for property: NodePath in [^".:position", ^".:rotation", ^".:emerge_after"]:
		config.add_property(property)
		config.property_set_spawn(property, true)
		config.property_set_replication_mode(property, SceneReplicationConfig.REPLICATION_MODE_NEVER)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "SpawnSync"
	sync.replication_config = config
	enemy.add_child(sync)
	if multiplayer.is_server():
		sync.add_visibility_filter(func(peer: int) -> bool: return _peers_since.has(peer))
		enemy.hears = _hears.bind(Time.get_ticks_msec())
	return enemy


## Server: whether a peer has surely got an enemy spawned at `born` (msec).
func _hears(peer: int, born: int) -> bool:
	if not _peers_since.has(peer):
		return false
	return Time.get_ticks_msec() - maxi(_peers_since[peer], born) >= GRACE_MSEC


func _on_node_added(node: Node) -> void:
	if node is Player:
		_player_joined.call_deferred(node)


## Server: a player is in the arena: its peer gets the spawned enemies.
func _player_joined(player: Player) -> void:
	var peer := player.get_peer_id()
	if peer == multiplayer.get_unique_id() or _peers_since.has(peer):
		return
	_peers_since[peer] = Time.get_ticks_msec()
	for enemy in _spawned_root.get_children():
		enemy.get_node("SpawnSync").update_visibility(peer)
