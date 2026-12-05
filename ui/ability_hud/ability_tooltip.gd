class_name AbilityTooltip
extends Control
## Tooltip for one ability of the HUD (see AbilityHud): a gold-framed slate
## panel (9-sliced, so it grows to fit the text) with the ability's icon in
## its diamond frame on the left edge, its name, a short description with the
## numbers in bold, and a stat line under it (cooldown or attack speed).
##
## Sizes are in the HUD's texture pixels, like the rest of the HUD.

const PANEL := preload("res://assets/ui/hud/tooltip_frame.png")
const FONT := preload("res://assets/fonts/AlegreyaSansSC-ExtraBold.ttf")
const STAT_ICONS := {
	&"cooldown": preload("res://assets/ui/hud/stat_cooldown.png"),
	&"attack_speed": preload("res://assets/ui/hud/stat_attack_speed.png"),
}
## The panel texture's border and corners (texture pixels), kept unstretched.
const PANEL_MARGIN := 64
## Width of the description's lines: wide enough for two lines at most.
const TEXT_WIDTH := 1120.0
## The diamond's size; it sits as far from the panel's left edge as from its
## top and bottom.
const DIAMOND_SIZE := 220.0
## Space between the diamond and the text.
const DIAMOND_GAP := 40.0
## Space around the text inside the panel (left: see _layout()).
const PADDING_RIGHT := 64.0
const PADDING_Y := 46.0
## Space between the name, the description and the stat line.
const ROW_GAP := 16
const NAME_COLOR := Color(0.96, 0.9, 0.78)
## The description's: a muted parchment tan.
const TEXT_COLOR := Color(0.78, 0.69, 0.55)
const BOLD_COLOR := Color(1.0, 0.96, 0.88)
const OUTLINE_COLOR := Color(0.05, 0.03, 0.03)

var _panel: PanelContainer
var _style: StyleBoxTexture
## The ExtraBold face thinned down to a regular weight.
var _regular: FontVariation
var _name: Label
var _description: RichTextLabel
var _stat: HBoxContainer
var _stat_icon: TextureRect
var _stat_label: Label
var _stat_value: Label
var _icon: TextureRect
var _icon_material: ShaderMaterial


func _init(icon_frame: Texture2D, icon_shader: Shader) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_regular = FontVariation.new()
	_regular.base_font = FONT
	_regular.variation_embolden = -0.55

	var style := StyleBoxTexture.new()
	_style = style
	style.texture = PANEL
	style.set_texture_margin_all(PANEL_MARGIN)
	style.content_margin_left = DIAMOND_SIZE + DIAMOND_GAP
	style.content_margin_right = PADDING_RIGHT
	style.content_margin_top = PADDING_Y
	style.content_margin_bottom = PADDING_Y
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", style)
	_panel.custom_minimum_size.y = DIAMOND_SIZE + 2 * PADDING_Y
	add_child(_panel)

	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", ROW_GAP)
	_panel.add_child(rows)

	_name = _make_label(68, NAME_COLOR, FONT)
	rows.add_child(_name)

	_description = RichTextLabel.new()
	_description.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_description.bbcode_enabled = true
	_description.fit_content = true
	_description.scroll_active = false
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size.x = TEXT_WIDTH
	# The numbers ([b]) in the ExtraBold face itself.
	_description.add_theme_font_override("normal_font", _regular)
	_description.add_theme_font_override("bold_font", FONT)
	for kind in ["normal_font_size", "bold_font_size"]:
		_description.add_theme_font_size_override(kind, 42)
	_description.add_theme_color_override("default_color", TEXT_COLOR)
	_description.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	_description.add_theme_constant_override("outline_size", 6)
	rows.add_child(_description)

	_stat = HBoxContainer.new()
	_stat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stat.add_theme_constant_override("separation", 14)
	rows.add_child(_stat)
	_stat_icon = TextureRect.new()
	_stat_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stat_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stat_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_stat_icon.custom_minimum_size = Vector2(50, 50)
	_stat.add_child(_stat_icon)
	_stat_label = _make_label(42, NAME_COLOR, _regular)
	_stat.add_child(_stat_label)
	_stat_value = _make_label(42, NAME_COLOR, _regular)
	_stat.add_child(_stat_value)

	# The ability's icon in its diamond, on the panel's left.
	_icon_material = ShaderMaterial.new()
	_icon_material.shader = icon_shader
	_icon = TextureRect.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.size = Vector2.ONE * DIAMOND_SIZE
	_icon.material = _icon_material
	add_child(_icon)
	var frame := TextureRect.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.texture = icon_frame
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.size = Vector2.ONE * DIAMOND_SIZE
	_icon.add_child(frame)


func _make_label(font_size: int, color: Color, font: Font) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", 10)
	return label


## Shows an ability. `description`: BBCode, numbers in [b]. `stat`: a key of
## STAT_ICONS, or empty for no stat line, with its `stat_text` (e.g.
## "Cooldown:"), `stat_value` and the value's colour.
func show_ability(icon: Texture2D, zoom: float, offset: Vector2, title: String, description: String,
		stat: StringName, stat_text: String, stat_value: String, value_color: Color) -> void:
	_icon.texture = icon
	_icon_material.set_shader_parameter("zoom", zoom)
	_icon_material.set_shader_parameter("offset", offset)
	_name.text = title
	_description.text = description.replace("[b]", "[b][color=#%s]" % BOLD_COLOR.to_html(false)).replace("[/b]", "[/color][/b]")
	_stat.visible = stat != &""
	if _stat.visible:
		_stat_icon.texture = STAT_ICONS[stat]
		_stat_label.text = stat_text
		_stat_value.text = stat_value
		_stat_value.add_theme_color_override("font_color", value_color)
	_panel.reset_size()
	_layout.call_deferred()


func _layout() -> void:
	# The height doesn't depend on the left margin (the text's width is
	# fixed), so the diamond gets the same space on its left as above and
	# below it, and the text starts DIAMOND_GAP after it.
	_panel.reset_size()
	var padding := (_panel.size.y - DIAMOND_SIZE) / 2
	_style.content_margin_left = padding + DIAMOND_SIZE + DIAMOND_GAP
	_panel.reset_size()
	size = _panel.size
	_icon.position = Vector2(padding, padding)
