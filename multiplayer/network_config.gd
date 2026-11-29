class_name NetworkConfig
## Where the dedicated server lives and how many players it accepts.
##
## Defaults come from Project Settings > arena/network/* (enable "Advanced
## Settings" to see them) and can be overridden at launch with `--address=`,
## `--port=` and `--max-players=`.
##
## The address of the real (hosted) server is kept out of git: it lives in
## `network_local.cfg` in the project folder (git-ignored, see
## network_local.example.cfg). That file is packed into exported clients, and
## release builds connect to `release_server_address` from it. Editor runs and
## debug exports keep using the project setting (127.0.0.1).
##
## Address priority: --address= > network_local.cfg (release builds) > project setting.

const SETTING_SERVER_ADDRESS := "arena/network/server_address"
const SETTING_SERVER_PORT := "arena/network/server_port"
const SETTING_MAX_PLAYERS := "arena/network/max_players"

const DEFAULT_SERVER_ADDRESS := "127.0.0.1"
const DEFAULT_SERVER_PORT := 7777
const DEFAULT_MAX_PLAYERS := 3

## Local, git-ignored settings (see network_local.example.cfg).
const LOCAL_CONFIG_PATH := "res://network_local.cfg"
const LOCAL_SECTION := "network"


## Address clients connect to.
static func get_server_address() -> String:
	var configured := str(ProjectSettings.get_setting(SETTING_SERVER_ADDRESS, DEFAULT_SERVER_ADDRESS))
	if OS.has_feature("release"):
		var local_address := str(_get_local_value("release_server_address", "")).strip_edges()
		if not local_address.is_empty():
			configured = local_address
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


## A value from network_local.cfg, or `default` if the file or key is missing.
static func _get_local_value(key: String, default: Variant) -> Variant:
	if not FileAccess.file_exists(LOCAL_CONFIG_PATH):
		return default
	var config := ConfigFile.new()
	if config.load(LOCAL_CONFIG_PATH) != OK:
		push_warning("[NetworkConfig] Could not read %s" % LOCAL_CONFIG_PATH)
		return default
	return config.get_value(LOCAL_SECTION, key, default)
