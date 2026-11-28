class_name TripoPropImporter
extends RefCounted
## Turns a Tripo GLB into a ready-to-place prop folder:
##
##   <prop_dir>/
##     <name>.tscn                    StaticBody3D + Model + box collision,
##                                    origin on the floor at the centre
##     <name>_mesh.res                the mesh, scaled/centred in the scene
##     textures/<name>_albedo.png     texture taken out of the GLB
##     materials/<name>_material.tres matte StandardMaterial3D using it
##     source/<name>.glb              decoded GLB (Godot-readable), kept
##     source/.gdignore               keeps source/ out of the import list
##
## Tripo GLBs use EXT_meshopt_compression + KHR_mesh_quantization, which
## Godot can't read. They are decoded with glTF Transform ("dequantize"),
## run through Bun: `bun x --bun @gltf-transform/cli dequantize in out`.

const GLTF_TRANSFORM := "@gltf-transform/cli@4.5.1"
const UNSUPPORTED_EXTENSIONS := ["EXT_meshopt_compression", "KHR_mesh_quantization"]


## source_glb: the downloaded file (absolute path or res://).
## prop_dir: destination folder, e.g. "res://levels/ancient_temple/props/vase".
## prop_name: snake_case base name, e.g. "vase".
## target_height_m: final height in metres; width/depth keep the proportions.
## target_width_m: optional exact width (X) in metres. When > 0 the model is
## stretched to exactly this width as well (depth keeps the height's scale),
## so props meant to be interchangeable end up exactly the same size.
## yaw_deg: rotate the model around Y before fitting (Tripo sometimes builds
## a model turned, e.g. a doorway with its width along Z: use 90 or -90).
static func import_prop(source_glb: String, prop_dir: String, prop_name: String,
		target_height_m: float, roughness: float = 0.9, metallic: float = 0.0,
		target_width_m: float = 0.0, yaw_deg: float = 0.0) -> Error:
	var src := ProjectSettings.globalize_path(source_glb)
	if not FileAccess.file_exists(src):
		push_error("Prop import: source GLB not found: %s" % src)
		return ERR_FILE_NOT_FOUND
	var dir := prop_dir.trim_suffix("/") + "/"
	for sub in ["", "source", "textures", "materials"]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir + sub))
	var ignore := FileAccess.open(ProjectSettings.globalize_path(dir + "source/.gdignore"), FileAccess.WRITE)
	ignore.close()

	# 1. Decoded, Godot-readable copy in source/.
	var decoded := ProjectSettings.globalize_path(dir + "source/%s.glb" % prop_name)
	var needs := _required_extensions(src).filter(func(e): return e in UNSUPPORTED_EXTENSIONS)
	if needs.is_empty():
		if src != decoded:
			DirAccess.copy_absolute(src, decoded)
	else:
		print("Prop import: decoding ", needs, " with glTF Transform...")
		var err := _decode(src, decoded)
		if err != OK:
			return err

	# 2. Load it.
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var load_err := doc.append_from_file(decoded, state)
	if load_err != OK:
		push_error("Prop import: Godot could not read %s (error %d)" % [decoded, load_err])
		return load_err
	var scene := doc.generate_scene(state)
	var instances := scene.find_children("*", "MeshInstance3D", true, false)
	if instances.is_empty():
		push_error("Prop import: no mesh in %s" % decoded)
		scene.free()
		return ERR_INVALID_DATA
	if instances.size() > 1:
		push_warning("Prop import: %d meshes found; only the first is used." % instances.size())

	# 3. Mesh: bake the node transform, drop the embedded material.
	var mi := instances[0] as MeshInstance3D
	var node_xform := _transform_to_root(mi, scene)
	if not is_zero_approx(yaw_deg):
		node_xform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3.ZERO) * node_xform
	var mesh := _baked_mesh(mi.mesh, node_xform)
	mesh.resource_name = prop_name + "_mesh"
	var mesh_path := dir + prop_name + "_mesh.res"
	var save_err := ResourceSaver.save(mesh, mesh_path)
	if save_err != OK:
		push_error("Prop import: could not save %s" % mesh_path)
		scene.free()
		return save_err

	# 4. Texture.
	var tex_path := ""
	var images := state.get_images()
	if images.size() > 0 and images[0] != null:
		var img: Image = (images[0] as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		tex_path = dir + "textures/%s_albedo.png" % prop_name
		img.save_png(tex_path)
	scene.free()

	# 5. Material.
	var mat_path := dir + "materials/%s_material.tres" % prop_name
	_write_text(mat_path, _material_text(tex_path, roughness, metallic))

	# 6. Scene: scale to the target height, origin on the floor at the centre.
	var aabb := mesh.get_aabb()
	var uniform := target_height_m / aabb.size.y
	var s := Vector3(uniform, uniform, uniform)
	if target_width_m > 0.0:
		s.x = target_width_m / aabb.size.x
	var size := aabb.size * s
	var offset := -Vector3(aabb.position.x + aabb.size.x * 0.5, aabb.position.y, aabb.position.z + aabb.size.z * 0.5) * s
	var scene_path := dir + prop_name + ".tscn"
	_write_text(scene_path, _scene_text(prop_name, mesh_path, mat_path, s, offset, size))

	print("Prop import: %s  (%.2f x %.2f x %.2f m, %d triangles)" % [
		scene_path, size.x, size.y, size.z, _triangle_count(mesh)])
	return OK


## Fits the prop scene's single collision box to its MAIN MASS: only parts of
## the model higher than `min_height_m` count for the footprint, so scattered
## low rubble around the base doesn't block the player. The box still spans
## from the floor to the top of the model. Returns the box (in prop space).
static func fit_mass_collision(scene_path: String, min_height_m: float) -> AABB:
	var packed: PackedScene = load(scene_path)
	var root := packed.instantiate()
	var model := root.get_node("Model") as MeshInstance3D
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var top := 0.0
	for s in model.mesh.get_surface_count():
		for v in model.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = model.transform * v
			top = max(top, p.y)
			if p.y < min_height_m:
				continue
			lo = Vector2(min(lo.x, p.x), min(lo.y, p.z))
			hi = Vector2(max(hi.x, p.x), max(hi.y, p.z))
	root.free()
	var box := AABB(Vector3(lo.x, 0.0, lo.y), Vector3(hi.x - lo.x, top, hi.y - lo.y))

	var text := FileAccess.get_file_as_string(scene_path)
	var re := RegEx.new()
	re.compile("size = Vector3\\([^)]*\\)")
	text = re.sub(text, "size = Vector3(%.3f, %.3f, %.3f)" % [box.size.x, box.size.y, box.size.z])
	# Rewrite the collision node (always the last node the importer writes).
	var at := text.find("[node name=\"CollisionShape3D\"")
	if at >= 0:
		text = text.substr(0, at)
	var centre := box.get_center()
	text += "[node name=\"CollisionShape3D\" type=\"CollisionShape3D\" parent=\".\"]\n"
	text += "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %.4f, %.4f, %.4f)\n" % [centre.x, centre.y, centre.z]
	text += "shape = SubResource(\"BoxShape3D_prop\")\n"
	_write_text(scene_path, text)
	return box


## Reads extensionsRequired from the GLB's JSON chunk.
static func _required_extensions(glb_path: String) -> Array:
	var f := FileAccess.open(glb_path, FileAccess.READ)
	if f == null or f.get_32() != 0x46546C67:   # "glTF"
		return []
	f.get_32()   # version
	f.get_32()   # total length
	var json_len := f.get_32()
	f.get_32()   # chunk type "JSON"
	var json = JSON.parse_string(f.get_buffer(json_len).get_string_from_utf8())
	if typeof(json) != TYPE_DICTIONARY:
		return []
	return json.get("extensionsRequired", [])


static func _decode(src: String, dst: String) -> Error:
	var bun := _bun_path()
	var out := []
	var code := OS.execute(bun, ["x", "--bun", GLTF_TRANSFORM, "dequantize", src, dst], out, true)
	if code != 0 or not FileAccess.file_exists(dst):
		push_error("Prop import: glTF Transform failed (exit %d). Is Bun installed? %s" % [code, "\n".join(out)])
		return ERR_CANT_CREATE
	if not _required_extensions(dst).filter(func(e): return e in UNSUPPORTED_EXTENSIONS).is_empty():
		push_error("Prop import: decoded file still needs unsupported extensions.")
		return ERR_INVALID_DATA
	return OK


static func _bun_path() -> String:
	var home := OS.get_environment("USERPROFILE")
	if home.is_empty():
		home = OS.get_environment("HOME")
	for candidate in [home.path_join(".bun/bin/bun.exe"), home.path_join(".bun/bin/bun")]:
		if FileAccess.file_exists(candidate):
			return candidate
	return "bun"


static func _transform_to_root(node: Node3D, root_node: Node) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != root_node and p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	if root_node is Node3D:
		t = (root_node as Node3D).transform * t
	return t


static func _baked_mesh(src: Mesh, xform: Transform3D) -> ArrayMesh:
	if xform.is_equal_approx(Transform3D.IDENTITY) and src is ArrayMesh:
		var copy := (src as ArrayMesh).duplicate() as ArrayMesh
		for s in copy.get_surface_count():
			copy.surface_set_material(s, null)
		return copy
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var st := SurfaceTool.new()
		st.append_from(src, s, xform)
		st.commit(out)
	return out


static func _triangle_count(mesh: ArrayMesh) -> int:
	var tris := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx != null and (idx as PackedInt32Array).size() > 0:
			tris += (idx as PackedInt32Array).size() / 3
		else:
			tris += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return tris


static func _material_text(tex_path: String, roughness: float, metallic: float) -> String:
	var t := "[gd_resource type=\"StandardMaterial3D\" format=3]\n\n"
	if not tex_path.is_empty():
		t += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1_albedo\"]\n\n" % tex_path
	t += "[resource]\n"
	if not tex_path.is_empty():
		t += "albedo_texture = ExtResource(\"1_albedo\")\n"
	t += "metallic = %s\nroughness = %s\ntexture_filter = 5\n" % [metallic, roughness]
	return t


static func _scene_text(prop_name: String, mesh_path: String, mat_path: String,
		s: Vector3, offset: Vector3, size: Vector3) -> String:
	var root_name := prop_name.to_pascal_case()
	var t := "[gd_scene format=3]\n\n"
	t += "[ext_resource type=\"ArrayMesh\" path=\"%s\" id=\"1_mesh\"]\n" % mesh_path
	t += "[ext_resource type=\"Material\" path=\"%s\" id=\"2_mat\"]\n\n" % mat_path
	t += "[sub_resource type=\"BoxShape3D\" id=\"BoxShape3D_prop\"]\n"
	t += "size = Vector3(%.3f, %.3f, %.3f)\n\n" % [size.x, size.y, size.z]
	t += "[node name=\"%s\" type=\"StaticBody3D\"]\n\n" % root_name
	t += "[node name=\"Model\" type=\"MeshInstance3D\" parent=\".\"]\n"
	t += "transform = Transform3D(%.4f, 0, 0, 0, %.4f, 0, 0, 0, %.4f, %.4f, %.4f, %.4f)\n" % [s.x, s.y, s.z, offset.x, offset.y, offset.z]
	t += "mesh = ExtResource(\"1_mesh\")\n"
	t += "surface_material_override/0 = ExtResource(\"2_mat\")\n\n"
	t += "[node name=\"CollisionShape3D\" type=\"CollisionShape3D\" parent=\".\"]\n"
	t += "transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, %.4f, 0)\n" % (size.y * 0.5)
	t += "shape = SubResource(\"BoxShape3D_prop\")\n"
	return t


static func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
