class_name InteriorIndex
extends RefCounted
## Finds enterable buildings near a point by their doors. The grid lives in Rust
## ([code]InteriorGridNative[/code]); without the library all are searched.

const NATIVE := &"InteriorGridNative"
## A door counts when the view roughly faces it, or when it is this close (m).
const FACING_DOT := 0.2
const CLOSE := 6.0
const HOLD_MS := 20000

var _grid: RefCounted = null
## Door points (world) per site; empty for special places.
var _doors: Array[PackedVector3Array] = []
## Sites someone waits for: site -> end of the wait (ms).
var _held: Dictionary = {}


func _init() -> void:
	if ClassDB.class_exists(NATIVE):
		_grid = ClassDB.instantiate(NATIVE)


## Adds the next site with the doors of catalog [entry] placed at [xf].
func add(xf: Transform3D, entry: Dictionary, special := false) -> void:
	var points := PackedVector3Array()
	for d: Dictionary in entry.get("tueren", []):
		points.append(xf * (d["pos"] as Vector3))
	if points.is_empty():
		points.append(xf.origin)
	_doors.append(PackedVector3Array() if special else points)
	if _grid != null and not special:
		for p: Vector3 in points:
			_grid.call(&"insert", _doors.size() - 1, p.x, p.z)


## Sites with a door within [radius] of [pos], nearest first, without repeats.
func near(pos: Vector3, radius: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	if _grid != null:
		found = _grid.call(&"near", pos.x, pos.z, radius)
	else:
		for i: int in _doors.size():
			if distance(i, pos) <= radius:
				found.append(i)
	var out := PackedInt32Array()
	for i: int in found:
		if not out.has(i):
			out.append(i)
	return out


## Up to [count] sites to have loaded: nearest first, only those ahead or close.
func pick(pos: Vector3, forward: Vector3, radius: float, count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in near(pos, radius):
		var to_door := _closest_door(i, pos) - pos
		var facing := Vector2(forward.x, forward.z).dot(Vector2(to_door.x, to_door.z).normalized())
		if facing >= FACING_DOT or distance(i, pos) < CLOSE:
			out.append(i)
		if out.size() >= count:
			break
	return out


## Keeps [site] loaded for [ms], wherever the figure is: someone waits for it. The longest wait
## ([constant InteriorHome.LOAD_TIMEOUT_MS]) fits in.
func hold(site: int, ms := HOLD_MS) -> void:
	_held[site] = Time.get_ticks_msec() + ms


func held(site: int) -> bool:
	return Time.get_ticks_msec() < int(_held.get(site, 0))


## Flat distance from [pos] to the closest door of [site].
func distance(site: int, pos: Vector3) -> float:
	var best := INF
	for p: Vector3 in _doors[site]:
		best = minf(best, Vector2(p.x - pos.x, p.z - pos.z).length())
	return best


func _closest_door(site: int, pos: Vector3) -> Vector3:
	var best := _doors[site][0]
	for p: Vector3 in _doors[site]:
		if p.distance_squared_to(pos) < best.distance_squared_to(pos):
			best = p
	return best
