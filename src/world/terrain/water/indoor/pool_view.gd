class_name PoolView
extends Node3D
## Draws the water in the basins of the houses ([HousePools]): one surface per basin with the
## waves of the game ([WaveField]), clearer and lighter than a river. Under a roof no rain
## falls on it.

const NODE := "Hausbecken"
## Seen up to this distance (m).
const FAR_M := 90.0
## A ray this high (m) looks for a roof.
const ROOF_M := 60.0

static var _roofs: Dictionary[String, TriangleMesh] = {}


## Takes over the basins of [param houses] and shows them under [param parent] (instead of the
## ones before); opens the ground of the world over them.
static func attach(parent: Node, houses: Array[GlbPlacement]) -> void:
	var stamp := _stamp(houses)
	var later := parent.has_meta(NODE)
	if parent.has_meta(NODE) and parent.get_meta(NODE) == stamp:
		if HousePools.list.is_empty() != parent.has_node(NODE):
			return
	parent.set_meta(NODE, stamp)
	HousePools.use(houses)
	GroundOpenings.use_buildings(houses)
	var old := parent.get_node_or_null(NODE)
	if old != null:
		old.name = NODE + "Alt"
		old.queue_free()
	if parent.is_inside_tree():
		var tree := parent.get_tree()
		var open := tree.call_group.bind(WorldGround.GROUP, &"open_pools")
		if later:  # a change in the map editor: the ground follows in the next frame
			tree.process_frame.connect(open, CONNECT_ONE_SHOT)
		else:
			open.call()
	if HousePools.list.is_empty():
		return
	var view := PoolView.new()
	view.name = NODE
	parent.add_child(view)
	view.build(houses)


## Model and place of every house that opens the ground or holds water.
static func _stamp(houses: Array[GlbPlacement]) -> Array:
	var out: Array = []
	for h: GlbPlacement in houses:
		var key := h.group + "/" + h.model
		if ParkingModels.HOLES.has(key) or not BuildingPlaces.basins(key).is_empty():
			out.append("%s %s" % [key, h.transform])
	out.sort()
	return out


func build(houses: Array[GlbPlacement]) -> void:
	var indoor := PoolMaterial.new(true)
	var open := PoolMaterial.new(false)
	var place := {}
	for h: GlbPlacement in houses:
		var key := h.group + "/" + h.model
		if not BuildingPlaces.basins(key).is_empty():
			place.get_or_add(key, []).append(h.transform)
	for p: HousePools.Pool in HousePools.list:
		var roofed := false
		for xf: Transform3D in place.get(p.model, []):
			roofed = roofed or _roof_over(p, xf)
		add_child(surface(p, indoor if roofed else open))


## The water of basin [param p].
static func surface(p: HousePools.Pool, mat: Material) -> MeshInstance3D:
	var idx := Geometry2D.triangulate_polygon(p.rim)
	var mid := p.box.get_center()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for c: Vector2 in p.rim:
		verts.append(Vector3(c.x - mid.x, 0.0, c.y - mid.y))
		uvs.append(c)
		cols.append(Color(clampf((p.level - p.bed) / WaterMesh.DEEP, 0.0, 1.0), 0.0, 0.0, 0.0))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TANGENT] = WaterMesh.flat_tangents(verts.size())
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var out := MeshInstance3D.new()
	out.name = "Wasser_" + p.kind
	out.mesh = mesh
	out.material_override = mat
	out.position = Vector3(mid.x, p.level, mid.y)
	out.layers = 1 << (CityMirror.WATER_LAYER - 1)
	out.visibility_range_end = FAR_M
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Whether the house of basin [param p], standing at [param xf], has a roof over it.
static func _roof_over(p: HousePools.Pool, xf: Transform3D) -> bool:
	if not _roofs.has(p.model):
		var near := BuildingAssets.near_mesh(p.model) if BuildingAssets.exists(p.model) else null
		_roofs[p.model] = near.generate_triangle_mesh() if near != null else null
	var tris := _roofs[p.model]
	if tris == null:
		return true
	var mid := p.box.get_center()
	var to_model := xf.affine_inverse()
	var from := to_model * Vector3(mid.x, p.level + 0.1, mid.y)
	var to := to_model * Vector3(mid.x, p.level + ROOF_M, mid.y)
	return not tris.intersect_segment(from, to).is_empty()
