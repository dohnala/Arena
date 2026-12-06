extends SceneTree
## Bakes a level's navigation mesh (where enemies can walk) from its static
## colliders: the floor, walls and props (StaticBody3Ds on the default physics
## layer). Enemies, the dummies and anything else that moves are left out.
## Saves it next to the level as navigation_mesh.tres, which the level's
## "Navigation" NavigationRegion3D uses.
##
## The mesh keeps AGENT_RADIUS away from walls and props, so an enemy that
## follows it never scrapes along them. Bake again after moving walls or
## props:
##   Godot --headless --path . --script res://tools/navigation/bake_navigation.gd -- res://levels/ancient_temple/ancient_temple.tscn

## Clearance (m) from walls and props: the widest walking enemy's radius
## (TempleHusk: 0.4) plus a little margin.
const AGENT_RADIUS := 0.5
## Head room (m) and step height (m) enemies need.
const AGENT_HEIGHT := 2.0
const AGENT_MAX_CLIMB := 0.25
## Only the largest connected walkable region is kept: enclosed patches of
## floor (inside hollow props) can't be reached and would only confuse
## enemies looking for the nearest walkable point.
## Polygons higher than this (m) are dropped: the tops of blocks, pedestals
## and walls, which nothing can climb onto (and an enemy chasing a player who
## stands next to one mustn't aim for its top).
const MAX_FLOOR_HEIGHT := 1.0
## Must match the navigation map's cell size (project default 0.25).
const CELL_SIZE := 0.25
const CELL_HEIGHT := 0.25

var _level: Node3D
var _out := ""
var _frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Usage: -- <level scene path>")
		quit(1)
		return
	_out = args[0].get_base_dir().path_join("navigation_mesh.tres")
	_level = (load(args[0]) as PackedScene).instantiate()
	root.add_child(_level)


## Bakes on the second frame, once every node's global transform is set.
func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	var mesh := NavigationMesh.new()
	mesh.agent_radius = AGENT_RADIUS
	mesh.agent_height = AGENT_HEIGHT
	mesh.agent_max_climb = AGENT_MAX_CLIMB
	mesh.cell_size = CELL_SIZE
	mesh.cell_height = CELL_HEIGHT
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, _level)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	mesh = _floor_only(mesh)
	mesh = _largest_region(mesh)
	var err := ResourceSaver.save(mesh, _out)
	print("Baked %d polygons, %d vertices -> %s (%s)" % [mesh.get_polygon_count(), mesh.get_vertices().size(), _out, error_string(err)])
	quit(0 if err == OK and mesh.get_polygon_count() > 0 else 1)
	return true


## A copy of `baked` without the polygons above MAX_FLOOR_HEIGHT.
func _floor_only(baked: NavigationMesh) -> NavigationMesh:
	var vertices := baked.get_vertices()
	var kept: Array[PackedInt32Array] = []
	for i in baked.get_polygon_count():
		var polygon := baked.get_polygon(i)
		var top := -INF
		for index in polygon:
			top = maxf(top, vertices[index].y)
		if top <= MAX_FLOOR_HEIGHT:
			kept.append(polygon)
	baked.clear_polygons()
	for polygon in kept:
		baked.add_polygon(polygon)
	return baked


## A copy of `baked` with only its largest connected region (by area):
## polygons sharing an edge (two vertices) are connected.
func _largest_region(baked: NavigationMesh) -> NavigationMesh:
	var vertices := baked.get_vertices()
	var polygons: Array[PackedInt32Array] = []
	for i in baked.get_polygon_count():
		polygons.append(baked.get_polygon(i))
	# Edge (sorted vertex pair) -> polygons on it.
	var edges := {}
	for i in polygons.size():
		var polygon := polygons[i]
		for k in polygon.size():
			var a := polygon[k]
			var b := polygon[(k + 1) % polygon.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not edges.has(key):
				edges[key] = []
			edges[key].append(i)
	var region := PackedInt32Array()
	region.resize(polygons.size())
	region.fill(-1)
	var areas: Array[float] = []
	for start in polygons.size():
		if region[start] >= 0:
			continue
		var id := areas.size()
		areas.append(0.0)
		var stack := [start]
		region[start] = id
		while not stack.is_empty():
			var i: int = stack.pop_back()
			areas[id] += _area(polygons[i], vertices)
			var polygon := polygons[i]
			for k in polygon.size():
				var a := polygon[k]
				var b := polygon[(k + 1) % polygon.size()]
				for j: int in edges[Vector2i(mini(a, b), maxi(a, b))]:
					if region[j] < 0:
						region[j] = id
						stack.append(j)
	var best := 0
	for id in areas.size():
		if areas[id] > areas[best]:
			best = id
	baked.clear_polygons()
	for i in polygons.size():
		if region[i] == best:
			baked.add_polygon(polygons[i])
	return baked


## Ground area of a convex polygon (m²).
static func _area(polygon: PackedInt32Array, vertices: PackedVector3Array) -> float:
	var area := 0.0
	for k in range(1, polygon.size() - 1):
		var a := vertices[polygon[0]]
		var b := vertices[polygon[k]]
		var c := vertices[polygon[k + 1]]
		area += absf((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)) / 2.0
	return area
