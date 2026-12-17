class_name MoltenCuts
extends Node
## Brief sword marks in the animated spine's frame. Only the body shader
## draws them, so they cannot spill onto the floor or another character.
## Reuse a fixed uniform buffer and stop tracking the bone after the last cut.
## Return the adjusted centre in world space so debris starts at the same height.

const MAX_CUTS := 4
const ROWS := 3

var _skeleton: Skeleton3D
var _spine: int
var _material: ShaderMaterial
var _data := PackedVector4Array()
var _count := 0
var _duration := 0.85


func _init(skeleton: Skeleton3D, material: ShaderMaterial) -> void:
	_skeleton = skeleton
	_spine = skeleton.find_bone(&"Spine")
	_material = material
	_data.resize(MAX_CUTS * ROWS)
	set_process(false)


func _to_spine() -> Transform3D:
	var bone := _skeleton.global_transform * _skeleton.get_bone_global_pose(_spine)
	return bone.orthonormalized().affine_inverse()


func add_cut(at: Vector3, normal: Vector3, along: Vector3, duration: float, length: float, width: float) -> Vector3:
	_duration = duration
	var frame := _to_spine()
	# Follow the torso even in a deep crouch. Keep the blade's height near
	# the waist so a low spin still catches the moving body.
	var centre := frame * at
	var up := frame.basis * Vector3.UP
	centre = up * clampf(centre.dot(up), -0.5, 0.35)
	# Tilt below the flat sword trail so each hand cuts across the waist seams.
	var axis := frame.basis * (along - Vector3.UP * 0.45).normalized()
	var outward := frame.basis * normal
	_count = mini(_count + 1, MAX_CUTS)
	for i in range(_count * ROWS - 1, ROWS - 1, -1):
		_data[i] = _data[i - ROWS]
	_data[0] = Vector4(centre.x, centre.y, centre.z, 0.0)
	_data[1] = Vector4(axis.x, axis.y, axis.z, length * 0.5)
	_data[2] = Vector4(outward.x, outward.y, outward.z, width * 0.5)
	set_process(true)
	return frame.affine_inverse() * centre


func _process(delta: float) -> void:
	for i in _count:
		_data[i * ROWS].w += delta / _duration
	while _count > 0 and _data[(_count - 1) * ROWS].w >= 1.0:
		_count -= 1
	_material.set_shader_parameter(&"cut_count", _count)
	if _count == 0:
		set_process(false)
		return
	_material.set_shader_parameter(&"to_spine", _to_spine())
	_material.set_shader_parameter(&"cuts", _data)
