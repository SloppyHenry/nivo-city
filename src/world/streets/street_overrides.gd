class_name StreetOverrides
extends RefCounted
## Handarbeit aus dem Straßeneditor (`archiv/strassen_editor/STRASSENEDITOR.md`): eine geordnete
## Liste geometrischer Operationen (`remove`, `move`, `add`), die auf
## [member StreetPlanData.roads] angewendet wird, bevor der Graph entsteht.
## Reine Funktionen; Rückgabe ist ein Protokoll (eine Zeile je Operation).

## Seitenabstand, bis zu dem ein Plan-Abschnitt als Teil der gelöschten Kante gilt.
const REMOVE_TOL := 6.0
## Mindest-Parallelität (|cos|) zwischen Plan-Straße und gelöschter Kante.
const REMOVE_PARALLEL := 0.85
## Abstand der Prüfpunkte entlang einer Plan-Straße beim Löschen.
const SAMPLE_STEP := 1.0
## Endbereich der Kante, der nicht gelöscht wird (Kreuzungspunkt bleibt).
const END_KEEP := 0.5
## Fangradius für `move`.
const MOVE_TOL := 3.0
## Kürzere Reste nach dem Löschen entfallen.
const MIN_PIECE := 1.0
## Wegearten (`kind` einer Operation); fehlt `kind`, gilt "strasse".
const KINDS: Array[String] = ["strasse", "gleis", "parkweg"]
## Klassen, die als Parkweg gelten (erste = Standard).
const PARK_CLASSES: Array[int] = [
	StreetGraph.Class.FOOTPATH, StreetGraph.Class.GRAVEL, StreetGraph.Class.FOREST
]


## Dateiname der Overrides zu einem Plan: `street_plan.json` -> `street_plan.overrides.json`.
static func path_for(plan_path: String) -> String:
	return plan_path.get_basename() + ".overrides.json"


## Liest [path] (falls vorhanden) und wendet die Operationen an. Fehlende Datei = leeres Protokoll.
static func apply_file(data: StreetPlanData, path: String, ground: GroundHeight) -> Array[String]:
	if not FileAccess.file_exists(path):
		return []
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary:
		push_error("StreetOverrides: kein JSON-Objekt in %s" % path)
		return ["Fehler: %s ist kein JSON-Objekt" % path]
	return apply(data, raw, ground)


## Wendet alle Operationen aus [overrides] (`{"ops": [...]}`) der Reihe nach an.
static func apply(
	data: StreetPlanData, overrides: Dictionary, ground: GroundHeight
) -> Array[String]:
	var out: Array[String] = []
	var ops: Array = overrides.get("ops", [])
	for i: int in ops.size():
		var op: Dictionary = ops[i]
		var kind := str(op.get("op", ""))
		var msg := ""
		match kind:
			"remove":
				msg = _remove(data, op)
			"move":
				msg = _move(data, op, ground)
			"add":
				msg = _add(data, op, ground)
			"roundabout":
				msg = "vorgemerkt (Generator baut noch keine Kreisel)"
			_:
				msg = "unbekannte Operation '%s'" % kind
		msg += _notes(op)
		out.append("%d %s: %s" % [i, kind, msg])
	return out


## Klassen-Index aus dem Namen ("GRID"); Gleis = -1, Parkweg ohne Klasse = FOOTPATH.
static func class_of(op: Dictionary) -> int:
	var cls := int(StreetPlanData.CLASS_NAMES.get(str(op.get("class", "")), -1))
	if kind_of(op) == "parkweg" and not PARK_CLASSES.has(cls):
		return PARK_CLASSES[0]
	return -1 if kind_of(op) == "gleis" else cls


## Wegeart der Operation ("strasse", "gleis", "parkweg").
static func kind_of(op: Dictionary) -> String:
	var k := str(op.get("kind", "strasse"))
	return k if KINDS.has(k) else "strasse"


## Liste, auf die eine Operation wirkt: Gleise oder Straßen/Wege.
static func _target(data: StreetPlanData, op: Dictionary) -> Array[StreetPlanData.Poly]:
	return data.tracks if kind_of(op) == "gleis" else data.roads


## Hinweise auf vorgemerkte, noch nicht gebaute Felder.
static func _notes(op: Dictionary) -> String:
	var out := ""
	if op.has("oneway"):
		out += "; Einbahn vorgemerkt"
	for key: String in ["tunnel", "crossings"]:
		if op.has(key):
			out += "; %s vorgemerkt" % key
	return out


## [[x, z], ...] -> Array[Vector2].
static func flat_points(raw: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: Array in raw:
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


## Schneidet den Abschnitt der Kante aus allen Plan-Straßen ihrer Klasse.
static func _remove(data: StreetPlanData, op: Dictionary) -> String:
	var cls := class_of(op)
	var edge := flat_points(op.get("points", []))
	if edge.size() < 2:
		return "Warnung: weniger als 2 Punkte"
	var kept: Array[StreetPlanData.Poly] = []
	var hits := 0
	for road: StreetPlanData.Poly in _target(data, op):
		if kind_of(op) != "gleis" and cls >= 0 and road.cls != cls:
			kept.append(road)
			continue
		var result := StreetOverrideGeometry.cut(road.points, edge)
		if not bool(result["hit"]):
			kept.append(road)
			continue
		hits += 1
		for pts: Array[Vector3] in result["pieces"]:
			if StreetMesher.path_length(pts) >= MIN_PIECE:
				kept.append(_poly_like(road, pts))
	if kind_of(op) == "gleis":
		data.tracks = kept
	else:
		data.roads = kept
	return "%d Straßen geschnitten" % hits if hits > 0 else "Warnung: keine Straße getroffen"


## Verschiebt alle Plan-Punkte um `from` nach `to` (Durchläufer bekommen einen Punkt).
static func _move(data: StreetPlanData, op: Dictionary, ground: GroundHeight) -> String:
	var src := flat_points([op.get("from", [0.0, 0.0])])[0]
	var dst := flat_points([op.get("to", [0.0, 0.0])])[0]
	var y := ground.height_at(dst.x, dst.y)
	var hits := 0
	for road: StreetPlanData.Poly in _target(data, op):
		if StreetOverrideGeometry.move_point(road.points, src, Vector3(dst.x, y, dst.y), MOVE_TOL):
			hits += 1
	return "%d Straßen verschoben" % hits if hits > 0 else "Warnung: kein Punkt getroffen"


## Hängt eine neue Plan-Straße an.
static func _add(data: StreetPlanData, op: Dictionary, ground: GroundHeight) -> String:
	var cls := class_of(op)
	if cls < 0 and kind_of(op) != "gleis":
		return "Warnung: unbekannte Klasse '%s'" % str(op.get("class", ""))
	var poly := StreetPlanData.Poly.new()
	poly.cls = cls
	poly.name = str(op.get("name", ""))
	for p: Array in op.get("points", []):
		var x := float(p[0])
		var z := float(p[1])
		var y := float(p[2]) if p.size() > 2 else ground.height_at(x, z)
		poly.points.append(Vector3(x, y, z))
	if poly.points.size() < 2:
		return "Warnung: weniger als 2 Punkte"
	_target(data, op).append(poly)
	return "%s mit" % kind_of(op).capitalize() + " %d Punkten" % poly.points.size()


static func _poly_like(road: StreetPlanData.Poly, pts: Array[Vector3]) -> StreetPlanData.Poly:
	var p := StreetPlanData.Poly.new()
	p.cls = road.cls
	p.name = road.name
	p.points = pts
	return p
