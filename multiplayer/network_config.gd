class_name NetworkConfig
## Where the dedicated server lives and how many players it accepts.
##
## Defaults come from Project Settings > arena/network/* (enable "Advanced
## Settings" to see them). They can be set per build with feature overrides,
## e.g. `arena/network/server_address.release`, and overridden at launch with
## `--address=`, `--port=` and `--max-players=`.

const SETTING_SERVER_ADDRESS := "arena/network/server_address"
const SETTING_SERVER_PORT := "arena/network/server_port"
const SETTING_MAX_PLAYERS := "arena/network/max_players"

const DEFAULT_SERVER_ADDRESS := "127.0.0.1"
const DEFAULT_SERVER_PORT := 7777
const DEFAULT_MAX_PLAYERS := 3


## Address clients connect to.
static func get_server_address() -> String:
	var configured := str(ProjectSettings.get_setting(SETTING_SERVER_ADDRESS, DEFAULT_SERVER_ADDRESS))
	return LaunchArgs.get_value("address", configured)


## Port the server listens on and clients connect to.
static func get_server_port() -> int:
	var configured := int(ProjectSettings.get_setting(SETTING_SERVER_PORT, DEFAULT_SERVER_PORT))
	var value := LaunchArgs.get_value("port", str(configured))
	return value.to_int() if value.is_valid_int() else configured


## Players allowed in one lobby (one server process hosts one lobby).
static func get_max_players() -> int:
	var configured := int(ProjectSettings.get_setting(SETTING_MAX_PLAYERS, DEFAULT_MAX_PLAYERS))
	var value := LaunchArgs.get_value("max-players", str(configured))
	return value.to_int() if value.is_valid_int() else configured


## Testing only: extra round-trip delay a client adds to its own traffic,
## from `--fake-lag=<ms>`. 0 = off.
static func get_fake_lag_ms() -> int:
	var value := LaunchArgs.get_value("fake-lag", "0")
	return maxi(value.to_int(), 0) if value.is_valid_int() else 0
