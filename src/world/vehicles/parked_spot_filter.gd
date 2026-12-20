class_name ParkedSpotFilter
extends RefCounted
## Keeps parked cars off street furniture: a spot is dropped when a lamp, tree, bench or
## signal pole stands inside the car's footprint plus [constant MARGIN].

## Half length and half width of a parked car in m.
const HALF_LEN := 2.3
const HALF_WIDTH := 0.95
## Extra room around the car (pole or trunk radius, doors) in m.
const MARGIN := 0.5
## Grid cell of the lookup in m.
const CELL := 8.0


## Everything standing at the kerb in [param life]: lamps, trees, furniture, signal poles (xz).
static func obstacles(life: CityLife) -> PackedVector2Array:
	var out := life.posts.duplicate()
	for f: StreetFurniturePlanner.FurnitureSpec in life.furniture_plan:
		out.append(Vector2(f.position.x, f.position.z))
	if life.traffic_layout != null:
		for p: Vector3 in life.traffic_layout.vehicle_positions + life.traffic_layout.ped_positions:
			out.append(Vector2(p.x, p.z))
	return out


## Cell -> points (xz) of [param points].
static func grid(points: PackedVector2Array) -> Dictionary:
	var out := {}
	for p: Vector2 in points:
		var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
		var list: PackedVector2Array = out.get(c, PackedVector2Array())
		list.append(p)
		out[c] = list
	return out


## Is the car at [param at] (xz in x, z) facing [param yaw] clear of all points in [param cells]?
static func is_clear(cells: Dictionary, at: Vector3, yaw: float) -> bool:
	var dir := Vector2(sin(yaw), cos(yaw))
	var c := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			for p: Vector2 in cells.get(c + Vector2i(dx, dz), PackedVector2Array()):
				var d := p - Vector2(at.x, at.z)
				var along := absf(d.dot(dir))
				var side := absf(d.dot(Vector2(-dir.y, dir.x)))
				if along < HALF_LEN + MARGIN and side < HALF_WIDTH + MARGIN:
					return false
	return true
