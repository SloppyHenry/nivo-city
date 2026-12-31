class_name StreetPlanData
extends RefCounted
## Loaded street plan from `resources/city/street_plan.json`.
##
## Pure data, no nodes. Points are [x, z] or [x, z, y]; a
## missing y comes from [GroundHeight]. If loading fails ->
## `push_error` + null.


## A street/track/bridge: class, name, polyline as Vector3.
class Poly:
	extends RefCounted
	## Class from [enum StreetGraph.Class]; tracks have -1.
	var cls: int = -1
	## Name of the street in German (empty = unnamed).
	var name: String = ""
	## Name of the street in English (empty = auto-derived or unnamed).
	var name_en: String = ""
	## Points as Vector3 (x, y, z), y from the file or [GroundHeight].
	var points: Array[Vector3] = []
	## Index of the map segment (-1 = not from a map).
	var seg: int = -1
	## Map nodes at both ends (-1 = not from a map): lines sharing one meet at one height.
	var ends := Vector2i(-1, -1)
	## true: heights are a stored profile ([SegmentProfile]) and stay as they are.
	var fixed: bool = false
	## Kind the street was built as ([StreetKind]: 0 automatic, BRIDGE, TUNNEL).
	var forced: int = 0
	## Construction kind per stretch ([StreetKind]): three floats each (start, end, kind);
	## empty = not classified (flat maps).
	var kinds: PackedFloat32Array = PackedFloat32Array()
	## Portal style of its tunnels ([TunnelPortal]: AUTO, CONCRETE, STONE).
	var portal: int = 0


## A square: center, kind and dimensions.
class Plaza:
	extends RefCounted
	## Name of the square.
	var name: String = ""
	## Center as Vector3.
	var center: Vector3 = Vector3.ZERO
	## "bw" (Broadway ellipse) or "rund" (circle).
	var kind: String = "rund"
	## Radius for "rund".
	var radius: float = 0.0
	## Half axes for "bw".
	var rx: float = 0.0
	var ry: float = 0.0
	## Rotation of the ellipse in degrees.
	var angle_deg: float = 0.0


## An area: name and rectangle (x0, z0, x1, z1).
class Area:
	extends RefCounted
	## Name of the area.
	var name: String = ""
	## Rectangle in the xz plane.
	var rect: Rect2 = Rect2()
	## Outline in the xz plane (regions outside the square); empty = only [member rect].
	var polygon: PackedVector2Array = PackedVector2Array()


## A connection to the outside (gate) or turnaround.
class Point:
	extends RefCounted
	## Name (gate) or empty.
	var name: String = ""
	## Point as Vector3.
	var point: Vector3 = Vector3.ZERO
	## Radius for a turnaround, otherwise 0.
	var radius: float = 0.0


## Half edge length of the city map in meters.
var half_extent: float = 0.0
## Grade limit per class: defaults or the plan's `meta.max_grade` ([StreetGrades]).
var max_grade: Array[float] = StreetGrades.MAX_GRADE
## Streets (all classes except tracks).
var roads: Array[Poly] = []
## Tracks of the station.
var tracks: Array[Poly] = []
## Squares.
var plazas: Array[Plaza] = []
## Gebiete.
var areas: Array[Area] = []
## Connections to the outside.
var gates: Array[Point] = []
## Wendehammer.
var cul_de_sacs: Array[Point] = []
## Canal band as a rectangle.
var canal_rect: Rect2 = Rect2()
## Bridges (e.g. the Broadway bridge over the canal).
var bridges: Array[Poly] = []
## Stops marked in the map editor ([member MapData.stops]).
var stops: Array[Dictionary] = []
## Ends where a partial plan trimmed a road ([StreetCutEnds] key -> true).
var cut_ends: Dictionary = {}
## Lookup of the construction kinds ([method StreetKindIndex.of]; null = not built yet).
var kind_index: StreetKindIndex = null

const CLASS_NAMES: Dictionary = {
	"MAIN": StreetGraph.Class.MAIN,
	"BOULEVARD": StreetGraph.Class.BOULEVARD,
	"COLLECTOR": StreetGraph.Class.COLLECTOR,
	"GRID": StreetGraph.Class.GRID,
	"RESIDENTIAL": StreetGraph.Class.RESIDENTIAL,
	"LANE": StreetGraph.Class.LANE,
	"FOOTPATH": StreetGraph.Class.FOOTPATH,
	"GRAVEL": StreetGraph.Class.GRAVEL,
	"FOREST": StreetGraph.Class.FOREST,
	"HIGHWAY": StreetGraph.Class.HIGHWAY,
	"RAMP": StreetGraph.Class.RAMP,
	"STAIRS": StreetGraph.Class.STAIRS,
	"PEDESTRIAN": StreetGraph.Class.PEDESTRIAN,
}


## Loads the plan from [path]; [ground] provides missing heights. Error -> null.
## With [with_overrides] the default plan comes from the Neontal map ([MapSource]);
## otherwise [method load_legacy] applies.
static func load_file(
	path: String, ground: GroundHeight, with_overrides: bool = true
) -> StreetPlanData:
	if with_overrides:
		var map := MapSource.map_for(path)
		if map != null:
			return MapPlan.to_plan(map, ground)
	return load_legacy(path, ground, with_overrides)


## Old way: plan file plus `<plan>.overrides.json` next to it (street editor),
## unless [with_overrides] is false ([StreetOverrides]).
static func load_legacy(
	path: String, ground: GroundHeight, with_overrides: bool = true
) -> StreetPlanData:
	if not FileAccess.file_exists(path):
		push_error("StreetPlanData: Datei fehlt: %s" % path)
		return null
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary:
		push_error("StreetPlanData: kein JSON-Objekt in %s" % path)
		return null
	var data := StreetPlanData.new()
	var meta: Dictionary = raw.get("meta", {})
	data.half_extent = float(meta.get("half_extent", 0.0))
	data.max_grade = StreetGrades.from_meta(meta)
	for r: Dictionary in raw.get("roads", []):
		data.roads.append(_poly(r, ground))
	for r: Dictionary in raw.get("tracks", []):
		var p := _poly(r, ground)
		p.cls = -1
		data.tracks.append(p)
	for r: Dictionary in raw.get("bridges", []):
		data.bridges.append(_poly(r, ground))
	for p: Dictionary in raw.get("plazas", []):
		data.plazas.append(_plaza(p, ground))
	for a: Dictionary in raw.get("areas", []):
		var area := Area.new()
		area.name = str(a.get("name", ""))
		var rc: Array = a.get("rect", [0.0, 0.0, 0.0, 0.0])
		area.rect = Rect2(
			float(rc[0]), float(rc[1]), float(rc[2]) - float(rc[0]), float(rc[3]) - float(rc[1])
		)
		for q: Array in a.get("polygon", []):
			area.polygon.append(Vector2(float(q[0]), float(q[1])))
		data.areas.append(area)
	for g: Dictionary in raw.get("gates", []):
		data.gates.append(_point(g, ground))
	for c: Dictionary in raw.get("cul_de_sacs", []):
		var p := _point(c, ground)
		p.radius = float(c.get("radius", 0.0))
		data.cul_de_sacs.append(p)
	var canal: Array = raw.get("canal", {}).get("rect", [])
	if canal.size() == 4:
		data.canal_rect = Rect2(
			float(canal[0]),
			float(canal[1]),
			float(canal[2]) - float(canal[0]),
			float(canal[3]) - float(canal[1])
		)
	if with_overrides:
		for line: String in StreetOverrides.apply_file(
			data, StreetOverrides.path_for(path), ground
		):
			if line.contains("Warnung") or line.contains("Fehler"):
				push_warning("StreetOverrides: " + line)
	return data


## A polyline from a JSON dictionary; y from the file or [ground].
static func _poly(r: Dictionary, ground: GroundHeight) -> Poly:
	var p := Poly.new()
	p.cls = int(CLASS_NAMES.get(str(r.get("class", "")), -1))
	p.name = str(r.get("name", ""))
	for pt: Array in r.get("points", []):
		var x := float(pt[0])
		var z := float(pt[1])
		var y := float(pt[2]) if pt.size() > 2 else ground.height_at(x, z)
		p.points.append(Vector3(x, y, z))
	return p


## A square from a JSON dictionary.
static func _plaza(p: Dictionary, ground: GroundHeight) -> Plaza:
	var pl := Plaza.new()
	pl.name = str(p.get("name", ""))
	var c: Array = p.get("center", [0.0, 0.0])
	pl.center = Vector3(float(c[0]), ground.height_at(float(c[0]), float(c[1])), float(c[1]))
	pl.kind = str(p.get("kind", "rund"))
	pl.radius = float(p.get("radius", 0.0))
	pl.rx = float(p.get("rx", 0.0))
	pl.ry = float(p.get("ry", 0.0))
	pl.angle_deg = float(p.get("angle_deg", 0.0))
	return pl


## A gate/turnaround from a JSON dictionary.
static func _point(g: Dictionary, ground: GroundHeight) -> Point:
	var p := Point.new()
	p.name = str(g.get("name", ""))
	var pt: Array = g.get("point", [0.0, 0.0])
	p.point = Vector3(float(pt[0]), ground.height_at(float(pt[0]), float(pt[1])), float(pt[1]))
	return p
