class_name GreeneryPlacements
extends RefCounted
## Bindet die Bepflanzungs-Overrides (`street_plan.greenery.json`, [GreeneryData])
## in den Stadtbau ein: Einzelobjekte und generierte Flächen werden zu
## [GlbPlacement]s, die [CityBuildings] wie Park-Bäume per MultiMesh je Zelle
## zeichnet. Dazu ein Bodenmesh je Flächen-Bodenart.

## Abstand zu Straßenbändern und Gebäuden beim Generieren (m).
const MARGIN := 1.5
## Höhe der Bodenflächen über Null (gegen Z-Fighting mit dem Gelände).
const GROUND_Y := 0.04


## Bodenfarbe je Bodenart; "keiner" hat keinen Boden.
static func ground_color(ground: String) -> Variant:
	match ground:
		"wiese":
			return NeonPalette.GRASS.lightened(0.3)
		"gras":
			return NeonPalette.GRASS.lightened(0.18)
		"kies":
			return NeonPalette.PATH_GRAVEL
	return null


## Ausschlussmaske aus Straßennetz und Gebäudegrundrissen.
static func mask_for(graph: StreetGraph, buildings: Array[GlbPlacement]) -> GreeneryMask:
	var mask := GreeneryMask.from_graph(graph)
	for b: GlbPlacement in buildings:
		if b.footprint.size() >= 3:
			mask.add_polygon(b.footprint)
	return mask


## Alle Objekte (Einzelobjekte + generierte Flächen) als Dictionaries.
static func objects_of(data: Dictionary, mask: GreeneryMask) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for area: Dictionary in data["areas"]:
		out.append_array(GreeneryGenerator.generate(area, mask, MARGIN))
	for obj: Dictionary in data["objects"]:
		out.append(obj)
	return out


## Platzierungen für [CityBuildings]; leer ohne Override-Datei.
static func placements(plan_path: String, buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var data := _data(plan_path)
	if data["areas"].is_empty() and data["objects"].is_empty():
		return out
	var plan := StreetPlanData.load_file(plan_path, GroundHeight.new())
	var mask := mask_for(StreetGraph.build(plan), buildings)
	mask.add_plan_paths(plan)
	for obj: Dictionary in objects_of(data, mask):
		var key := str(obj["key"])
		if not ResourceLoader.exists(BuildingAssets.path(key)):
			continue
		var p := GlbPlacement.new()
		p.group = key.get_slice("/", 0)
		p.model = key.get_slice("/", 1)
		p.transform = GreeneryGenerator.to_transform(obj)
		p.area_name = "GREENERY"
		out.append(p)
	return out


## Bodenflächen aller Polygon-Flächen als ein Mesh (eine Fläche je Farbe).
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
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


## Node mit den Bodenflächen aus der Override-Datei neben [plan_path].
static func ground_node(plan_path: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Bepflanzungsboden"
	var data := _data(plan_path)
	node.mesh = ground_mesh(data["areas"])
	return node


## Bepflanzungsdaten: aus der Karte (Neontal), sonst aus der Datei neben dem Plan.
static func _data(plan_path: String) -> Dictionary:
	var from_map: Variant = MapSource.greenery(plan_path)
	if from_map != null:
		return from_map as Dictionary
	return GreeneryData.load_file(GreeneryData.path_for(plan_path))
