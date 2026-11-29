class_name LobbyInfo
extends RefCounted
## What a client knows about a lobby. Sent over the network as a Dictionary.
##
## The id is a String so it can later hold a Steam lobby id (a 64-bit number).

var id: String = ""
var name: String = ""
var owner_peer_id: int = 0
var member_peer_ids: Array[int] = []
var max_players: int = 0


func get_player_count() -> int:
	return member_peer_ids.size()


func is_full() -> bool:
	return get_player_count() >= max_players


func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"owner_peer_id": owner_peer_id,
		"member_peer_ids": member_peer_ids,
		"max_players": max_players,
	}


static func from_dict(data: Dictionary) -> LobbyInfo:
	var info := LobbyInfo.new()
	info.id = str(data.get("id", ""))
	info.name = str(data.get("name", ""))
	info.owner_peer_id = int(data.get("owner_peer_id", 0))
	info.member_peer_ids.assign(data.get("member_peer_ids", []))
	info.max_players = int(data.get("max_players", 0))
	return info


func _to_string() -> String:
	return "%s (%d/%d)" % [name, get_player_count(), max_players]
