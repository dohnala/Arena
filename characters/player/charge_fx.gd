class_name ChargeFx
extends Node3D
## Flame around the sword while the player charges: one card laid along the
## blade, its point at the tip and its tongues streaming back past the hand,
## turned around the blade to face the camera (charge_flame.gdshader).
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


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_sword = get_node_or_null(sword_path)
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
	# Placed once the sword's skeleton is posed for this frame (read earlier,
	# the flame would be a frame behind the rushing blade).
	_skeleton = SwordFx._skeleton_of(_sword)
	if _skeleton:
		_skeleton.skeleton_updated.connect(_place)


## Starts (true) or stops (false) burning.
func set_active(value: bool) -> void:
	_active = value
	if not value:
		_lit = false


func _process(delta: float) -> void:
	if _active and not _lit:
		_lit = _blade_ahead()
	if _lit:
		_strength = minf(_strength + delta / fade_in, 1.0)
	else:
		_strength = maxf(_strength - delta / fade_out, 0.0)
	if _skeleton == null:
		_place()


## Lays the flame along the blade as it is now.
func _place() -> void:
	var camera := get_viewport().get_camera_3d()
	_flame.visible = _strength > 0.0 and _sword != null and camera != null
	if not _flame.visible:
		return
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
func _blade_ahead() -> bool:
	if _sword == null:
		return false
	var forward := -global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 1e-6:
		return false
	var blade := _sword.global_basis.y.normalized()
	return blade.dot(forward.normalized()) >= cos(deg_to_rad(ahead_angle))
