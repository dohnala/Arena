class_name LaunchArgs
## Reads options passed on the command line, e.g. `--server` or `--port=7777`.
##
## Looks at both Godot's own arguments and user arguments (the ones after `--`),
## so options work the same in an exported build, from a .bat file and from the
## editor's "Debug > Customize Run Instances" launch arguments.


## True when the flag is present, e.g. has_flag("server") for `--server`.
static func has_flag(flag_name: String) -> bool:
	var flag := "--" + flag_name
	for arg in _all_args():
		if arg == flag or arg.begins_with(flag + "="):
			return true
	return false


## The value of `--name=value`, or `default` when it is not given.
static func get_value(option_name: String, default: String = "") -> String:
	var prefix := "--" + option_name + "="
	for arg in _all_args():
		if arg.begins_with(prefix):
			return arg.substr(prefix.length())
	return default


static func _all_args() -> PackedStringArray:
	var args := OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	return args
