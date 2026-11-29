class_name LobbyService
extends Node
## Client-side lobby API: find, create, join and leave lobbies.
##
## The game only talks to this interface. ServerLobbyService implements it by
## asking the dedicated server; a SteamLobbyService can implement it later with
## Steam lobbies (friends, invites) without changing the code that uses it.

## Answer to request_lobby_list().
@warning_ignore("unused_signal")
signal lobbies_found(lobbies: Array[LobbyInfo])
## We are in a lobby, either one we created (`created` = true) or joined.
@warning_ignore("unused_signal")
signal lobby_joined(lobby: LobbyInfo, created: bool)
## A create / join / list request failed.
@warning_ignore("unused_signal")
signal lobby_failed(error: LobbyError, reason: String)

enum LobbyError {
	NONE,
	NOT_CONNECTED,     ## No connection to the lobby backend.
	TIMEOUT,           ## The backend did not answer in time.
	BUSY,              ## Another request is still waiting for an answer.
	NOT_FOUND,         ## The lobby no longer exists.
	FULL,              ## The lobby has no free slot.
	ALREADY_EXISTS,    ## This server can host only one lobby and has one.
	ALREADY_IN_LOBBY,  ## Leave the current lobby first.
}

## The lobby we are in, or null.
var current_lobby: LobbyInfo = null


func request_lobby_list() -> void:
	push_error("LobbyService.request_lobby_list() is not implemented")


func create_lobby() -> void:
	push_error("LobbyService.create_lobby() is not implemented")


func join_lobby(_lobby_id: String) -> void:
	push_error("LobbyService.join_lobby() is not implemented")


func leave_lobby() -> void:
	current_lobby = null


## Forgets lobby state and pending requests. Called by Network whenever the
## connection closes.
func reset() -> void:
	current_lobby = null
