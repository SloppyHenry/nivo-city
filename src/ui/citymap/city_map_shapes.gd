class_name CityMapShapes
extends RefCounted
## Style of the city map: which shape gets which width and colour, in drawing order. The
## triangles come from Rust (`CityMapNative`).

const C := StreetGraph.Class
## Streets from the least to the most important: classes, half width (m), least width (px),
## colour, and the same for the dark edge below.
const STREETS: Array[Dictionary] = [
	{
		"classes": [C.FOOTPATH, C.GRAVEL, C.FOREST, C.STAIRS],
		"half": 1.1,
		"px": 0.7,
		"color": MapPalette.PATH,
		"edge": 2.6,
		"edge_px": 1.6
	},
	{
		"classes": [C.LANE, C.PEDESTRIAN],
		"half": 2.25,
		"px": 1.0,
		"color": MapPalette.LANE,
		"edge": 4.0,
		"edge_px": 1.8
	},
	{
		"classes": [C.GRID, C.RESIDENTIAL],
		"half": 3.75,
		"px": 1.5,
		"color": MapPalette.STREET,
		"edge": 7.0,
		"edge_px": 3.0
	},
	{
		"classes": [C.COLLECTOR, C.RAMP],
		"half": 6.0,
		"px": 2.6,
		"color": MapPalette.COLLECTOR,
		"edge": 10.0,
		"edge_px": 5.0
	},
	{
		"classes": [C.MAIN, C.BOULEVARD, C.HIGHWAY],
		"half": 8.5,
		"px": 3.8,
		"color": MapPalette.MAIN,
		"edge": 12.5,
		"edge_px": 7.0
	},
]
## Glow of the big streets: half width (m), least width (px), strength.
const GLOW: Array[Vector3] = [
	Vector3(22.0, 14.0, 0.05), Vector3(17.0, 10.0, 0.07), Vector3(13.5, 8.0, 0.1)
]
## Bands of built-up ground along the streets (half width in m).
const CITY_BAND := 57.0
const CITY_BAND_INNER := 35.0
## Width of a bridge that has no street class (half, m).
const BRIDGE_HALF := 6.0
const TUNNEL_DASH := 9.0
## Houses reach the full amber at this height (m); lower things are paving, not houses.
const TOWER_M := 110.0
const PAVING_M := 1.5
## Roofs keep this far from the edge of a street (m).
const STREET_RIM := 0.5
## Pixels per metre from which outlines, trees and sleepers show.
const RIM_FROM := 0.9
const TREES_FROM := 0.6
const SLEEPERS_FROM := 1.2

var _plan: StreetPlanData
var _gaps: CityMapGaps
var _map: MapData
var _data: CityMapData
var _native: RefCounted = ClassDB.instantiate(CityMapData.NATIVE)
## Lines per row of [constant STREETS], and those on bridges and in tunnels.
var _rows: Array[Array] = []
var _bridges: Array[Array] = []
var _tunnels: Array[Array] = []


func _init(plan: StreetPlanData, map: MapData, data: CityMapData, gaps: CityMapGaps = null) -> void:
	_plan = plan
	_gaps = gaps if gaps != null else CityMapGaps.new(plan)
	_map = map
	_data = data
	for i: int in STREETS.size():
		for list: Array[Array] in [_rows, _bridges, _tunnels]:
			list.append([] as Array[PackedVector2Array])
	for r: StreetPlanData.Poly in plan.roads:
		_sort_in(r)


## Row of street class [param cls] in [constant STREETS]; -1 without one.
static func row_of(cls: int) -> int:
	for i: int in STREETS.size():
		if cls in STREETS[i]["classes"]:
			return i
	return -1


## Everything below the water: the built-up ground.
func ground() -> ArrayMesh:
	var built: Array[PackedVector2Array] = []
	for i: int in range(1, STREETS.size()):
		built.append_array(_rows[i])
	_lines(built, CITY_BAND, 0.0, MapPalette.CITY)
	_lines(built, CITY_BAND_INNER, 0.0, MapPalette.CITY_INNER)
	return _mesh()


## Green, squares and trees: above the water, below the houses.
func base(trees: Array[GlbPlacement]) -> ArrayMesh:
	_add_areas()
	_add_trees(trees)
	return _mesh()


## The houses; [param relief]: with height and lit windows close up, else flat.
func houses(list: Array[GlbPlacement], relief: bool) -> ArrayMesh:
	_add_houses(list, relief)
	return _mesh()


## Streets, tracks and bridges, above the houses.
func streets() -> ArrayMesh:
	_add_streets(_rows)
	_add_tracks()
	for i: int in STREETS.size():
		var s := STREETS[i]
		_lines(_tunnels[i], s["half"], s["px"], Color(s["color"], 0.55), 0.0, TUNNEL_DASH)
	_add_bridges()
	return _mesh()


func _sort_in(r: StreetPlanData.Poly) -> void:
	var row := row_of(r.cls)
	if row < 0 or r.points.size() < 2:
		return
	if r.kinds.size() < 3:
		var all := _rows
		if r.forced != StreetKind.GROUND:
			all = _bridges if r.forced == StreetKind.BRIDGE else _tunnels
		all[row].append_array(_gaps.built(CityMapData.flat(r.points), r.cls))
		return
	for part: Dictionary in StreetKind.pieces(r.points, r.kinds):
		var points: Array[Vector3] = []
		points.assign(part["points"])
		var line := CityMapData.flat(points)
		match int(part["kind"]):
			StreetKind.BRIDGE:
				_bridges[row].append(line)
			StreetKind.TUNNEL:
				_tunnels[row].append(line)
			_:
				_rows[row].append_array(_gaps.built(line, r.cls))


func _add_areas() -> void:
	var paved: Array[PackedVector2Array] = []
	var green: Array[PackedVector2Array] = []
	for a: StreetPlanData.Area in _plan.areas:
		if a.name.contains("FLUGHAFEN"):
			paved.append(outline(a))
		elif a.name.contains("PARK"):
			green.append(outline(a))
	if _map != null:
		for z: Dictionary in _map.zones:
			if str(z.get("art", "")) == "park":
				green.append(MapZones.polygon(z))
		for g: Dictionary in _map.greenery_areas:
			if str(g.get("shape", "polygon")) == "polygon":
				green.append(GreeneryData.points_of(g))
	_areas(paved, [MapPalette.APRON])
	_areas(green, [MapPalette.GREEN])
	var squares: Array[PackedVector2Array] = []
	for p: StreetPlanData.Plaza in _plan.plazas:
		squares.append(StreetPlazas.outline(p))
	_areas(squares, [MapPalette.SQUARE])


## Corners of [param a].
static func outline(a: StreetPlanData.Area) -> PackedVector2Array:
	if a.polygon.size() >= 3:
		return a.polygon
	var r := a.rect
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)


func _add_trees(trees: Array[GlbPlacement]) -> void:
	var at := PackedVector2Array()
	var radii := PackedFloat32Array()
	for t: GlbPlacement in trees:
		if t.group != "baeume":
			continue
		at.append(Vector2(t.transform.origin.x, t.transform.origin.z))
		var wide := BuildingAssets.aabb(t.group + "/" + t.model).size.x
		radii.append(clampf(wide * 0.5, 1.0, 3.0))
	_native.call(&"dots", at, radii, TREES_FROM, Color(MapPalette.TREE, 0.75))


func _add_houses(houses: Array[GlbPlacement], relief: bool) -> void:
	var feet: Array[PackedVector2Array] = []
	var heights := PackedFloat32Array()
	var fills := PackedColorArray()
	for h: GlbPlacement in houses:
		if h.footprint.size() < 3 or YardModels.has(YardModels.key_of(h)):
			continue
		var high := BuildingAssets.aabb(h.group + "/" + h.model).end.y
		if high < PAVING_M:
			high = 0.0
		var t := pow(clampf(high / TOWER_M, 0.0, 1.0), 0.8)
		var tone := MapPalette.HOUSE.lerp(MapPalette.TOWER, t)
		for part: PackedVector2Array in h.outlines():
			feet.append(part)
			heights.append(high)
			fills.append(tone if high > 0.0 else MapPalette.SQUARE)
	if feet.is_empty():
		return
	var lines: Array[PackedVector2Array] = []
	var halves := PackedFloat32Array()
	for i: int in STREETS.size() if relief else 0:
		for kind: Array[Array] in [_rows, _bridges]:
			for l: PackedVector2Array in kind[i]:
				lines.append(l)
				halves.append(float(STREETS[i]["half"]) + STREET_RIM)
	var rim := Color(MapPalette.HOUSE_RIM, 0.8)
	_native.call(&"houses", feet, heights, fills, rim, RIM_FROM, lines, halves, relief)


func _add_streets(rows: Array[Array]) -> void:
	for i: int in STREETS.size():
		_lines(rows[i], STREETS[i]["edge"], STREETS[i]["edge_px"], MapPalette.CASING)
	for i: int in STREETS.size():
		if i == STREETS.size() - 1:
			for g: Vector3 in GLOW:
				_lines(rows[i], g.x, g.y, Color(MapPalette.MAIN_GLOW, g.z))
		_lines(rows[i], STREETS[i]["half"], STREETS[i]["px"], STREETS[i]["color"])


func _add_tracks() -> void:
	var lines: Array[PackedVector2Array] = []
	for t: StreetPlanData.Poly in _plan.tracks:
		lines.append(CityMapData.flat(t.points))
	_lines(lines, 1.2, 1.0, Color(MapPalette.RAIL, 0.85))
	_lines(lines, 2.4, 0.0, Color(MapPalette.RAIL, 0.6), SLEEPERS_FROM, 1.2)


## Bridges lie on top, with a bright railing.
func _add_bridges() -> void:
	var plain: Array[PackedVector2Array] = []
	for b: StreetPlanData.Poly in _plan.bridges:
		plain.append(CityMapData.flat(b.points))
	_bridge(plain, BRIDGE_HALF, 2.6, MapPalette.COLLECTOR)
	for i: int in STREETS.size():
		_bridge(_bridges[i], STREETS[i]["half"], STREETS[i]["px"], STREETS[i]["color"])


func _bridge(lines: Array, half: float, px: float, color: Color) -> void:
	_butt(lines, half + 2.2, px + 2.6, MapPalette.BRIDGE)
	_butt(lines, half + 1.4, px + 1.4, MapPalette.CASING)
	_lines(lines, half, px, color)


func _lines(lines: Array, half: float, px: float, color: Color, from := 0.0, dash := 0.0) -> void:
	if not lines.is_empty():
		_native.call(&"lines", lines, half, px, from, dash, true, color)


## Lines that end square, so that nothing shows beyond the end of a bridge.
func _butt(lines: Array, half: float, px: float, color: Color) -> void:
	if not lines.is_empty():
		_native.call(&"lines", lines, half, px, 0.0, 0.0, false, color)


func _areas(polys: Array[PackedVector2Array], colors: PackedColorArray) -> void:
	if not polys.is_empty():
		_native.call(&"areas", polys, colors, 0.0)


## The shapes collected so far as one mesh; null without any.
func _mesh() -> ArrayMesh:
	var d: Dictionary = _native.call(&"take")
	if (d["index"] as PackedInt32Array).is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = d["punkte"]
	arrays[Mesh.ARRAY_TEX_UV] = d["rand"]
	arrays[Mesh.ARRAY_COLOR] = d["farben"]
	arrays[Mesh.ARRAY_CUSTOM0] = d["mass"]
	arrays[Mesh.ARRAY_INDEX] = d["index"]
	var mesh := ArrayMesh.new()
	var format := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	return mesh
