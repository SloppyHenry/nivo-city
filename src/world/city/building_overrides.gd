class_name BuildingOverrides
extends RefCounted
## Handplatzierte Gebäude aus dem Gebäude-Editor: Speichern/Laden als JSON und
## Anwenden auf automatisch geplante Gebäude (Handarbeit hat Vorrang).

## Dateiendung der Gebäude-Override-Datei.
const FILE_SUFFIX := ".buildings.json"
## Höchstabstand der Mittelpunkte, damit ein Entfernen-Eintrag ein Gebäude trifft (m).
const REMOVE_TOL := 1.0


## Pfad der Override-Datei zu einem Plan-Pfad.
static func path_for(plan_path: String) -> String:
	return plan_path.get_basename() + FILE_SUFFIX


## Lädt die Einträge aus [path]; fehlende Datei liefert ein leeres Array.
static func load_entries(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return out
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("BuildingOverrides: Datei nicht lesbar: %s" % path)
		return out
	var text := f.get_as_text()
	f.close()
	var raw: Variant = JSON.parse_string(text)
	if not raw is Dictionary:
		push_error("BuildingOverrides: kein JSON-Objekt in %s" % path)
		return out
	var placements: Variant = (raw as Dictionary).get("placements", [])
	if not placements is Array:
		return out
	for item: Variant in placements:
		if not item is Dictionary:
			continue
		var d: Dictionary = item as Dictionary
		var key := str(d.get("key", "")).strip_edges()
		if key.is_empty():
			continue
		var entry: Dictionary = {
			"key": key,
			"x": float(d.get("x", 0.0)),
			"z": float(d.get("z", 0.0)),
			"rot": float(d.get("rot", 0.0)),
		}
		out.append(entry)
	return out


## Entfernte Generator-Gebäude: Mittelpunkte ihrer Grundrisse (Liste `removed` in der Datei).
static func load_removed(path: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not FileAccess.file_exists(path):
		return out
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary:
		return out
	var removed: Variant = (raw as Dictionary).get("removed", [])
	if not removed is Array:
		return out
	for item: Variant in removed:
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			out.append(Vector2(float(d.get("x", 0.0)), float(d.get("z", 0.0))))
	return out


## Mittelpunkt eines Grundrisses.
static func centroid_of(poly: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for p: Vector2 in poly:
		sum += p
	return sum / maxf(1.0, float(poly.size()))


## Gehört der Grundriss [poly] zu einem entfernten Gebäude (Mittelpunkt auf 1 m genau)?
static func is_removed(poly: PackedVector2Array, removed: Array[Vector2]) -> bool:
	if poly.is_empty():
		return false
	var c := centroid_of(poly)
	for r: Vector2 in removed:
		if c.distance_to(r) <= REMOVE_TOL:
			return true
	return false


## Schreibt [entries] (und die Liste [removed] als {x, z}) nach [path]; true bei Erfolg.
static func save_entries(
	path: String, entries: Array[Dictionary], removed: Array[Dictionary] = []
) -> bool:
	var data: Dictionary = {"version": 1, "placements": entries}
	if not removed.is_empty():
		data["removed"] = removed
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	return true


## Transform aus einem Eintrag; y-Höhe optional.
static func transform_of(entry: Dictionary, y: float = 0.0) -> Transform3D:
	var x := float(entry.get("x", 0.0))
	var z := float(entry.get("z", 0.0))
	var rot := float(entry.get("rot", 0.0))
	var basis := Basis(Vector3.UP, deg_to_rad(rot))
	return Transform3D(basis, Vector3(x, y, z))


## Die vier Ecken des lokalen xz-Rechtecks [rect] in Welt-xz.
static func footprint_of(xf: Transform3D, rect: Rect2) -> PackedVector2Array:
	var pos := rect.position
	var end := rect.end
	var corners: Array[Vector2] = [
		Vector2(pos.x, pos.y),
		Vector2(end.x, pos.y),
		Vector2(end.x, end.y),
		Vector2(pos.x, end.y),
	]
	var out := PackedVector2Array()
	for c: Vector2 in corners:
		var w := xf * Vector3(c.x, 0.0, c.y)
		out.append(Vector2(w.x, w.z))
	return out


## Baut aus einem Eintrag ein [GlbPlacement].
static func to_placement(entry: Dictionary, rect: Rect2) -> GlbPlacement:
	var p := GlbPlacement.new()
	var key := str(entry.get("key", ""))
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = transform_of(entry)
	p.footprint = footprint_of(p.transform, rect)
	p.area_name = "HANDARBEIT"
	return p


## Wendet manuelle Platzierungen auf die automatischen an: überlappende
## automatische fallen weg, manuelle werden angehängt. [removed] = vom Editor
## entfernte Generator-Gebäude (Mittelpunkte), sie fallen ebenfalls weg.
static func apply(
	auto: Array[GlbPlacement], manual: Array[GlbPlacement], removed: Array[Vector2] = []
) -> Array[GlbPlacement]:
	var manual_footprints: Array[PackedVector2Array] = []
	for m: GlbPlacement in manual:
		manual_footprints.append(m.footprint)
	var out: Array[GlbPlacement] = []
	for a: GlbPlacement in auto:
		if is_removed(a.footprint, removed):
			continue
		if not a.footprint.is_empty() and GlbPlacement.overlaps(a.footprint, manual_footprints):
			continue
		out.append(a)
	for m: GlbPlacement in manual:
		out.append(m)
	return out
