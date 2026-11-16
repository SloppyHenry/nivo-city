class_name RoadBuilderRegion
extends Node3D
## Rendert die Regionsstraßen (W2.4): Asphalt und Markierungen als eine Mesh
## mit Welt-UV und Vertexfarben, Brücken-Geländer/Pfeiler als eine Box-Batch.
## Bekommt die RegionRoads vom Terrain-Knoten (world.gd ruft setup auf).

const MARKING_W := 0.3
const EDGE_INSET := 0.4
const HIGHWAY_DASH := 6.0
const HIGHWAY_GAP := 12.0
const COUNTRY_DASH := 3.4
const COUNTRY_GAP := 3.0


## Wird von world.gd aufgerufen, sobald das Terrain seine RegionRoads hat.
func _ready() -> void:
	pass


## Baut alle Straßen-Meshes aus den Pfaden und Profilen.
func setup(roads: RegionRoads, field: HeightField) -> void:
	var surf := RoadRibbon.Surface.new()
	var props := PropInstancer.BoxData.new()
	for i: int in range(roads.paths.size()):
		var path := roads.paths[i]
		var profile := roads.profiles[i]
		_merge(surf, RoadRibbon.asphalt(path, profile, _asphalt_color(path)))
		for marking: RoadRibbon.Surface in _markings(path, profile):
			_merge(surf, marking)
		for box: AABB in RoadRibbon.bridge_props(path, profile, field):
			props.append(box, NeonPalette.STONE)
	_add_mesh("RoadSurface", surf)
	if not props.boxes.is_empty():
		add_child(
			PropInstancer.box_batch(
				"BridgeProps", props, PropInstancer.plain_material(Color.WHITE, 0.85)
			)
		)


## Asphaltfarbe je Art: Feldweg bekommt erdfarbenes Band ohne Markierungen.
static func _asphalt_color(path: RoadPath) -> Color:
	if path.kind == RoadPath.Kind.TRACK:
		return NeonPalette.TRAIL
	return NeonPalette.ASPHALT


## Markierungen je Art: Autobahn Randlinien + gestrichelte Spurlinie,
## Landstraße gestrichelte gelbe Mittellinie, sonst keine.
static func _markings(path: RoadPath, profile: RoadProfile) -> Array:
	var out: Array = []
	match path.kind:
		RoadPath.Kind.HIGHWAY:
			out.append_array(_highway_markings(path, profile))
		RoadPath.Kind.COUNTRY:
			out.append(_country_marking(path, profile))
	return out


## Weiße Randlinien und gestrichelte Spurlinie einer Richtungsfahrbahn.
static func _highway_markings(path: RoadPath, profile: RoadProfile) -> Array:
	var out: Array = []
	var half := RoadPath.half_width(path.kind)
	for side: float in [-1.0, 1.0]:
		out.append(
			RoadRibbon.marking(
				path,
				profile,
				side * (half - EDGE_INSET),
				MARKING_W,
				0.0,
				0.0,
				NeonPalette.MARKING_WHITE
			)
		)
	out.append(
		RoadRibbon.marking(
			path, profile, 0.0, MARKING_W, HIGHWAY_DASH, HIGHWAY_GAP, NeonPalette.MARKING_WHITE
		)
	)
	return out


## Gestrichelte gelbe Mittellinie einer Landstraße.
static func _country_marking(path: RoadPath, profile: RoadProfile) -> RoadRibbon.Surface:
	return RoadRibbon.marking(
		path, profile, 0.0, MARKING_W, COUNTRY_DASH, COUNTRY_GAP, NeonPalette.MARKING_YELLOW
	)


## Hängt eine Fläche an eine andere (Indizes versetzt).
static func _merge(dst: RoadRibbon.Surface, src: RoadRibbon.Surface) -> void:
	var base := dst.verts.size()
	dst.verts.append_array(src.verts)
	dst.uvs.append_array(src.uvs)
	dst.colors.append_array(src.colors)
	for index: int in src.indices:
		dst.indices.append(base + index)


## Eine Mesh aus einer Fläche mit Vertexfarben als Albedo.
func _add_mesh(node_name: String, surf: RoadRibbon.Surface) -> void:
	if surf.verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = surf.verts
	arrays[Mesh.ARRAY_TEX_UV] = surf.uvs
	arrays[Mesh.ARRAY_COLOR] = surf.colors
	arrays[Mesh.ARRAY_INDEX] = surf.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	add_child(inst)
