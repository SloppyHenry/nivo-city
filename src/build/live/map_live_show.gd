class_name MapLiveShow
extends Node
## Lets the player watch the AI: the camera travels to the building site (can be switched off,
## and rests while the player moves it), new houses appear one after another and every new
## thing gets a short ring of light. Only looks: the map itself is complete at once.

## Time for one change to appear, in s, and limits per change.
const SPREAD := 2.4
const MAX_STEP := 0.22
const MAX_HOUSES := 120
const MAX_RINGS := 40
## A slow frame counts at most this much, or everything would appear at once, in s.
const SLOWEST := 0.1
const RING_RADIUS := 9.0
## The camera leaves the player alone for this long after their own move, in s.
const REST := 6.0
const HEIGHT_MIN := 130.0
const HEIGHT_MAX := 520.0

## Survives loading another map, like the connection itself.
static var follow := true

var _m: BuildMode
var _hider := BuildingHider.new()
## Still to come: {"spot": Vector2, "list": Array[GlbPlacement]}.
var _queue: Array[Dictionary] = []
var _step := 0.1
var _wait := 0.0
var _rest := 0.0
var _goal := Vector2.INF
var _seen := Vector2.INF


func setup(m: BuildMode) -> void:
	_m = m
	name = "Zusehen"
	_hider.setup(m.houses.cells.city())
	_seen = m.cam.target


## Shows change [param d] ([method MapLiveDiff.compare]); [param at] is the place the tool named.
func play(d: Dictionary, at: Vector2) -> void:
	finish()
	var spots: Array[Vector2] = d["spots"]
	_travel(d["box"], at, not spots.is_empty())
	for e: Dictionary in _nearest(d["houses"]):
		var p := _m.houses.sync.placed(e)
		if p == null:
			continue
		var list: Array[GlbPlacement] = [p]
		list.append_array(_m.houses.sync.kit_of(p))
		for one: GlbPlacement in list:
			_hider.hide(one)
		_queue.append({"spot": Vector2(float(e["x"]), float(e["z"])), "list": list})
	if _queue.is_empty():
		var each := maxi(1, ceili(float(spots.size()) / MAX_RINGS))
		for i: int in range(0, spots.size(), each):
			_queue.append({"spot": spots[i], "list": [] as Array[GlbPlacement]})
	if _queue.is_empty() and at != Vector2.INF:
		_queue.append({"spot": at, "list": [] as Array[GlbPlacement]})
	_step = clampf(SPREAD / maxf(1.0, _queue.size()), 0.02, MAX_STEP)
	_wait = 0.3


## The houses closest to the middle of the picture, from there outwards.
func _nearest(houses: Array) -> Array:
	var eye := _goal if _m.cam.is_flying() else _m.cam.target
	var far := func(e: Dictionary) -> float:
		return Vector2(float(e["x"]), float(e["z"])).distance_squared_to(eye)
	var list := houses.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return far.call(a) < far.call(b))
	return list.slice(0, MAX_HOUSES)


func _travel(box: Rect2, at: Vector2, known: bool) -> void:
	if not follow or _rest > 0.0 or (not known and at == Vector2.INF):
		return
	_goal = box.get_center() if known else at
	var size := maxf(box.size.x, box.size.y) if known else 120.0
	_m.cam.fly_to(_goal)
	_m.cam.zoom_by(clampf(size * 1.1, HEIGHT_MIN, HEIGHT_MAX) - _m.cam.height)


## Everything that still waits appears now.
func finish() -> void:
	for q: Dictionary in _queue:
		_reveal(q)
	_queue.clear()


func _process(delta: float) -> void:
	_watch_player(delta)
	_wait -= minf(delta, SLOWEST)
	while _wait <= 0.0 and not _queue.is_empty():
		_wait += _step
		var q: Dictionary = _queue.pop_front()
		_reveal(q)
		var spot: Vector2 = q["spot"]
		var y := _m.terrain.field.height_at(spot.x, spot.y) if _m.terrain.field != null else 0.0
		_m.houses.house.juice.glow(Vector3(spot.x, y + 0.6, spot.y), RING_RADIUS)
	_wait = maxf(_wait, 0.0)


func _reveal(q: Dictionary) -> void:
	for p: GlbPlacement in q["list"]:
		_hider.show(p)


## The player moved the camera: no travelling for a moment.
func _watch_player(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	var now := _m.cam.target
	if not _m.cam.is_flying() and now != _seen and now != _goal:
		_rest = REST
	_seen = now


func _exit_tree() -> void:
	finish()
