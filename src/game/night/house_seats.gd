class_name HouseSeats
extends NightVenues.Venue
## An ordinary house whose chairs, benches and beds can be used ([BuildingPlaces]). Handled
## like a pub: the server gives out the places ([NightDesk]), players take them ([NightUse])
## and by day citizens sit in public houses ([NightLife]). A stand's `pos` is where a citizen
## stands who sits with the clip of `NightlifeNative.sitters`, its `polster` the point on the
## cushion or mattress.

## Hips of the base figure in the clip `sitzen-loop`: height above the seat's cushion that they
## need and where they are from the figure's feet (forward is +z). See `test_house_seats.gd`.
const HIPS := Vector3(0.0, 0.52, -0.06)

## With more stands than this they are looked up by squares of this size (m).
## A square has to be wider than [constant NightUse.REACH] + [constant NightUse.MAX_SLACK],
## because only the squares next to it are searched.
const MANY := 200
const SQUARE_M := 2.0

static var _stands_of: Dictionary[String, Array] = {}
## Stands of large halls by square: {model: {Vector2i: PackedInt32Array}}.
static var _squares_of: Dictionary[String, Dictionary] = {}

var _kinds := PackedByteArray()


## The stands of house [param key], shared by all houses of that model.
static func stands_of(key: String) -> Array:
	if _stands_of.has(key):
		return _stands_of[key]
	var out: Array = []
	for s: Dictionary in BuildingPlaces.seats(key):
		var turn := Basis(Vector3.UP, deg_to_rad(float(s["rot"])) + PI)
		var hips := Vector3(HIPS.x, HIPS.y - SitFit.HIP_LIFT, HIPS.z)
		if str(s["art"]) == BuildingPlaces.BED:
			hips = Vector3(0.0, hips.y, 0.0)
		elif str(s["art"]) == BuildingPlaces.RECLINED:
			hips = Vector3.ZERO
		var rec := {"art": s["art"], "innen": true, "polster": s["pos"], "rot": s["rot"]}
		rec["pos"] = (s["pos"] as Vector3) - turn * hips
		rec["clips"] = PackedStringArray()
		rec["frei"] = true
		rec["instrument"] = str(s.get("instrument", ""))
		out.append(rec)
	_stands_of[key] = out
	return out


## Forgets the stands ([method BuildingPlaces.use] in tests).
static func clear() -> void:
	_stands_of.clear()
	_squares_of.clear()


func place(i: int, body: Avatar) -> Transform3D:
	var at := Transform3D(Basis(Vector3.UP, yaw(i)), xf * (stands[i]["polster"] as Vector3))
	if reclines(i):
		return at.scaled_local(body.global_basis.get_scale())
	return at * (HomeUseLook.lying(body) if lies(i) else HomeUseLook.sitting(body))


func around(here: Vector3) -> PackedInt32Array:
	if stands.size() <= MANY:
		return super(here)
	if not _squares_of.has(model):
		_squares_of[model] = {}
		for i: int in stands.size():
			var key := _square(stands[i]["pos"])
			var list: PackedInt32Array = _squares_of[model].get(key, PackedInt32Array())
			list.append(i)
			_squares_of[model][key] = list
	var out := PackedInt32Array()
	for k: int in 9:
		var next := _square(here) + Vector2i(k % 3 - 1, k / 3 - 1)
		out.append_array(_squares_of[model].get(next, PackedInt32Array()))
	return out


static func _square(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / SQUARE_M), floori(p.z / SQUARE_M))


func slack(i: int) -> float:
	return NightUse.MAX_SLACK if lies(i) else 0.0


## Whether stand [param i] is a bed.
func lies(i: int) -> bool:
	return str(stands[i]["art"]) == BuildingPlaces.BED


func reclines(i: int) -> bool:
	return str(stands[i]["art"]) == BuildingPlaces.RECLINED


## Chairs may be used at any hour; citizens are there only while the house is open.
func open(_hours: float) -> float:
	return 1.0


func guests(
	seconds: float, hours: float, _rain: float, taken: PackedInt32Array
) -> PackedFloat32Array:
	if _kinds.is_empty():
		for i: int in stands.size():
			var empty := lies(i) or not str(stands[i]["instrument"]).is_empty()
			_kinds.append(0 if empty else 2 if reclines(i) else 1)
	return ClassDB.class_call_static(
		NightVenues.NATIVE, &"sitters", model, at, _kinds, seconds, hours, taken
	)


func act(_i: int, _seconds: float) -> PackedFloat32Array:
	return PackedFloat32Array()
