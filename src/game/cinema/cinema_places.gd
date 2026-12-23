class_name CinemaPlaces
extends RefCounted
## The cinema halls of the city: which hall a point lies in and where its screen hangs.
## The measures come from the building models (`resources/kino/saele.json`, model space).

const FILE := "res://resources/kino/saele.json"


## One hall of one building in the city.
class Hall:
	extends RefCounted
	## Building as the server names it (`group/model@x,z`).
	var building: String
	var id: String
	var transform: Transform3D
	var area: AABB
	## Middle of the screen on the wall and direction to the audience, model space.
	var center: Vector3
	var facing: Vector3
	var size: Vector2
	## Radius of a curved screen (m), 0 = flat.
	var radius: float

	func contains(point: Vector3) -> bool:
		return area.has_point(transform.affine_inverse() * point)


var halls: Array[Hall] = []

static var _rows: Array = []


## Takes over all cinemas among the [param placements] of the city.
func scan(placements: Array[GlbPlacement]) -> void:
	halls.clear()
	for p: GlbPlacement in placements:
		for row: Dictionary in rows():
			if row["modell"] == p.model:
				halls.append(_hall(row, "%s/%s" % [p.group, p.model], p.transform))


## The hall at [param point]; null outside of all.
func hall_at(point: Vector3) -> Hall:
	for hall: Hall in halls:
		if hall.contains(point):
			return hall
	return null


static func rows() -> Array:
	if _rows.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if data is Dictionary:
			_rows = (data as Dictionary).get("saele", [])
	return _rows


static func _hall(row: Dictionary, key: String, xf: Transform3D) -> Hall:
	var hall := Hall.new()
	hall.building = InteriorGame.site_id(key, xf)
	hall.id = row["saal"]
	hall.transform = xf
	var from := _vector(row["von"])
	hall.area = AABB(from, _vector(row["bis"]) - from)
	hall.center = _vector(row["mitte"])
	hall.facing = _vector(row["blick"])
	hall.size = Vector2(float(row["breite"]), float(row["hoehe"]))
	hall.radius = float(row["radius"])
	return hall


static func _vector(raw: Array) -> Vector3:
	return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
