extends CanvasLayer
## The local player's abilities at the bottom centre of the screen: a diamond
## frame per ability on a stone slab with red drapes, each with its icon and
## the button it's on underneath (keyboard / mouse, or PlayStation-style
## gamepad buttons, whichever the player used last).
##
## Cooldowns: the icon goes dark and a gold bar fills clockwise around the
## inside of the frame (ability_icon.gdshader) with the seconds left in the
## middle; the icon flashes when it's ready again. Pressing an ability gives
## its slot a small bounce, or a shake while it's still on cooldown.
##
## Every position below is in texture pixels (the textures are drawn at 2x for
## sharp scaling); hud_scale sizes the whole thing on screen.

const FONT := preload("res://assets/fonts/AlegreyaSansSC-ExtraBold.ttf")
const BACKPLATE := preload("res://assets/ui/hud/ability_backplate.png")
const FRAME := preload("res://assets/ui/hud/ability_frame.png")
const PLAQUE := preload("res://assets/ui/hud/key_plaque.png")
const ICON_SHADER := preload("res://ui/ability_hud/ability_icon.gdshader")

## The abilities, left to right. `cooldown_left` / `cooldown`: the Player
## properties with the seconds still to go and the full cooldown (empty when
## the ability has none). `zoom` / `offset`: how the icon painting is fitted
## into the diamond (see ability_icon.gdshader).
const ABILITIES := [
	{"action": "attack_charge", "icon": preload("res://assets/ui/hud/warrior_attack_charge.png"),
		"cooldown_left": "charge_cooldown_left", "cooldown": "charge_cooldown", "zoom": 1.6, "offset": Vector2.ZERO},
	{"action": "attack_primary", "icon": preload("res://assets/ui/hud/warrior_attack_primary.png"),
		"cooldown_left": "", "cooldown": "", "zoom": 1.6, "offset": Vector2.ZERO},
	{"action": "attack_special", "icon": preload("res://assets/ui/hud/warrior_attack_special.png"),
		"cooldown_left": "", "cooldown": "", "zoom": 1.6, "offset": Vector2.ZERO},
	{"action": "dash", "icon": preload("res://assets/ui/hud/warrior_dash.png"),
		"cooldown_left": "dash_cooldown_left", "cooldown": "dash_cooldown", "zoom": 1.6, "offset": Vector2.ZERO},
]

## Slot centres along the slab, and how high the diamonds sit: their centre
## this far below the slab's top edge. (The slab's three drapes were painted
## for three slots at 330, 615 and 900; four are spread evenly for now.)
const SLOT_X := [190.0, 477.0, 763.0, 1050.0]
const SLOT_Y := 20.0
## The button plaque's centre, below the diamond's centre.
const PLAQUE_Y := 132.0
const PLAQUE_MIN_WIDTH := 150.0
const PLAQUE_PADDING := 74.0
const TEXT_COLOR := Color(0.96, 0.9, 0.78)
const OUTLINE_COLOR := Color(0.05, 0.03, 0.03)

## On-screen size (texture pixels to screen pixels).
@export var hud_scale := 0.45
## Distance from the bottom of the screen.
@export var margin := 12.0
## Cooldown bar and the seconds left on it.
@export var cooldown_bar_color := Color(0.25, 0.9, 0.75)
@export var cooldown_text_color := Color(1.0, 0.32, 0.26)

var _player: Player
var _player_input: PlayerInput
var _using_mouse := true
var _root: Control
var _slots: Array[Slot] = []


func _init() -> void:
	layer = 80
	visible = false
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_root.size = BACKPLATE.get_size()
	add_child(_root)

	var backplate := TextureRect.new()
	backplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backplate.texture = BACKPLATE
	_root.add_child(backplate)

	for i in ABILITIES.size():
		var slot := Slot.new(ABILITIES[i])
		slot.position = Vector2(SLOT_X[i], SLOT_Y) - slot.size / 2
		_root.add_child(slot)
		_slots.append(slot)



func _ready() -> void:
	for slot in _slots:
		slot.set_cooldown_colors(cooldown_bar_color, cooldown_text_color)

## Shows `player`'s abilities from now on.
func set_player(player: Player) -> void:
	if _player_input and _player_input.using_mouse_changed.is_connected(_on_using_mouse_changed):
		_player_input.using_mouse_changed.disconnect(_on_using_mouse_changed)
	_player = player
	_player_input = player.get_node_or_null("PlayerInput") as PlayerInput if player else null
	visible = player != null
	if _player_input:
		_player_input.using_mouse_changed.connect(_on_using_mouse_changed)
		_using_mouse = _player_input.is_using_mouse()
	_update_bindings()


func _on_using_mouse_changed(using_mouse: bool) -> void:
	_using_mouse = using_mouse
	_update_bindings()


func _update_bindings() -> void:
	for slot in _slots:
		slot.show_binding(_using_mouse)


func _input(event: InputEvent) -> void:
	if not visible or event.is_echo():
		return
	for slot in _slots:
		if event.is_action_pressed(slot.action):
			slot.pressed()


func _process(_delta: float) -> void:
	if not visible or _player == null or not is_instance_valid(_player):
		return
	for slot in _slots:
		slot.update_cooldown(_player)
	var screen := get_viewport().get_visible_rect().size
	_root.scale = Vector2.ONE * hud_scale
	_root.position = Vector2((screen.x - _root.size.x * hud_scale) / 2,
			screen.y - margin - _root.size.y * hud_scale)


## One ability: icon, frame, seconds left and the button plaque below.
class Slot extends Control:
	var action: String
	var _cooldown_left_property: String
	var _cooldown_property: String
	var _material: ShaderMaterial
	var _seconds: Label
	var _plaque: NinePatchRect
	var _key_label: Label
	var _glyph: Glyph
	var _was_cooling := false
	var _flash := 0.0:
		set(value):
			_flash = value
			_material.set_shader_parameter("flash", value)
	var _tween: Tween

	func _init(ability: Dictionary) -> void:
		action = ability.action
		_cooldown_left_property = ability.cooldown_left
		_cooldown_property = ability.cooldown
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = FRAME.get_size()
		pivot_offset = size / 2

		_material = ShaderMaterial.new()
		_material.shader = ICON_SHADER
		_material.set_shader_parameter("zoom", ability.zoom)
		_material.set_shader_parameter("offset", ability.offset)
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = ability.icon
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.size = size
		icon.material = _material
		add_child(icon)

		var frame := TextureRect.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.texture = FRAME
		add_child(frame)

		_seconds = _make_label(64)
		_seconds.size = size
		_seconds.visible = false
		add_child(_seconds)

		_plaque = NinePatchRect.new()
		_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plaque.texture = PLAQUE
		_plaque.patch_margin_left = 42
		_plaque.patch_margin_right = 42
		_plaque.size = Vector2(PLAQUE_MIN_WIDTH, PLAQUE.get_height())
		add_child(_plaque)
		_key_label = _make_label(42)
		_plaque.add_child(_key_label)
		_glyph = Glyph.new()
		_plaque.add_child(_glyph)

	func _make_label(font_size: int) -> Label:
		var label := Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", font_size)
		label.add_theme_color_override("font_color", TEXT_COLOR)
		label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
		label.add_theme_constant_override("outline_size", 12)
		return label

	## Shows the keyboard / mouse button, or the gamepad one.
	func show_binding(using_mouse: bool) -> void:
		var text := ""
		var glyph := -1
		for event in InputMap.action_get_events(action):
			if using_mouse and event is InputEventKey:
				text = _key_name(event)
			elif using_mouse and event is InputEventMouseButton:
				text = {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB"}.get(
						event.button_index, "Mouse %d" % event.button_index)
			elif not using_mouse and event is InputEventJoypadButton:
				if event.button_index <= JOY_BUTTON_Y:
					glyph = event.button_index
				else:
					text = Glyph.button_name(event.button_index)
			elif not using_mouse and event is InputEventJoypadMotion:
				text = {JOY_AXIS_TRIGGER_LEFT: "L2", JOY_AXIS_TRIGGER_RIGHT: "R2"}.get(event.axis, "Stick")
			if text != "" or glyph >= 0:
				break
		_key_label.text = text
		_key_label.visible = glyph < 0
		_glyph.button = glyph
		_glyph.visible = glyph >= 0
		var content := _glyph.size.x if glyph >= 0 else _key_label.get_minimum_size().x
		_plaque.size.x = maxf(PLAQUE_MIN_WIDTH, content + PLAQUE_PADDING)
		_plaque.position = Vector2((size.x - _plaque.size.x) / 2, size.y / 2 + PLAQUE_Y - _plaque.size.y / 2)
		_key_label.size = _plaque.size
		_glyph.position = (_plaque.size - _glyph.size) / 2

	func _key_name(event: InputEventKey) -> String:
		var keycode := event.keycode
		if event.physical_keycode != KEY_NONE:
			# The key's label on this keyboard layout (not available headless).
			keycode = event.physical_keycode
			if DisplayServer.get_name() != "headless":
				keycode = DisplayServer.keyboard_get_keycode_from_physical(event.physical_keycode)
		return OS.get_keycode_string(keycode).to_upper()

	func update_cooldown(player: Player) -> void:
		var left := 0.0
		var total := 1.0
		if _cooldown_left_property != "":
			left = player.get(_cooldown_left_property)
			total = maxf(player.get(_cooldown_property), 0.001)
		set_cooldown(left, total)

	## Colours of the cooldown bar and the seconds left.
	func set_cooldown_colors(bar: Color, text: Color) -> void:
		_material.set_shader_parameter("bar_color", bar)
		_seconds.add_theme_color_override("font_color", text)

	## Shows `left` seconds of a `total`-second cooldown (0 = ready).
	func set_cooldown(left: float, total: float) -> void:
		var cooling := left > 0.0
		_material.set_shader_parameter("cooldown", clampf(left / total, 0.0, 1.0))
		_seconds.visible = cooling
		if cooling:
			# Whole seconds, rounded up: shows 1 until it's ready.
			_seconds.text = str(ceili(left))
		elif _was_cooling:
			_ready_flash()
		_was_cooling = cooling

	func is_cooling() -> bool:
		return _was_cooling

	## The ability's button was pressed: a bounce, or a shake when it's not ready.
	func pressed() -> void:
		if _tween:
			_tween.kill()
		scale = Vector2.ONE
		rotation = 0.0
		_tween = create_tween()
		if is_cooling():
			for angle in [0.06, -0.05, 0.03, 0.0]:
				_tween.tween_property(self, "rotation", angle, 0.04)
		else:
			_tween.tween_property(self, "scale", Vector2.ONE * 0.9, 0.05)
			_tween.tween_property(self, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _ready_flash() -> void:
		var tween := create_tween()
		_flash = 1.0
		tween.tween_property(self, "_flash", 0.0, 0.3)
		var pop := create_tween()
		pop.tween_property(self, "scale", Vector2.ONE * 1.08, 0.08)
		pop.tween_property(self, "scale", Vector2.ONE, 0.2).set_ease(Tween.EASE_OUT)


## A PlayStation-style face button: a dark disc with the cross, circle, square
## or triangle on it in its usual colour.
class Glyph extends Control:
	const RADIUS := 28.0
	var button := -1:
		set(value):
			button = value
			queue_redraw()

	static func button_name(index: int) -> String:
		return {
			JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
			JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
			JOY_BUTTON_BACK: "CREATE", JOY_BUTTON_START: "OPTIONS",
			JOY_BUTTON_DPAD_UP: "UP", JOY_BUTTON_DPAD_DOWN: "DOWN",
			JOY_BUTTON_DPAD_LEFT: "LEFT", JOY_BUTTON_DPAD_RIGHT: "RIGHT",
		}.get(index, "BTN %d" % index)

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2.ONE * (RADIUS * 2 + 4)

	func _draw() -> void:
		var c := size / 2
		draw_circle(c, RADIUS + 2, OUTLINE_COLOR, true, -1.0, true)
		draw_circle(c, RADIUS, Color(0.16, 0.13, 0.12), true, -1.0, true)
		draw_arc(c, RADIUS, 0, TAU, 48, Color(0.55, 0.45, 0.3), 2.5, true)
		var s := RADIUS * 0.48
		var width := 5.0
		match button:
			JOY_BUTTON_A:  # Cross
				var color := Color(0.49, 0.66, 0.9)
				draw_line(c + Vector2(-s, -s), c + Vector2(s, s), color, width, true)
				draw_line(c + Vector2(-s, s), c + Vector2(s, -s), color, width, true)
			JOY_BUTTON_B:  # Circle
				draw_arc(c, s, 0, TAU, 32, Color(0.9, 0.39, 0.42), width, true)
			JOY_BUTTON_X:  # Square
				draw_rect(Rect2(c - Vector2(s, s) * 0.85, Vector2(s, s) * 1.7), Color(0.85, 0.54, 0.75), false, width)
			JOY_BUTTON_Y:  # Triangle
				var color := Color(0.26, 0.76, 0.65)
				var top := c + Vector2(0, -s * 1.05)
				var right := c + Vector2(s * 1.05, s * 0.7)
				var left := c + Vector2(-s * 1.05, s * 0.7)
				draw_polyline(PackedVector2Array([top, right, left, top]), color, width, true)
