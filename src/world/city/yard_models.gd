class_name YardModels
extends RefCounted
## Models of the building groups that are open yards one drives and walks into (drive-in
## cinema): not solid as a whole, but with the outline of what stands there ([SolidShapes]),
## and with floors of their own for cars and figures ([RoadHeight]). The same on the server.

## Model key -> {lot: Rect2 and floor (m) of the lane, raised: [[Rect2, height], …], left_out:
## pieces of the furniture list that are not put up} in model space (xz).
const YARDS: Dictionary[String, Dictionary] = {
	"freizeit/autokino":
	{
		"lot": Rect2(-29.0, -34.5, 58.0, 69.0),
		"floor": 0.05,
		"raised": [[Rect2(-23.6, -34.5, 47.2, 13.6), 0.2], [Rect2(-6.0, -29.0, 12.0, 4.5), 0.34]],
		"left_out": ["parkschranke"],  # admission is free
	},
}
## Yards stand this far above the zero of the map, or the city ground shows through them (m).
const LIFT := 0.2
## How far a floor may lie below or above the asked height (m), as in [RoadHeight].
const BELOW := 2.5
const ABOVE := 1.2

## Yards of the city: [key, transform, inverse, bounds (Rect2, xz)].
static var _placed: Array[Array] = []


## No wall as a whole: a yard, a quay of the harbour, the paving of an airport.
static func has(key: String) -> bool:
	return YARDS.has(key) or HarbourModels.is_quay(key) or AirportModels.is_open(key)


static func key_of(p: GlbPlacement) -> String:
	return p.group + "/" + p.model


static func lift(key: String) -> float:
	if YARDS.has(key):
		return LIFT
	return HarbourModels.lift(key) + AirportModels.lift(key)


## Takes over the yards among [param placed]; their floors count from now on.
static func use(placed: Array[GlbPlacement]) -> void:
	_placed.clear()
	for p: GlbPlacement in placed:
		var key := key_of(p)
		if YARDS.has(key):
			var foot := BuildingOverrides.footprint_of(p.transform, YARDS[key]["lot"])
			var row := [key, p.transform, p.transform.affine_inverse(), GlbPlacement.bounds(foot)]
			_placed.append(row)


## Yards of the city as [key, transform, …].
static func placed() -> Array[Array]:
	return _placed


## Floor of a yard at (x, z) near [param near] (INF = any); NAN outside.
static func height_at(x: float, z: float, near: float = INF) -> float:
	for row: Array in _placed:
		if not (row[3] as Rect2).has_point(Vector2(x, z)):
			continue
		var p := (row[2] as Transform3D) * Vector3(x, 0.0, z)
		var yard: Dictionary = YARDS[row[0]]
		if not (yard["lot"] as Rect2).has_point(Vector2(p.x, p.z)):
			continue
		var y := (row[1] as Transform3D).origin.y + float(yard["floor"])
		for part: Array in yard["raised"]:
			if (part[0] as Rect2).has_point(Vector2(p.x, p.z)):
				y = (row[1] as Transform3D).origin.y + float(part[1])
		if near == INF or (y >= near - BELOW and y <= near + ABOVE):
			return y
	return NAN


## Furniture of the yard with the root [param extras] as in [method HouseList.read].
static func furniture(key: String, extras: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: Dictionary in HouseList.read(extras):
		if not (YARDS[key]["left_out"] as Array).has(g["teil"]):
			out.append(g)
	return out


## Outline of the furniture for [SolidShapes]: x, z, half x, half z per piece.
static func furniture_outline(key: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var groups := furniture(key, GlbMeta.extras(root))
	root.free()
	for g: Dictionary in groups:
		var name := str(g["teil"])
		if HouseFurniture.PASSABLE.any(func(n: String) -> bool: return name.begins_with(n)):
			continue
		for xf: Transform3D in g["xfs"]:
			if xf.origin.y > SolidShapes.BAND.y:  # hangs above everyone
				continue
			for box: AABB in _boxes(name):
				var b := xf * box
				var mid := b.get_center()
				out.append_array([mid.x, mid.z, b.size.x * 0.5, b.size.z * 0.5])
	return out


static func _boxes(piece: String) -> Array[AABB]:
	var out := HouseFurniture.outline(piece)
	if out.is_empty() and InteriorPiece.exists(piece):
		var model := load(InteriorPiece.path(piece)) as InteriorPiece
		if model != null and model.is_solid():
			out.append(model.box)
	return out
