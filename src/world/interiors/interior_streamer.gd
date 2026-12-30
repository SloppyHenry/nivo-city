class_name InteriorStreamer
extends Node3D
## Mixed approach for interiors (`docs/concepts/INTERIORS.md`, "Approach: a mix"):
## ground floors seamless (preload when approaching, show once ready,
## release after walking away), upper floors via [method ride], special locations
## via [method open_instance]. The outer shells stand in the city; the
## streamer only shows the interior. No building on the main thread.

signal floor_shown(model_key: String, floor_index: int)
signal lift_arrived(site: int, floor_index: int)

## Seamless interiors loaded or loading at once (dense streets have many doors).
const MAX_ROOMS := 2
## Preload from this distance to the door (m) if the view roughly faces the door.
const PREFETCH_DIST := 25.0
## Beyond this distance and after this time an interior is released.
const RELEASE_DIST := 35.0
const RELEASE_AFTER := 5.0
## Position of the special locations below the map (m).
const INSTANCE_Y := -400.0
## Shortest ride (ms): even a ready floor takes a short ride, otherwise it feels like a cut.
const MIN_RIDE_MS := 900
## The floor choice must stay unchanged this long before building (ms).
const SETTLE_MS := 300

var loader := InteriorLoader.new()
## Building: {key, xf: Transform3D, shell: Node|null, room: InteriorRoom|null, fern_seit: float}.
var _sites: Array[Dictionary] = []
var _index := InteriorIndex.new()
var _loaded: PackedInt32Array = []
## Running ride: {site, body: Node3D}; empty = none.
var _ride: Dictionary = {}
## Waiting requests: {site, etage, hülle}.
var _wanted: Array[Dictionary] = []


func _ready() -> void:
	InteriorGeneratedModel.prepare()
	InteriorFurniture.preload_models()
	loader.name = "Lader"
	add_child(loader)
	loader.floor_ready.connect(_on_floor_ready)


## Registers an enterable building of the city; returns the index.
## [shell]: its outer shell in the city (window lights turn to glass while the interior is there).
## A node is hidden, an [InteriorCityShell] is switched off.
func add_site(model_key: String, xf: Transform3D, shell: Object = null) -> int:
	_sites.append({"key": model_key, "xf": xf, "shell": shell, "room": null, "fern_seit": 0.0})
	var entry := loader.catalog.entry(model_key) if loader.catalog != null else {}
	_index.add(xf, entry, bool(entry.get("instanz", false)))
	return _sites.size() - 1


## Flag of [site]: "wohnung" (elevators with key W), "haus" (bought whole, never walked in).
func set_flag(site: int, flag: String, on: Variant) -> void:
	_sites[site][flag] = on


func site_count() -> int:
	return _sites.size()


func site_key(site: int) -> String:
	return _sites[site]["key"]


func site_transform(site: int) -> Transform3D:
	return _sites[site]["xf"]


func room_of(site: int) -> InteriorRoom:
	return _sites[site]["room"]


## Call every frame with position and facing (xz) of the figure.
func update(pos: Vector3, forward: Vector3, now_s: float) -> void:
	for i: int in _loaded.duplicate():
		_keep_or_release(i, pos, now_s)
	var keep := _index.pick(pos, forward, PREFETCH_DIST, MAX_ROOMS)
	for i: int in keep:
		if _sites[i]["room"] == null and not loader.is_busy() and not _sites[i].get("haus", false):
			_want(i, 0, false)
	while _loaded.size() > MAX_ROOMS and _release_farthest(pos, keep):
		pass


func loaded() -> PackedInt32Array:  ## Sites with a room.
	return _loaded


## Flat distance to the closest door of [site].
func door_distance(site: int, pos: Vector3) -> float:
	return _index.distance(site, pos)


func _keep_or_release(i: int, pos: Vector3, now_s: float) -> void:
	var s := _sites[i]
	if bool(s.get("instanz", false)):
		return
	var inside := (s["room"] as InteriorRoom).follow(pos)
	_set_inside(s, inside)
	if inside or _index.held(i) or _index.distance(i, pos) <= RELEASE_DIST:
		s["fern_seit"] = 0.0
	elif float(s["fern_seit"]) == 0.0:
		s["fern_seit"] = now_s
	elif now_s - float(s["fern_seit"]) >= RELEASE_AFTER:
		_release(i)


## Releases the farthest room that is neither wanted, waited for nor around the figure.
func _release_farthest(pos: Vector3, keep: PackedInt32Array) -> bool:
	var far := -1
	var far_d := 0.0
	for i: int in _loaded:
		var s := _sites[i]
		if keep.has(i) or _index.held(i) or s.get("instanz", false) or s.get("drin", false):
			continue
		var d := _index.distance(i, pos)
		if d > far_d:
			far = i
			far_d = d
	if far >= 0:
		_release(far)
	return far >= 0


## If the figure is inside the building, its city shell is off and the room shows
## the shell of the current floor only (clear windows). Nothing changes from outside.
func _set_inside(s: Dictionary, inside: bool) -> void:
	if bool(s.get("drin", false)) == inside:
		return
	s["drin"] = inside
	_show_city_shell(s, not inside and not bool(s.get("versteckt", false)))
	if s["room"] != null:
		(s["room"] as InteriorRoom).show_shell(inside)


func _show_city_shell(s: Dictionary, on: bool) -> void:
	if s["shell"] is Node3D or s["shell"] is InteriorCityShell:
		s["shell"].call("set_visible" if s["shell"] is Node3D else "set_shown", on)


## Hides the city shell of [site] while an apartment larger than its unit stands in it.
func hide_building(site: int, hidden: bool) -> void:
	var s := _sites[site]
	s["versteckt"] = hidden
	_show_city_shell(s, not hidden and not bool(s.get("drin", false)))


func is_riding() -> bool:
	return not _ride.is_empty()


## Elevator [lift] in [site] to [floor_index]: doors close, build the floor in the background
## and swap it behind the doors, [body] rides along, doors open.
func ride_lift(site: int, lift: int, floor_index: int, body: Node3D) -> void:
	var room := room_of(site)
	if room == null or lift < 0 or lift >= room.lifts.size():
		return
	floor_index = clampi(floor_index, 0, room.floors() - 1)
	if is_riding():  # Another choice during the ride: only change the target, doors stay closed.
		if int(_ride["site"]) == site:
			_ride["ziel"] = floor_index
		return
	if floor_index == room.current_floor:
		return
	_ride = {"site": site, "body": body, "ziel": floor_index}
	var cab := room.lifts[lift]
	cab.ride_doors(false)
	await cab.doors_moved
	var target := -1
	var chosen := -1
	var chosen_at := 0
	var t_end := Time.get_ticks_msec() + MIN_RIDE_MS
	while target < 0 or room.current_floor != target or Time.get_ticks_msec() < t_end:
		var now := Time.get_ticks_msec()
		if int(_ride["ziel"]) != chosen:  # choice changed: wait briefly in case more comes
			chosen = int(_ride["ziel"])
			chosen_at = now
		cab.panel.set_state(room.current_floor, chosen)
		if chosen != target and now - chosen_at >= SETTLE_MS:
			target = chosen
			t_end = maxi(t_end, now + MIN_RIDE_MS / 2)
			_want(site, target, false)
		await get_tree().process_frame
	_ride = {}
	cab.panel.set_state(room.current_floor, -1)
	cab.ride_doors(true)
	await cab.doors_moved
	lift_arrived.emit(site, target)


## Loads a floor someone waits for; the room then stays, however far the figure is.
func request_floor(site: int, floor_index: int) -> void:
	_index.hold(site)
	_want(site, floor_index, false)


func ride_target() -> int:
	return int(_ride.get("ziel", -1))


## Special location [model_key] as an instance below the map (with shell); returns the index.
## [at]: position in xz (otherwise slot [slot]); the instance always sits at [const INSTANCE_Y].
func open_instance(model_key: String, slot := 0, at := Vector3.INF) -> int:
	var xz := at if at != Vector3.INF else Vector3(slot * 100.0, 0.0, 0.0)
	return open_at(model_key, Transform3D(Basis(), Vector3(xz.x, INSTANCE_Y, xz.z)))


## Special location [model_key] at [xf] in the city (an apartment at its real door,
## so its windows look onto the real street).
func open_at(model_key: String, xf: Transform3D) -> int:
	var site := add_site(model_key, xf)
	_sites[site]["instanz"] = true
	_want(site, 0, true)
	return site


func close(site: int) -> void:
	_release(site)


func _want(site: int, floor_index: int, shell: bool) -> void:
	var key: String = _sites[site]["key"]
	for w: Dictionary in _wanted.duplicate():
		if w["site"] == site and w["etage"] == floor_index:
			return
		if w["site"] == site and not bool(w["huelle"]):
			_wanted.erase(w)  # an older choice in the same building is outdated
	_wanted.append({"site": site, "etage": floor_index, "huelle": shell})
	if not loader.floor_data(key, floor_index, shell).is_empty():
		_on_floor_ready(key, floor_index)
	else:
		loader.request(key, floor_index, shell)


func _on_floor_ready(model_key: String, floor_index: int) -> void:
	for w: Dictionary in _wanted.duplicate():
		var s := _sites[int(w["site"])]
		if s["key"] != model_key or int(w["etage"]) != floor_index:
			continue
		var data := loader.floor_data(model_key, floor_index, bool(w["huelle"]))
		if data.is_empty():
			continue
		_wanted.erase(w)
		_show(s, data)
		if not _loaded.has(int(w["site"])):
			_loaded.append(int(w["site"]))
		floor_shown.emit(model_key, floor_index)


func _show(s: Dictionary, data: Dictionary) -> void:
	var room: InteriorRoom = s["room"]
	if room == null:
		room = InteriorRoom.new(s["shell"] != null)
		room.name = "Innen_" + String(s["key"]).get_file()
		room.transform = s["xf"]
		room.home_key = bool(s.get("wohnung", false))
		add_child(room)
		s["room"] = room
		SnowShelter.cover_room(room, loader.model(s["key"]), s["key"] if s["shell"] != null else "")
	var before := room.current_floor
	room.show_floor(loader.model(s["key"]), data)
	var body: Node3D = _ride.get("body")
	if body != null and is_same(_sites[int(_ride["site"])], s) and before >= 0:
		body.global_position.y += room.floor_y(room.current_floor) - room.floor_y(before)


func _release(site: int) -> void:
	var s := _sites[site]
	if s["room"] != null:
		(s["room"] as InteriorRoom).queue_free()
		s["room"] = null
	_loaded.erase(site)
	_set_inside(s, false)
	s["fern_seit"] = 0.0
	for other: int in _loaded:
		if _sites[other]["key"] == s["key"]:
			return
	loader.release(s["key"])


## First door of [site] in world coordinates (floor).
func door_world(site: int) -> Vector3:
	var local: Vector3 = _first_door(_sites[site]).get("pos", Vector3.ZERO)
	return (_sites[site]["xf"] as Transform3D) * local


## Direction of the first door of [site] outward (world).
func door_outward(site: int) -> Vector3:
	var door := _first_door(_sites[site])
	var dir: Vector3 = door.get("richtung", Vector3.BACK)
	return ((_sites[site]["xf"] as Transform3D).basis * dir).normalized()


func _first_door(s: Dictionary) -> Dictionary:
	var entry := loader.catalog.entry(s["key"]) if loader.catalog != null else {}
	var doors: Array = entry.get("tueren", [])
	return doors[0] if not doors.is_empty() else {}
