class_name StreetPlanData
extends RefCounted
## Geladener Straßenplan aus `resources/city/street_plan.json` (S1.2).
##
## Reine Daten, keine Nodes. Punkte sind [x, z] oder [x, z, y]; ein
## fehlendes y kommt von [GroundHeight] (D9). Laden schlägt fehl ->
## `push_error` + null.


## Ein Straße/Gleis/Brücke: Klasse, Name, Polylinie als Vector3.
class Poly:
	extends RefCounted
	## Klasse aus [enum StreetGraph.Class]; Gleise haben -1.
	var cls: int = -1
	## Name der Straße (leer = unbenannt).
	var name: String = ""
	## Punkte als Vector3 (x, y, z), y aus Datei oder [GroundHeight].
	var points: Array[Vector3] = []


## Ein Platz: Mittelpunkt, Art und Maße.
class Plaza:
	extends RefCounted
	## Name des Platzes.
	var name: String = ""
	## Mittelpunkt als Vector3.
	var center: Vector3 = Vector3.ZERO
	## "bw" (Broadway-Ellipse) oder "rund" (Kreis).
	var kind: String = "rund"
	## Radius bei "rund".
	var radius: float = 0.0
	## Halbachsen bei "bw".
	var rx: float = 0.0
	var ry: float = 0.0
	## Drehung der Ellipse in Grad.
	var angle_deg: float = 0.0


## Ein Gebiet: Name und Rechteck (x0, z0, x1, z1).
class Area:
	extends RefCounted
	## Name des Gebiets.
	var name: String = ""
	## Rechteck in der xz-Ebene.
	var rect: Rect2 = Rect2()
	## Umriss in der xz-Ebene (Gegenden außerhalb des Quadrats); leer = nur [member rect].
	var polygon: PackedVector2Array = PackedVector2Array()


## Ein Anschluss nach außen (Gate) oder Wendehammer.
class Point:
	extends RefCounted
	## Name (Gate) oder leer.
	var name: String = ""
	## Punkt als Vector3.
	var point: Vector3 = Vector3.ZERO
	## Radius beim Wendehammer, sonst 0.
	var radius: float = 0.0


## Halbe Kantenlänge der Stadtkarte in Metern.
var half_extent: float = 0.0
## Steigungsgrenze je Klasse: D9 oder `meta.max_grade` des Plans ([StreetGrades]).
var max_grade: Array[float] = StreetGrades.MAX_GRADE
## Straßen (alle Klassen außer Gleise).
var roads: Array[Poly] = []
## Gleise des Bahnhofs.
var tracks: Array[Poly] = []
## Plätze.
var plazas: Array[Plaza] = []
## Gebiete.
var areas: Array[Area] = []
## Anschlüsse nach außen.
var gates: Array[Point] = []
## Wendehammer.
var cul_de_sacs: Array[Point] = []
## Kanalband als Rechteck.
var canal_rect: Rect2 = Rect2()
## Brücken (z. B. Broadway-Brücke über den Kanal).
var bridges: Array[Poly] = []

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
}


## Lädt den Plan aus [path]; [ground] liefert fehlende Höhen. Fehler -> null.
## Der Standardplan kommt mit [with_overrides] aus der Karte Neontal ([MapSource]);
## sonst gilt [method load_legacy].
static func load_file(
	path: String, ground: GroundHeight, with_overrides: bool = true
) -> StreetPlanData:
	if with_overrides:
		var map := MapSource.map_for(path)
		if map != null:
			return MapPlan.to_plan(map, ground)
	return load_legacy(path, ground, with_overrides)


## Alter Weg: Plan-Datei plus daneben `<plan>.overrides.json` (Straßeneditor),
## außer [with_overrides] ist false ([StreetOverrides]).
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


## Eine Polylinie aus einem JSON-Dictionary; y aus Datei oder [ground].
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


## Ein Platz aus einem JSON-Dictionary.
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


## Ein Gate/Wendehammer aus einem JSON-Dictionary.
static func _point(g: Dictionary, ground: GroundHeight) -> Point:
	var p := Point.new()
	p.name = str(g.get("name", ""))
	var pt: Array = g.get("point", [0.0, 0.0])
	p.point = Vector3(float(pt[0]), ground.height_at(float(pt[0]), float(pt[1])), float(pt[1]))
	return p
