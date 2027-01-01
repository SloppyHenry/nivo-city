class_name InteriorHome
extends Node
## Your own apartment: special location with a fade. Key W in the elevator of an
## entrance building ([const DATA]) rides to the floor of the own apartment door
## ([method HomeDoors.door_of]); there the interaction fades out, loads the apartment as an
## instance below the building (same xz, no jump for the server) and fades in. The apartment
## door leads back; apartments in [member direct] have an elevator as door.

signal entered(owner_id: String, model_key: String)
signal left

const DATA := "res://resources/interiors/wohnungen.json"
const FADE := 0.2
const LOAD_TIMEOUT_MS := 15000
const DOOR_REACH := 1.6  ## The interaction works this close to the apartment door.
const TRIGGER_REACH := 2.4  ## Reach for the wall picture / editor trigger (m).
## Location the client reports; the server fills in its own id.
const PLACE := {"gebaeude": "wohnung:", "stock": 0}

## Index of the open apartment in the streamer, -1 if none.
var site := -1
var use_aimed := false  ## Set by [HomeUse]: F uses a piece nearer than the editor trigger.
var pets_aimed := false  ## Set by [PetHome] while F opens the pet screen, not the door.
var garage_aimed := false  ## Set by [WorkshopSpot]: F opens the workshop, nothing else.
var start_key := ""
## Building group -> apartment model (e.g. "wolkenkratzer" -> penthouse).
var kinds: Dictionary = {}
var entrances: PackedStringArray = []
## Apartments whose door is an elevator (penthouse): W rides straight in.
var direct: PackedStringArray = []
var busy := false
var owner_id := ""
var model_key := ""
var furnishing := HomeFurnishing.new()
## Site index -> house id ("group/model@x,z"), set by [InteriorGame].
var house_ids: Callable = func(_i: int) -> String: return ""
var _streamer: InteriorStreamer = null
var _fade := ColorRect.new()
## Way back: {site, lift}; empty = to the door of the nearest entrance.
var _back: Dictionary = {}
## House of the own primary apartment (from the save); its hallway door works like an entrance's.
var own_house := ""
## House of the open apartment ("group/model@x,z").
var _house := ""
var _pending_state: Dictionary = {}


func setup(streamer: InteriorStreamer, hud: CanvasLayer) -> void:
	_streamer = streamer
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if data is Dictionary:
		start_key = str((data as Dictionary).get("start_wohnung", ""))
		entrances = PackedStringArray((data as Dictionary).get("eingang", []))
		kinds = (data as Dictionary).get("arten", {})
		direct = PackedStringArray((data as Dictionary).get("direkter_aufzug", []))
	_fade.color = NeonPalette.NIGHT_SKY
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(_fade)


func is_entrance(model_key: String) -> bool:
	return entrances.has(model_key)


## Does the apartment of house [param house_id] have its own elevator as door?
func is_direct(house_id: String) -> bool:
	return direct.has(kind_for(house_id))


## Has the open apartment its own elevator?
func has_lift() -> bool:
	return site >= 0 and direct.has(model_key)


func is_inside() -> bool:
	return site >= 0


func room() -> InteriorRoom:
	return _streamer.room_of(site) if site >= 0 else null


## Is [p] at the apartment door (inside)?
func at_door(p: Vector3) -> bool:
	var other := pets_aimed or garage_aimed or furnishing.aimed != null
	return not other and door_gap(p) <= DOOR_REACH


## Distance (m) from [param p] to the apartment door inside, INF without an apartment.
func door_gap(p: Vector3) -> float:
	var r := room()
	var d := r.to_global(r.door_point()) - p if r != null and r.model != null else Vector3.INF
	return Vector2(d.x, d.z).length()


## Is F at [param p] for the furnishing editor: facing its trigger, and nothing else is meant?
func at_editor_trigger(p: Vector3, yaw: float) -> bool:
	return not (use_aimed or pets_aimed or garage_aimed) and faces_editor_trigger(p, yaw)


## Faces [param p] the wall trigger of the editor? Furniture asks this before pets and picture.
func faces_editor_trigger(p: Vector3, yaw: float) -> bool:
	if room() == null or room().model == null:
		return false
	var trg := room().to_global(furnishing.trigger_local_pos(room()))
	var delta := Vector2(trg.x - p.x, trg.z - p.z)
	var far := delta.length() > TRIGGER_REACH or delta.length() < 0.05
	return not far and Vector2(sin(yaw), cos(yaw)).dot(delta.normalized()) >= 0.25


## Applies a server-synced apartment state to the currently open room.
func apply_state(owner: String, stand: Dictionary) -> void:
	if not owner_id.is_empty() and not owner in ["", owner_id]:
		return
	_pending_state = stand.duplicate(true)
	var r := room()
	if r != null and r.floor_node() != null:
		furnishing.update(r, _pending_state)


## Apartment model for the house [param house_id] ("group/model@x,z"); start
## apartment for unknown groups.
func kind_for(house_id: String) -> String:
	return str(kinds.get(house_id.get_slice("/", 0), start_key))


## Game start at home in house [param house_id] ([param site_index] its building, -1 unknown):
## the door leads into the hallway of the building; only a house without hallways leads
## straight to the street.
func start_in(body: Node3D, site_index: int, house_id: String) -> void:
	if busy or site >= 0:
		return
	own_house = house_id
	if site_index < 0:
		go_home(body, {}, house_id)
		return
	busy = true
	var r := await HomePlace.load_site(self, _streamer, site_index)
	busy = false
	var back := {"site": site_index}
	if not is_direct(house_id) and HomeDoors.door_of(r, house_id).is_empty():
		back["door"] = HomePlace.entrance_door(_streamer, site_index, body.global_position)
	go_home(body, back, house_id)


## Loads the apartment of [param house_id] in the background while the figure is at its door.
func preload_for(house_id: String) -> void:
	_streamer.loader.request(kind_for(house_id), 0, true)


## Fade out, load the apartment of house [param house_id], put [body] in, fade in.
## [back]: way back.
func go_home(body: Node3D, back: Dictionary, house_id: String = "", owner: String = "") -> void:
	if busy or start_key.is_empty() or site >= 0:
		return
	busy = true
	owner_id = owner
	model_key = kind_for(house_id)
	_house = house_id
	_back = back
	# Came in from the street: leave through this house door. Started at home
	# (saved position lies in the instance far below ground): no way back stored,
	# leave() then uses the door of the nearest entrance.
	if back.is_empty() and body.global_position.y > InteriorStreamer.INSTANCE_Y * 0.5:
		_back = {"door": body.global_position}
	await _fade_to(1.0)
	var at := body.global_position
	var view := HomePlace.view(_streamer, _site_of_house(), house_id, at, direct.has(model_key))
	site = _streamer.open_at(model_key, HomePlace.below(at))
	var t_end := Time.get_ticks_msec() + LOAD_TIMEOUT_MS
	while room() == null and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
	var r := room()
	if r != null:
		if not _pending_state.is_empty():
			furnishing.apply(r, _pending_state)
		HomeWindow.attach(r, view)
		if direct.has(model_key):
			HomeDoors.add_lift(r)
		else:
			HomeDoors.add_leaf(r)
		body.global_position = r.to_global(r.arrival() - r.door_outward() * 1.6)
		# Facing the door: the camera is then inside the room, not in front of the open door.
		var out := r.global_basis * r.door_outward()
		_face(body, atan2(out.x, out.z))
	entered.emit(owner_id, model_key)
	await _fade_to(0.0)
	busy = false


## Back into the hallway in front of the apartment door (or in front of the entrance), release the apartment.
func leave(body: Node3D, fallback: Vector3) -> void:
	if busy or site < 0:
		return
	busy = true
	var own := room().get_node_or_null("EigenerAufzug") as InteriorLift
	if own != null:
		own.ride_doors(false)
		await own.doors_moved
	await _fade_to(1.0)
	furnishing.clear()
	_pending_state = {}
	if not _back.has("door") and direct.has(model_key):
		# Own elevator: down into the building's elevator (or the nearest one).
		var at := _way_back_site(fallback)
		var lr := await HomePlace.load_site(self, _streamer, at)
		var lift := (
			clampi(int(_back.get("lift", 0)), 0, maxi(lr.lift_count() - 1, 0)) if lr != null else 0
		)
		if lr != null and lr.lift_count() > 0:
			body.global_position = lr.to_global(lr.lift_point(lift))
		else:
			body.global_position = fallback
	elif not _back.has("door"):
		# Into the hallway in front of the own apartment door; started at home:
		# the same door in the nearest apartment building.
		var at := _way_back_site(fallback)
		var spot := await HomePlace.hallway_spot(self, _streamer, at, _house_of(at))
		if spot != Vector3.INF:
			body.global_position = spot
			var r := _streamer.room_of(at)
			var into: Vector3 = (
				r.global_basis
				* (HomeDoors.door_of(r, _house_of(at)).get("rein", Vector3.FORWARD) as Vector3)
			)
			_face(body, atan2(-into.x, -into.z))
		elif _streamer.room_of(at) != null and _streamer.room_of(at).lift_count() > 0:
			var lr := _streamer.room_of(at)
			body.global_position = lr.to_global(lr.lift_point(0))
		else:
			body.global_position = fallback
	else:
		body.global_position = _back["door"]
	_streamer.close(site)
	site = -1
	_house = ""
	owner_id = ""
	model_key = ""
	left.emit()
	await _fade_to(0.0)
	busy = false


## Building to leave into: the one we came from, else the apartment's house, else the nearest.
func _way_back_site(fallback: Vector3) -> int:
	var at := _site_of_house()
	return at if at >= 0 else _nearest_entrance(fallback)


## Building of the open apartment, -1 unknown.
func _site_of_house() -> int:
	if _back.has("site"):
		return int(_back["site"])
	for i: int in _streamer.site_count():
		if not _house.is_empty() and _house_of(i) == _house:
			return i
	return -1


## In front of the door of the nearest apartment entrance (way back without a known elevator).
func entrance_door(from: Vector3) -> Vector3:
	return HomePlace.entrance_door(_streamer, _nearest_entrance(from), from)


## Is [p] in the hallway at the own apartment door of [site]?
func at_flat_door(site_index: int, house_id: String, p: Vector3) -> bool:
	if site_index < 0:
		return false
	if not is_entrance(_streamer.site_key(site_index)) and house_id != own_house:
		return false
	var r := _streamer.room_of(site_index)
	var d := HomeDoors.door_of(r, house_id)
	if d.is_empty() or r.current_floor != int(d["stock"]):
		return false
	var at := r.to_global((d["pos"] as Vector3) + Vector3(0, r.floor_y(r.current_floor), 0))
	return Vector2(at.x - p.x, at.z - p.z).length() <= DOOR_REACH and absf(at.y - p.y) < 1.5


func _house_of(site_index: int) -> String:
	return str(house_ids.call(site_index))


func _nearest_entrance(from: Vector3) -> int:
	return HomePlace.nearest_entrance(self, _streamer, from)


static func _face(body: Node3D, yaw: float) -> void:
	body.set("yaw", yaw)
	body.rotation.y = yaw
	var cam := body.get("camera") as OrbitCamera
	if cam != null:
		cam.reset_behind(yaw)


func _fade_to(alpha: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", alpha, FADE)
	await tw.finished
