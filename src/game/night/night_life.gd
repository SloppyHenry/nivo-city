class_name NightLife
extends Node3D
## Shows the people in the pubs, bars and clubs near the camera. Who is there comes from the
## rules ([NightVenues]), the same for everybody; this node only builds the bodies: outside
## within [constant OUTSIDE_M], inside only once the room is there.

const OUTSIDE_M := 42.0
## Inside a house seen through door and windows, and from inside.
const INSIDE_M := 24.0
const TICK_S := 0.5
## People on another floor count as this much further away (m).
const OTHER_FLOOR_M := 10.0
## At most this many figures; the nearest ones win.
const MOST := 36
## Somebody shown keeps the place against others this much nearer (m).
const KEEP_M := 3.0

var venues: NightVenues
## Seconds of the server clock, hour of the day and weather settings.
var clock: Callable = func() -> float: return 0.0
var hours: Callable = func() -> float: return 0.0
var weather: Callable = func() -> Dictionary: return {}
var streamer: InteriorStreamer
## Stands used by players: {house id: {stand: player id}}.
var taken: Dictionary = {}
var _figures: Dictionary[String, NightFigure] = {}
## Wanted people without a body yet: {key, venue, stand, person, clip, since}.
var _waiting: Array[Dictionary] = []
var _until := 0.0


func _process(delta: float) -> void:
	_until -= delta
	if _until <= 0.0 and venues != null:
		_until = TICK_S
		_refresh()
	# One body per frame: building one takes a moment.
	if not _waiting.is_empty():
		_build(_waiting.pop_front())


## Ids of the houses whose rooms are loaded.
func open_rooms() -> Dictionary:
	var out := {}
	if streamer != null:
		for i: int in streamer.loaded():
			var key := streamer.site_key(i)
			var xf := streamer.site_transform(i)
			out[InteriorGame.site_id(key, xf)] = true
			var list: Array = out.get(key, [])
			list.append(Vector2(xf.origin.x, xf.origin.z))
			out[key] = list
	return out


## True if [param v] has a loaded interior room (exact site_id or same model within 4 m).
static func _room_open(v: NightVenues.Venue, rooms: Dictionary) -> bool:
	if rooms.has(v.id):
		return true
	for pt: Vector2 in rooms.get(v.model, []):
		if pt.distance_to(v.at) <= 4.0:
			return true
	return false


## The interior model of [param v] if it is loaded, else null.
func model_of(v: NightVenues.Venue) -> InteriorModel:
	return streamer.loader.model(v.model) if streamer != null else null


## Stands of [param v] taken by players.
func taken_in(v: NightVenues.Venue) -> PackedInt32Array:
	var out := PackedInt32Array()
	for key: String in taken.get(v.id, {}):
		out.append(int(key))
	return out


## The people in [param v] now ([method NightVenues.Venue.guests]).
func people(v: NightVenues.Venue) -> PackedFloat32Array:
	var seconds: float = clock.call()
	var wet := NightVenues.wet(WeatherSettings.sample(seconds, weather.call()))
	return v.guests(seconds, hours.call(), wet, taken_in(v))


func figure_count() -> int:
	return _figures.size()


func _refresh() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var wanted := _nearest(cam.global_position)
	var keys := {}
	_waiting.clear()
	for w: Dictionary in wanted:
		keys[w["key"]] = true
		var figure: NightFigure = _figures.get(w["key"])
		if figure != null and figure.person == int(w["person"]):
			figure.play(w["clip"], w["since"])
		elif figure != null:
			_dismiss(w["key"])
		else:
			_waiting.append(w)
	for key: String in _figures.keys():
		if not keys.has(key):
			_dismiss(key)


## The people to show from [param eye], nearest first, at most [constant MOST].
func _nearest(eye: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rooms := open_rooms()
	var flat := Vector2(eye.x, eye.z)
	for v: NightVenues.Venue in venues.near(flat, OUTSIDE_M):
		var list := people(v)
		for k: int in range(0, list.size(), 4):
			var w := _one(v, list, k, eye, rooms)
			if not w.is_empty():
				out.append(w)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["far"] < b["far"])
	if out.size() > MOST:
		out.resize(MOST)
	return out


func _one(
	v: NightVenues.Venue, list: PackedFloat32Array, k: int, eye: Vector3, rooms: Dictionary
) -> Dictionary:
	var i := int(list[k])
	var room := bool(v.stands[i]["innen"]) and v.model != PartyShip.MODEL
	var far := v.spot(i).distance_to(eye)
	if room and _floor(v, v.stands[i]["pos"]) != _floor(v, v.current_xf().affine_inverse() * eye):
		far += OTHER_FLOOR_M
	if far > (INSIDE_M if room else OUTSIDE_M) or room and not _room_open(v, rooms):
		return {}
	var key := "%s#%d" % [v.id, i]
	return {
		"key": key,
		"far": far - (KEEP_M if _figures.has(key) else 0.0),
		"venue": v,
		"stand": i,
		"person": int(list[k + 1]),
		"clip": NightVenues.clip_name(int(list[k + 2])),
		"since": list[k + 3],
	}


## Floor of [param v] on which the point [param at] (model space) is.
func _floor(v: NightVenues.Venue, at: Vector3) -> int:
	var m := model_of(v)
	if m == null or m.stair_levels() < 2:
		return 0
	return InteriorMesh.floor_of(at.y, m.floor_height, m.stair_levels())


func _build(w: Dictionary) -> void:
	var v: NightVenues.Venue = w["venue"]
	var figure := NightFigure.new()
	add_child(figure)
	figure.setup(w["person"])
	figure.global_position = v.spot(w["stand"])
	figure.rotation.y = v.yaw(w["stand"])
	figure.play(w["clip"], w["since"])
	_figures[w["key"]] = figure


func _dismiss(key: String) -> void:
	_figures[key].leave()
	_figures.erase(key)
