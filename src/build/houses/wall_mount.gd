class_name WallMount
extends RefCounted
## Signs and signals for house walls ([constant PropModels.WALL]) in build mode: they snap to the
## nearest wall, face away from the house and hang at a height that key R changes. Pure.

## Up to here from the pointer a wall is found (m).
const REACH := 8.0
## Gap to the wall (m), so sign and wall do not flicker.
const GAP := 0.03
const MIN_HEIGHT := 1.0
const MAX_HEIGHT := 30.0
const STEP := 1.0
const FINE_STEP := 0.25
## A sign this close to a house's outline hangs on it (m).
const ON_WALL := 0.3


static func applies(key: String) -> bool:
	return PropModels.wall_height(key) > 0.0


## The next height above [param now] (NAN = the usual one of [param key]); starts again at the bottom.
static func next_height(key: String, now: float, fine: bool) -> float:
	var h := PropModels.wall_height(key) if is_nan(now) else now
	h += FINE_STEP if fine else STEP
	return MIN_HEIGHT if h > MAX_HEIGHT else h


## Label next to the pointer: name and height.
static func text(key: String, height: float) -> String:
	var y := PropModels.wall_height(key) if is_nan(height) else height
	return "%s · %s m hoch (R)" % [GreeneryCatalog.label_of(key), ("%.2f" % y).replace(".", ",")]


## The sign as a ghost at the placement [param s] of [method place].
static func show(preview: HousePreview, key: String, s: Dictionary) -> void:
	preview.show_ghost(key, s["pos"], s["rot"], s["ok"], s["y"])


## Placement for pointer [param p] at the houses [param walls]: {"pos", "rot" (degrees), "y", "ok"}.
## [param free] hangs it where the pointer is, turned by [param turn] (key R).
static func place(
	key: String,
	p: Vector2,
	walls: Array[PackedVector2Array],
	height: float,
	free: bool,
	turn: float = 0.0
) -> Dictionary:
	var y := PropModels.wall_height(key) if is_nan(height) else height
	var out := {"pos": p, "rot": 0.0 if is_nan(turn) else turn, "y": y, "ok": free}
	if free:
		return out
	var best := REACH
	var half := BuildingAssets.rect(key).size.x * 0.5
	for poly: PackedVector2Array in walls:
		for i: int in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var d := Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p)
			if d >= best or a.distance_to(b) < 0.1:
				continue
			best = d
			var n := _outward(a, b, poly)
			out["pos"] = _along(p, a, b, half) + n * GAP
			out["rot"] = rad_to_deg(atan2(-n.x, -n.y))
			out["ok"] = true
	return out


## Indices of the wall signs in [param objects] that hang on the house with [param footprint].
static func on_house(objects: Array[Dictionary], footprint: PackedVector2Array) -> Array[int]:
	var out: Array[int] = []
	for i: int in objects.size():
		var o := objects[i]
		if not applies(str(o["key"])):
			continue
		var p := Vector2(float(o["x"]), float(o["z"]))
		for k: int in footprint.size():
			var next := footprint[(k + 1) % footprint.size()]
			var foot := Geometry2D.get_closest_point_to_segment(p, footprint[k], next)
			if foot.distance_to(p) <= ON_WALL:
				out.append(i)
				break
	return out


## The point of the wall a–b next to [param p], so far from the corners that the sign fits.
static func _along(p: Vector2, a: Vector2, b: Vector2, half: float) -> Vector2:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var edge := minf(half, length * 0.5)
	return a + dir * clampf((p - a).dot(dir), edge, length - edge)


static func _outward(a: Vector2, b: Vector2, poly: PackedVector2Array) -> Vector2:
	var n := (b - a).normalized().orthogonal()
	return -n if Geometry2D.is_point_in_polygon((a + b) * 0.5 + n * 0.05, poly) else n
