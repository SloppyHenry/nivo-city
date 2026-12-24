class_name GreeneryPlacements
extends RefCounted
## Hooks the greenery overrides (`street_plan.greenery.json`, [GreeneryData])
## into the city build: single objects and generated areas become
## [GlbPlacement]s that [CityBuildings] draws like park trees via MultiMesh per cell.
## Plus one ground mesh per area ground type.

## Distance to street bands and buildings when generating (m).
const MARGIN := 1.5
## Height of the ground areas above zero (against z-fighting with the terrain).
const GROUND_Y := 0.04


## Ground color per ground type; "keiner" has no ground.
static func ground_color(ground: String) -> Variant:
	match ground:
		"wiese":
			return NeonPalette.GRASS.lightened(0.3)
		"gras":
			return NeonPalette.GRASS.lightened(0.18)
		"kies":
			return NeonPalette.PATH_GRAVEL
	return null


## Exclusion mask from street network and building footprints.
static func mask_for(graph: StreetGraph, buildings: Array[GlbPlacement]) -> GreeneryMask:
	var mask := GreeneryMask.from_graph(graph)
	for b: GlbPlacement in buildings:
		if b.footprint.size() >= 3:
			mask.add_polygon(b.footprint)
	return mask


## All objects (single objects + generated areas) as dictionaries.
static func objects_of(data: Dictionary, mask: GreeneryMask) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for area: Dictionary in data["areas"]:
		out.append_array(GreeneryGenerator.generate(area, mask, MARGIN))
	for obj: Dictionary in data["objects"]:
		out.append(obj)
	return out


## Placements for [CityBuildings]; empty without an override file.
static func placements(plan_path: String, buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var data := _data(plan_path)
	if data["areas"].is_empty() and data["objects"].is_empty():
		return out
	var basis := PlanBasis.of(plan_path)
	var plan := basis.plan
	var mask := mask_for(basis.graph, buildings)
	mask.add_plan_paths(plan)
	for stairs: PackedVector2Array in GroundOpenings.outlines():
		mask.add_polygon(stairs)
	for obj: Dictionary in objects_of(data, mask):
		var key := str(obj["key"])
		if not BuildingAssets.exists(key):
			continue
		var p := GlbPlacement.new()
		var now := TreeModels.current(key)
		p.group = now.get_slice("/", 0)
		p.model = now.get_slice("/", 1)
		p.transform = GreeneryGenerator.to_transform(obj)
		p.set_meta(&"lift", float(obj.get("y", 0.0)))
		p.area_name = "GREENERY"
		out.append(p)
	return out


## Ground areas of all polygon areas as one mesh (one surface per color).
static func ground_mesh(areas: Array[Dictionary]) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var by_color := {}
	for area: Dictionary in areas:
		var c: Variant = ground_color(str(area.get("ground", "keiner")))
		var poly := GreeneryData.points_of(area)
		if c == null or str(area.get("shape", "polygon")) != "polygon" or poly.size() < 3:
			continue
		if not by_color.has(c):
			by_color[c] = PackedVector3Array()
		var tris := Geometry2D.triangulate_polygon(poly)
		var verts: PackedVector3Array = by_color[c]
		for i: int in tris:
			verts.append(Vector3(poly[i].x, GROUND_Y, poly[i].y))
		by_color[c] = verts
	for c: Color in by_color:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = by_color[c]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, GroundOpenings.cut(arrays))
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


## Node with the ground areas from the override file next to [plan_path].
static func ground_node(plan_path: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Bepflanzungsboden"
	var data := _data(plan_path)
	node.mesh = ground_mesh(data["areas"])
	return node


## Greenery data: from the map (Neontal), otherwise from the file next to the plan.
static func _data(plan_path: String) -> Dictionary:
	var from_map: Variant = MapSource.greenery(plan_path)
	if from_map != null:
		return from_map as Dictionary
	return GreeneryData.load_file(GreeneryData.path_for(plan_path))
