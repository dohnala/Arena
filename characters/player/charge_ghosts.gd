class_name ChargeGhosts
extends Node3D
## Afterimages of the charge: a few times during it, the character's pose is
## snapshotted into a see-through, tinted ghost (body and sword) that stays
## where it was taken while the player rushes on, and fades out.
## PlayerModel turns it on (set_active()) for the length of the charge.
##
## A ghost shares the character's mesh and skin, on its own skeleton holding
## the pose copied once (the GPU still skins it; no mesh is baked). It is drawn
## in two passes: depth first (charge_ghost_depth.gdshader), then colour
## (charge_ghost.gdshader), so it reads as one silhouette. Purely visual;
## off on the headless server.

const GHOST_SHADER := preload("res://assets/shaders/charge_ghost.gdshader")
const DEPTH_SHADER := preload("res://assets/shaders/charge_ghost_depth.gdshader")

## The character's skeleton (its skinned mesh is its child).
@export var skeleton_path: NodePath
## The sword's mesh (drawn into each ghost too).
@export var sword_mesh_path: NodePath
## When (s into the charge) the ghosts are taken.
@export var snapshot_times: PackedFloat32Array = [0.06, 0.14, 0.22]
## How long (s) a ghost takes to fade out.
@export var lifetime := 0.3

var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _sword: MeshInstance3D
var _active := false
var _elapsed := 0.0
var _taken := 0
## Live ghosts: [root node, colour material, age (s)].
var _ghosts: Array = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_skeleton = get_node_or_null(skeleton_path)
	_sword = get_node_or_null(sword_mesh_path)
	if _skeleton:
		for child in _skeleton.get_children():
			if child is MeshInstance3D and child.skin:
				_body = child
				break


## Starts (true) or stops (false) taking ghosts; a new charge starts over.
func set_active(value: bool) -> void:
	if value and not _active:
		_elapsed = 0.0
		_taken = 0
	_active = value


func _process(delta: float) -> void:
	if _active:
		_elapsed += delta
		while _taken < snapshot_times.size() and _elapsed >= snapshot_times[_taken]:
			_taken += 1
			_snapshot()
	for i in range(_ghosts.size() - 1, -1, -1):
		var ghost: Array = _ghosts[i]
		ghost[2] += delta
		var fade: float = 1.0 - ghost[2] / lifetime
		if fade <= 0.0:
			ghost[0].queue_free()
			_ghosts.remove_at(i)
		else:
			ghost[1].set_shader_parameter(&"fade", fade)


## Freezes the character's current pose into a new ghost.
func _snapshot() -> void:
	if _skeleton == null or _body == null:
		return
	var color := ShaderMaterial.new()
	color.shader = GHOST_SHADER
	var depth := ShaderMaterial.new()
	depth.shader = DEPTH_SHADER
	# Every ghost's depth first, then the colours (sorted by priority).
	depth.render_priority = -1
	depth.next_pass = color
	var root := Node3D.new()
	root.top_level = true
	add_child(root)
	root.global_transform = Transform3D.IDENTITY

	var skeleton := Skeleton3D.new()
	var count := _skeleton.get_bone_count()
	for bone in count:
		skeleton.add_bone(_skeleton.get_bone_name(bone))
	for bone in count:
		skeleton.set_bone_parent(bone, _skeleton.get_bone_parent(bone))
		skeleton.set_bone_rest(bone, _skeleton.get_bone_rest(bone))
	# The pose as drawn (after the skeleton's modifiers), made local again.
	for bone in count:
		var pose := _skeleton.get_bone_global_pose(bone)
		var parent := _skeleton.get_bone_parent(bone)
		if parent >= 0:
			pose = _skeleton.get_bone_global_pose(parent).affine_inverse() * pose
		skeleton.set_bone_pose_position(bone, pose.origin)
		skeleton.set_bone_pose_rotation(bone, pose.basis.get_rotation_quaternion())
		skeleton.set_bone_pose_scale(bone, pose.basis.get_scale())
	root.add_child(skeleton)
	skeleton.global_transform = _skeleton.global_transform
	_add_mesh(skeleton, _body, depth)
	if _sword:
		_add_mesh(root, _sword, depth)
	_ghosts.append([root, color, 0.0])


## A copy of `source` (same mesh and skin) under `parent`, where `source` is
## now, drawn with the ghost's `material` (depth, then colour).
func _add_mesh(parent: Node3D, source: MeshInstance3D, material: ShaderMaterial) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = source.mesh
	mesh.skin = source.skin
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.material_override = material
	parent.add_child(mesh)
	if source.skin:
		mesh.skeleton = NodePath("..")
		mesh.transform = source.transform
	else:
		mesh.global_transform = source.global_transform
