class_name RoofBillboards
extends RefCounted
## Big video boards on roofs: an entry `werbetafel` of the map (`props`: x, z, rot and the size as
## `text`, e.g. "16x9") puts a board of the Broadway package on the roof of the house below it,
## `hoehe` metres above the ground of the house (left out: on its highest point).
## It belongs to the roof kit: no footprint, nothing at street level changes.

const PROP := "werbetafel"
const MODELS := "broadway/werbetafel_"
## Pieces of the roof kit this close to a board (m, beyond its half width) make way for it.
const CLEAR := 1.5


## [param kit] with the boards of the map of [param plan_path] on the roofs of [param houses].
static func added(
	kit: Array[GlbPlacement], plan_path: String, houses: Array[GlbPlacement]
) -> Array[GlbPlacement]:
	var map := MapSource.map_for(plan_path)
	var boards: Array[GlbPlacement] = []
	if map != null:
		boards = boards_of(map.props, houses)
	if boards.is_empty():
		return kit
	var out: Array[GlbPlacement] = []
	for p: GlbPlacement in kit:
		if p.group != RoofKitPlanner.GROUP or not _in_the_way(p, boards):
			out.append(p)
	out.append_array(boards)
	return out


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


static func _in_the_way(p: GlbPlacement, boards: Array[GlbPlacement]) -> bool:
	for board: GlbPlacement in boards:
		var half := BuildingAssets.aabb(board.group + "/" + board.model).size.x * 0.5
		var local := board.transform.affine_inverse() * p.transform.origin
		if absf(local.x) < half + CLEAR and absf(local.z) < half and local.y > -2.0:
			return true
	return false
