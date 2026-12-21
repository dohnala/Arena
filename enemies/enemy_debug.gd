class_name EnemyDebug
extends RefCounted
## F4 toggles local poise bars and the shared blue stagger overlay.
## EnemyBody supplies the server's state on both offline and remote viewers.

## The key that turns the debug view on and off.
const TOGGLE_KEY := KEY_F4

## Hidden until requested on this viewer.
static var enabled := false


## Turns the debug view on or off on TOGGLE_KEY (once per press, whichever
## enemy gets the event first).
static func handle_input(event: InputEvent, viewport: Viewport) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == TOGGLE_KEY:
		enabled = not enabled
		viewport.set_input_as_handled()
		print("[EnemyDebug] %s" % ("on" if enabled else "off"))


static var _overlay: StandardMaterial3D


static func stagger_overlay() -> StandardMaterial3D:
	if not _overlay:
		_overlay = StandardMaterial3D.new()
		_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_overlay.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_overlay.albedo_color = Color(0.075, 0.225, 0.5)
	return _overlay
