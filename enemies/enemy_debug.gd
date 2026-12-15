class_name EnemyDebug
extends RefCounted
## Debug view of enemies' combat state, for balancing: each enemy is tinted
## by what it is doing (see Tint). Off by default; F4 in game turns it on and
## off for every enemy (on this machine only). Enemies call handle_input()
## from _unhandled_input() and show their tint while `enabled`.

## What an enemy's tint shows, most important first.
enum Tint {
	NONE,
	## In an attack's wind-up that a hit would interrupt: hit it now.
	INTERRUPTIBLE,
	## Out of interrupts: its next attack (or this one) can't be stopped
	## until one of its attacks lands.
	UNSTOPPABLE,
	## Reeling from a hit (interrupted, or a heavy hit).
	STAGGERED,
}

## Colour of each Tint (alpha: how strongly it covers the model).
const COLORS := {
	Tint.INTERRUPTIBLE: Color(1.0, 0.85, 0.1, 0.45),
	Tint.UNSTOPPABLE: Color(1.0, 0.1, 0.1, 0.45),
	Tint.STAGGERED: Color(0.15, 0.45, 1.0, 0.5),
}
## The key that turns the debug view on and off.
const TOGGLE_KEY := KEY_F4

## Whether enemies show their tint.
static var enabled := false


## Turns the debug view on or off on TOGGLE_KEY (once per press, whichever
## enemy gets the event first).
static func handle_input(event: InputEvent, viewport: Viewport) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == TOGGLE_KEY:
		enabled = not enabled
		viewport.set_input_as_handled()
		print("[EnemyDebug] %s" % ("on" if enabled else "off"))


## The overlay material for `tint` (null for NONE), shared by all enemies.
static func overlay_for(tint: Tint) -> Material:
	if not COLORS.has(tint):
		return null
	if not _materials.has(tint):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		# Added on top, so the model's own detail shows through the colour.
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var color: Color = COLORS[tint]
		material.albedo_color = Color(color.r * color.a, color.g * color.a, color.b * color.a)
		_materials[tint] = material
	return _materials[tint]


static var _materials := {}
