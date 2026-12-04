class_name GlbPlacement
extends RefCounted
## Ein gesetztes GLB-Gebäude (nur Daten): Gruppe/Modell unter
## `res://assets/models/` und Weltlage. Spiegelung steckt im Transform
## (Determinante < 0). Gebaut von [IslandPlanner] und [BlockBuildingPlanner].

## Ordner unter `assets/models/` (z. B. `broadway`, `hochhaeuser`).
var group: String = ""
## Dateiname ohne `.glb`.
var model: String = ""
## Weltlage des GLB-Ursprungs.
var transform: Transform3D = Transform3D.IDENTITY
## Grundriss in Welt-xz (für Tests und Überlappungsprüfung).
var footprint: PackedVector2Array = PackedVector2Array()
## Gebiet aus dem Straßenplan.
var area_name: String = ""
## Optionaler Aufsatz (`insel_spitze_*`) und seine Lage relativ zum Gebäude.
var addon: String = ""
var addon_offset: Vector3 = Vector3.ZERO
## Rücksprung von der Blockkante (m); davor ist Platz für einen Vorgarten.
var setback: float = 0.0


## Pfad zum GLB.
func path() -> String:
	return "res://assets/models/%s/%s.glb" % [group, model]


## Transform aus Ursprung [origin] (xz), Modell-+X-Richtung [right] und
## Modell-−Z-Richtung [forward] (beide Welt-xz, Einheitsvektoren), Höhe [y].
static func frame(origin: Vector2, right: Vector2, forward: Vector2, y: float) -> Transform3D:
	var basis := Basis(
		Vector3(right.x, 0.0, right.y), Vector3.UP, Vector3(-forward.x, 0.0, -forward.y)
	)
	return Transform3D(basis, Vector3(origin.x, y, origin.y))


## Blender-xy-Punkt des Modells in Welt-xz unter [xf].
static func to_world(xf: Transform3D, blender_xy: Vector2) -> Vector2:
	var p := xf * Vector3(blender_xy.x, 0.0, -blender_xy.y)
	return Vector2(p.x, p.z)


## Ganzer Grundriss (Blender-xy) in Welt-xz.
static func polygon_to_world(xf: Transform3D, poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v: Vector2 in poly:
		out.append(to_world(xf, v))
	return out


## Fläche von [poly], die außerhalb von [outer] liegt (m²).
static func outside_area(poly: PackedVector2Array, outer: PackedVector2Array) -> float:
	var inside := 0.0
	for part: PackedVector2Array in Geometry2D.intersect_polygons(poly, outer):
		inside += absf(_area(part))
	return maxf(absf(_area(poly)) - inside, 0.0)


## true, wenn [poly] eines der Polygone in [others] schneidet.
static func overlaps(poly: PackedVector2Array, others: Array[PackedVector2Array]) -> bool:
	var box := bounds(poly)
	for o: PackedVector2Array in others:
		if not box.intersects(bounds(o)):
			continue  # Vortest: getrennte Umrissrechtecke schneiden sich nie
		if overlaps_one(poly, o):
			return true
	return false


## true, wenn sich [a] und [b] mit mehr als 0,25 m² schneiden.
static func overlaps_one(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for part: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		if absf(_area(part)) > 0.25:
			return true
	return false


static func bounds(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for v: Vector2 in poly:
		r = r.expand(v)
	return r


static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5
