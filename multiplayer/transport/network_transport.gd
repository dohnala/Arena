class_name NetworkTransport
extends RefCounted
## Creates the MultiplayerPeer the game talks through.
##
## Everything above this layer (Network, lobbies, spawning, sync) only sees a
## MultiplayerPeer, so switching from ENet to Steam later means adding another
## transport (e.g. SteamTransport using GodotSteam's SteamMultiplayerPeer)
## without touching game code.

## Human-readable reason the last create_* call failed.
var last_error: String = ""


## Short name for logs, e.g. "ENet".
func get_transport_name() -> String:
	return "Base"


## Starts connecting to a server. Returns null (and sets last_error) on failure.
func create_client(_address: String, _port: int) -> MultiplayerPeer:
	last_error = "create_client() is not implemented by this transport"
	return null


## Starts listening for clients. Returns null (and sets last_error) on failure.
func create_server(_port: int, _max_clients: int) -> MultiplayerPeer:
	last_error = "create_server() is not implemented by this transport"
	return null


## Round-trip time to `peer_id` over `peer` in milliseconds, or -1 if unknown.
func get_round_trip_ms(_peer: MultiplayerPeer, _peer_id: int) -> int:
	return -1
