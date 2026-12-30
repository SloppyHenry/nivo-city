class_name StaffLife
extends Node3D
## Shows the people who work in the buildings near the camera ([StaffPlan]). Bodies exist only
## in buildings whose rooms are loaded, for the nearest people, one more per frame; whoever is
## off screen rests ([NightFigure]).

## Seen from this close (m); people on another floor count as so much farther away.
const SEEN_M := 26.0
const OTHER_FLOOR_M := 14.0
## Nearer than this (m) they cast shadows.
const SHADOW_M := 7.0
const FLOOR_M := 2.6
## At most this many bodies; somebody shown keeps the place against others so much nearer (m).
const MOST := 14
const KEEP_M := 3.0
const TICK_S := 0.5
## Turning at the corners of a way (1/s).
const TURN_RATE := 9.0
## Somebody spoken to turns to the player for so long (s).
const TALK_S := 4.5
const TALKS := "reden-loop"

## Seconds of the server clock.
var clock: Callable = func() -> float: return 0.0
var streamer: InteriorStreamer
## Building -> {key, xf, control}.
var _sites: Dictionary[String, Dictionary] = {}
var _known := -1
## Control room -> beginning of the alarm there, once seen (s).
var _began: Dictionary[String, float] = {}
var _figures: Dictionary[String, NightFigure] = {}
var _waiting: Array[String] = []
var _until := 0.0
## Who talks to the player: {key, left, to}.
var _talk := {}


func _process(delta: float) -> void:
	_until -= delta
	if _until <= 0.0:
		_until = TICK_S
		_refresh()
	if not _waiting.is_empty():
		_build(_waiting.pop_front())
	if not _figures.is_empty():
		_move(delta)
	if not _talk.is_empty():
		_talk["left"] = float(_talk["left"]) - delta
		if float(_talk["left"]) <= 0.0:
			_talk = {}


## Machine [param name] of the control room [param id]: [position, seconds since].
static func device(id: String, name: String) -> Array:
	var d := WorksState.device(id, StaffMood.CONTROL, name)
	return [d[1], Time.get_ticks_msec() * 0.001 - float(d[2])]


func mood(site: Dictionary) -> StaffMood:
	var control := str(site["control"])
	if control.is_empty():
		return StaffMood.new()
	var now := StaffMood.at(clock.call(), func(name: String) -> Array: return device(control, name))
	if is_nan(now.on):
		_began.erase(control)
	elif is_nan(now.off) and not _began.has(control):
		_began[control] = now.on
	if _began.has(control) and not (now.off < _began[control]):
		now.on = _began[control]
	return now


## Key ([method StaffPlan.key_of]) of the person nearest to [param here] within
## [param reach] m, and how far: [key, metres]; ["", INF] without one.
func nearest(here: Vector3, reach: float) -> Array:
	var best := ["", INF]
	for key: String in _figures:
		var way := _figures[key].global_position - here
		var far := Vector2(way.x, way.z).length()
		if absf(way.y) < FLOOR_M * 0.6 and far <= reach and far < float(best[1]):
			best = [key, far]
	return best


## Lets the person [param key] turn to [param to] and speak.
func talk(key: String, to: Vector3) -> void:
	_talk = {"key": key, "left": TALK_S, "to": to}


func figure_count() -> int:
	return _figures.size()


## The buildings with staff among the houses one can walk into.
func _find_sites() -> void:
	if streamer == null or streamer.site_count() == _known:
		return
	_known = streamer.site_count()
	_sites.clear()
	var controls := {}
	for i: int in _known:
		var key := streamer.site_key(i)
		if key == StaffMood.CONTROL:
			var at := streamer.site_transform(i).origin
			controls[WorksState.id_of(key, at)] = at
	for i: int in _known:
		var key := streamer.site_key(i)
		if not StaffPlan.people(key).is_empty():
			var xf := streamer.site_transform(i)
			var control := StaffMood.control_of(key, xf.origin, controls)
			_sites[WorksState.id_of(key, xf.origin)] = {
				"key": key, "xf": xf, "control": control, "site": i
			}


func _refresh() -> void:
	_find_sites()
	var cam := get_viewport().get_camera_3d()
	if cam == null or _sites.is_empty():
		return
	var wanted: Array = []
	var rooms := streamer.loaded()
	for id: String in _sites:
		if rooms.has(int(_sites[id]["site"])):
			_ask(id, rooms_of(int(_sites[id]["site"])), cam.global_position, wanted)
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	if wanted.size() > MOST:
		wanted.resize(MOST)
	var keys := {}
	_waiting.clear()
	for w: Array in wanted:
		keys[w[0]] = true
		if not _figures.has(w[0]):
			_waiting.append(w[0])
	for key: String in _figures.keys():
		if not keys.has(key):
			_figures[key].leave()
			_figures.erase(key)
			continue
		var far := _figures[key].global_position.distance_to(cam.global_position)
		_figures[key].cast_shadows(far < SHADOW_M)


## The room list of building number [param site].
func rooms_of(site: int) -> Array:
	var room := streamer.room_of(site)
	return room.model.rooms() if room != null and room.model != null else []


## Adds the people of building [param id] to be seen from [param eye] to [param out]:
## [key, metres].
func _ask(id: String, rooms: Array, eye: Vector3, out: Array) -> void:
	var site := _sites[id]
	var xf: Transform3D = site["xf"]
	var eye_in := xf.affine_inverse() * eye
	var list := StaffPlan.poses(site["key"], clock.call(), mood(site))
	for i: int in list.size():
		var at := xf * list[i].at
		var far := at.distance_to(eye)
		if absf(eye.y - at.y - 1.5) > FLOOR_M:
			far += OTHER_FLOOR_M
		if far > SEEN_M or not StaffSight.between(rooms, eye_in, list[i].at):
			continue
		var key := StaffPlan.key_of(id, i)
		out.append([key, far - (KEEP_M if _figures.has(key) else 0.0)])


func _build(key: String) -> void:
	var who := StaffPlan.parse(key)
	var person: Dictionary = StaffPlan.people(_sites[who[0]]["key"])[who[1]]
	var figure := NightFigure.new()
	add_child(figure)
	figure.setup(hash(key) & 0xffffff, StaffLook.of(key, str(person["dress"])))
	_figures[key] = figure
	figure.set_meta(&"neu", true)


func _move(delta: float) -> void:
	var by_site := {}
	for key: String in _figures:
		var who := StaffPlan.parse(key)
		if not by_site.has(who[0]):
			var site := _sites[who[0]]
			by_site[who[0]] = StaffPlan.poses(site["key"], clock.call(), mood(site))
		var pose: StaffPlan.Pose = by_site[who[0]][who[1]]
		_place(key, _sites[who[0]]["xf"], pose, delta)


func _place(key: String, xf: Transform3D, pose: StaffPlan.Pose, delta: float) -> void:
	var figure := _figures[key]
	var speaks: bool = _talk.get("key", "") == key and pose.pace == 0.0
	if speaks and not StaffPlan.sits(pose.clip):
		var way := xf.basis.inverse() * ((_talk["to"] as Vector3) - xf * pose.at)
		pose.turn = atan2(way.x, way.z)
		pose.clip = TALKS
	var goal := xf * pose.stand()
	var yaw := goal.basis.get_euler().y
	if figure.has_meta(&"neu"):
		figure.remove_meta(&"neu")
		figure.rotation.y = yaw
	figure.rotation.y = lerp_angle(figure.rotation.y, yaw, 1.0 - exp(-TURN_RATE * delta))
	figure.global_position = goal.origin
	if pose.clip.is_empty():
		figure.walk(pose.pace)
	else:
		figure.play(pose.clip, pose.since)
