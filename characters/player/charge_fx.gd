class_name ChargeFx
extends Node3D
## Charge stretches the blade smoke (graphite by default) along the aimed thrust.
## Legacy fire styles retain their original effects. With use_embers, wisps start at the
## fiery point ahead of the tip and part to both sides as the player rushes
## through them, flowing around the sword and body like air, burning out
## into smoke. Otherwise one card laid along
## the blade, its point at the tip and its tongues streaming back past the
## hand, turned around the blade to face the camera (charge_flame.gdshader).
## PlayerModel turns it on (set_active()) for the length of the charge; it
## lights once the arm has thrust the blade ahead (not while it still swings
## into the pose), grows out of the tip and draws back into it. Purely
## visual; off on the headless server.

const FLAME_SHADER := preload("res://assets/shaders/charge_flame.gdshader")
const FLAME_TEXTURE := preload("res://assets/vfx/charge_flame.png")
## Second pass: a thin dark border around the flame (the texture's alpha).
const BORDER_SHADER := preload("res://assets/shaders/charge_flame_border.gdshader")

## The sword (its origin is the grip, +Y runs to the tip at 1.14).
@export var sword_path: NodePath
## Where the flame's point sits along the sword (m from the grip): out ahead
## of the blade's tip (at 1.14), as a spearhead of fire leading the thrust.
@export var tip := 1.75
## Embers (SwordEmbers) instead of the flame card.
@export var use_embers := true
## How fast (m/s) the embers part to the sides as the thrust runs through
## them, and how fast they slow down (per second): together, about how far
## aside they go (speed / slow, m).
@export var ember_spread := 3.2
@export var ember_slow := 6.0
## The embers' size, as a part of the swings' trail's.
@export var ember_size := 1.5
## Embers per metre the point ahead of the blade travels.
@export var ember_density := 240.0
## How dark the embers' smoke gets at most (0..1).
@export var ember_smoke := 0.15
## The embers start once the blade points within this angle (degrees) of the
## way the player faces: stricter than ahead_angle, so they don't spawn
## while the arm still thrusts the blade forward.
@export_range(0.0, 90.0) var ember_angle := 8.0
## The flame's length, in blade lengths (grip to tip): past 1 it streams back
## past the hand.
@export_range(0.5, 6.0) var length := 3.2
## Its width, as a part of its length.
@export_range(0.05, 0.8) var thickness := 0.41
## Brightness; above 1 the core blooms with the level's glow.
@export_range(0.0, 6.0) var intensity := 2.2
## It lights once the blade points within this angle (degrees) of the way
## the player faces, and then burns to the end of the charge.
@export_range(0.0, 90.0) var ahead_angle := 30.0
## How long (s) it takes to grow once lit, and to go out after the charge.
@export var fade_in := 0.08
@export var fade_out := 0.15

var _sword: Node3D
var _skeleton: Skeleton3D
var _flame: MeshInstance3D
var _material: ShaderMaterial
var _border: ShaderMaterial
var _active := false
## Lit during this charge (the blade has pointed ahead).
var _lit := false
var _strength := 0.0
var _embers: SwordEmbers
var _embers_lit := false
var _wake: ShaderMaterial
var _use_wake := false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_sword = get_node_or_null(sword_path)
	_wake = ShaderMaterial.new()
	_wake.shader = SwordFx.ARC_SHADER
	_wake.set_shader_parameter(&"thrust", true)
	_flame = MeshInstance3D.new()
	_flame.top_level = true
	_flame.mesh = QuadMesh.new()
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.extra_cull_margin = 4.0
	_material = ShaderMaterial.new()
	_material.shader = FLAME_SHADER
	_material.set_shader_parameter(&"flame_texture", FLAME_TEXTURE)
	_material.set_shader_parameter(&"intensity", intensity)
	_border = ShaderMaterial.new()
	_border.shader = BORDER_SHADER
	_border.set_shader_parameter(&"flame_texture", FLAME_TEXTURE)
	_material.next_pass = _border
	_flame.material_override = _material
	_flame.visible = false
	add_child(_flame)
	if use_embers:
		_embers = SwordEmbers.new()
		_embers.name = &"Embers"
		_embers.density = ember_density
		add_child(_embers)
		# Denser and bigger than the swings' embers: lighter smoke, so it
		# doesn't pile up into a black band.
		if _embers.draw_pass_2:
			(_embers.draw_pass_2.surface_get_material(0) as ShaderMaterial).set_shader_parameter(&"opacity", ember_smoke)
	# Placed once the sword's skeleton is posed for this frame (read earlier,
	# the flame would be a frame behind the rushing blade).
	_skeleton = SwordFx._skeleton_of(_sword)
	if _skeleton:
		_skeleton.skeleton_updated.connect(_place)


func configure_trail(enabled: bool, tint: Color, silver: bool) -> void:
	if not _wake:
		return
	_use_wake = enabled
	_wake.set_shader_parameter(&"tint", tint)
	_wake.set_shader_parameter(&"silver", silver)
	_flame.material_override = _wake if enabled else _material
	if _embers:
		_embers.stop()
		_embers.visible = not enabled
		_embers.emitting = not enabled
		_flame.visible = enabled and _strength > 0.0
	_place()


## Starts (true) or stops (false) burning.
func set_active(value: bool) -> void:
	_active = value
	if not value:
		_lit = false
		_embers_lit = false


func _process(delta: float) -> void:
	if _active and not _lit:
		_lit = _blade_ahead(ahead_angle)
	if _active and not _embers_lit:
		_embers_lit = _blade_ahead(ember_angle)
	if _lit:
		_strength = minf(_strength + delta / fade_in, 1.0)
	else:
		_strength = maxf(_strength - delta / fade_out, 0.0)
	if _skeleton == null:
		_place()


## A final skeleton update can arrive after the arena leaves the tree.
func _place() -> void:
	if not is_inside_tree():
		return
	if _embers and not _use_wake:
		if _embers_lit and _sword != null:
			_embers.flow(_sword.global_transform * Vector3(0, tip, 0), ember_spread, ember_slow, ember_size)
		else:
			_embers.stop()
		return
	if _strength <= 0.0:
		_flame.visible = false
		return
	var camera := get_viewport().get_camera_3d()
	_flame.visible = _sword != null and camera != null
	if not _flame.visible:
		return
	if _use_wake:
		_wake.set_shader_parameter(&"strength", _strength)
	else:
		_material.set_shader_parameter(&"strength", _strength)
		_border.set_shader_parameter(&"strength", _strength)
	var grip := _sword.global_transform
	var point := grip * Vector3(0, tip, 0)
	var blade := grip * Vector3(0, 1.14, 0) - grip.origin
	var along := blade.normalized()
	var size := blade.length() * length
	var middle := point - along * size / 2.0
	# Lies along the blade (+X to the point) and turns around it to the camera.
	var across := (camera.global_position - middle).cross(along)
	if across.length_squared() < 1e-8:
		_flame.visible = false
		return
	across = across.normalized()
	var facing := along.cross(across)
	_flame.global_transform = Transform3D(Basis(along * size, across * size * thickness, facing), middle)


## Whether the blade points within ahead_angle of the way the player faces
## (-Z of this node, which turns with the player; level with the ground), so
## it doesn't light while the blade still points up or down.
func _blade_ahead(angle: float) -> bool:
	if _sword == null:
		return false
	var forward := -global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 1e-6:
		return false
	var blade := _sword.global_basis.y.normalized()
	return blade.dot(forward.normalized()) >= cos(deg_to_rad(angle))
