class_name GameInfo
## The game's name and versions, in one place.
##
## - Game version: Project Settings > Application > Config > Version. Bump it
##   for each release.
## - Protocol version: bump PROTOCOL_VERSION whenever network messages or
##   synced data change in a way older builds can't understand.
## Clients and servers whose versions differ refuse to play together (Network).
## Protocol 36 adds the attacking enemy's hit sound path to Player._rpc_blood.
## Protocol 37 adds the landing Player.Impact to EnemyBody._rpc_wound.

## Protocol 38 adds the Warrior pain tier to Player._rpc_blood.
## Protocol 39 adds the Ravager aggro roar event for current viewers.
## Protocol 40 replaces the roar RPC with the synchronized Ravager roar clip.
## Protocol 41 delivers per-target damage numbers to the attacking player.
## Protocol 42 removes teammate blocking from server movement and client prediction.
## Protocol 43 stops predicted and authoritative Charges on first collision.
## Protocol 44 shortens Roll distance and duration for movement prediction.
## Protocol 45 appends the preserved combo step and post-roll window to simulation state.
## Protocol 46 replaces the enemy debug tint with its normalized poise.
## Protocol 47 appends stagger to the replicated Ravager clip list.
const PROTOCOL_VERSION := 47


static func get_game_name() -> String:
	return str(ProjectSettings.get_setting("application/config/name", "Arena"))


static func get_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))


## e.g. "Arena v0.1.0 · protocol 1"
static func get_version_text() -> String:
	return "%s v%s · protocol %d" % [get_game_name(), get_version(), PROTOCOL_VERSION]
