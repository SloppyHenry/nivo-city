class_name RoofBillboards
extends RefCounted
## Big video boards on roofs: an entry `werbetafel` of the map (`props`: x, z, rot and the size as
## `text`, e.g. "16x9") puts a board of the Broadway package on the roof of the house below it,
## `hoehe` metres above the ground of the house (left out: on its highest point).
## Only drawn: neither the city plan nor the simulation knows it, nothing at street level changes.

const PROP := "werbetafel"
const MODELS := "broadway/werbetafel_"


## The boards of the map of [param plan_path] on the roofs of [param houses].
static func of_map(plan_path: String, houses: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var map := MapSource.map_for(plan_path)
	return [] as Array[GlbPlacement] if map == null else boards_of(map.props, houses)


## One placement per entry that has a house below it; the front (-z) looks along `rot`.
static func boards_of(props: Array[Dictionary], houses: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for entry: Dictionary in props:
		var key := MODELS + str(entry.get("text", ""))
		if str(entry.get("typ", "")) != PROP or not BuildingAssets.exists(key):
			continue
		var at := Vector2(float(entry["x"]), float(entry["z"]))
		var house := house_at(houses, at)
		if house == null:
			push_warning("RoofBillboards: no house below %s" % at)
			continue
		var highest := BuildingAssets.aabb(house.group + "/" + house.model).end.y
		var top := float(entry.get("hoehe", highest))
		var board := GlbPlacement.new()
		board.group = key.get_slice("/", 0)
		board.model = key.get_slice("/", 1)
		board.transform = Transform3D(
			Basis(Vector3.UP, deg_to_rad(float(entry["rot"]))),
			Vector3(at.x, house.transform.origin.y + top, at.y)
		)
		out.append(board)
	return out


## The house whose ground plan covers [param at].
static func house_at(houses: Array[GlbPlacement], at: Vector2) -> GlbPlacement:
	for p: GlbPlacement in houses:
		if Vector2(p.transform.origin.x, p.transform.origin.z).distance_squared_to(at) > 6400.0:
			continue
		var local := p.transform.affine_inverse() * Vector3(at.x, p.transform.origin.y, at.y)
		if BuildingAssets.rect(p.group + "/" + p.model).has_point(Vector2(local.x, local.z)):
			return p
	return null
