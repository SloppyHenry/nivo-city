class_name InteriorHome
extends Node
## Your own apartment: special location with a fade. Key W in the elevator of an
## entrance building ([const DATA]) fades out, loads the starter apartment as an
## instance below the building (same xz, so the server's movement check
## sees no jump) and fades in; at the apartment door the interaction
## leads back into the elevator. Who owns which apartment is in data.

signal entered(owner_id: String, model_key: String)
signal left

const DATA := "res://resources/interiors/wohnungen.json"
const FADE := 0.3
const LOAD_TIMEOUT_MS := 15000
## The interaction works this close to the apartment door.
const DOOR_REACH := 1.6
## Reach for the wall picture / editor trigger (m).
const TRIGGER_REACH := 2.4
## Location the client reports; the server fills in its own id.
const PLACE := {"gebaeude": "wohnung:", "stock": 0}

## Index of the open apartment in the streamer, -1 if none.
var site := -1
var start_key := ""
## Building group -> apartment model (e.g. "wolkenkratzer" -> penthouse).
var kinds: Dictionary = {}
var entrances: PackedStringArray = []
var busy := false
var owner_id := ""
var model_key := ""
var furnishing := HomeFurnishing.new()
var _streamer: InteriorStreamer = null
var _fade := ColorRect.new()
## Way back: {site, lift}; empty = to the door of the nearest entrance.
var _back: Dictionary = {}
var _pending_state: Dictionary = {}


func setup(streamer: InteriorStreamer, hud: CanvasLayer) -> void:
	_streamer = streamer
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if data is Dictionary:
		start_key = str((data as Dictionary).get("start_wohnung", ""))
		entrances = PackedStringArray((data as Dictionary).get("eingang", []))
		kinds = (data as Dictionary).get("arten", {})
	_fade.color = NeonPalette.NIGHT_SKY
	_fade.modulate.a = 0.0
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.add_child(_fade)


func is_entrance(model_key: String) -> bool:
	return entrances.has(model_key)


func is_inside() -> bool:
	return site >= 0


func room() -> InteriorRoom:
	return _streamer.room_of(site) if site >= 0 else null


## Is [p] at the apartment door (inside)?
func at_door(p: Vector3) -> bool:
	var r := room()
	if r == null or r.model == null:
		return false
	var door := r.to_global(r.door_point())
	return Vector2(door.x - p.x, door.z - p.z).length() <= DOOR_REACH


## Is [p] facing the wall editor trigger inside the apartment?
func at_editor_trigger(p: Vector3, yaw: float) -> bool:
	var r := room()
	if r == null or r.model == null:
		return false
	var trg := r.to_global(furnishing.trigger_local_pos(r))
	var delta := Vector2(trg.x - p.x, trg.z - p.z)
	if delta.length() > TRIGGER_REACH or delta.length() < 0.05:
		return false
	var fwd := Vector2(sin(yaw), cos(yaw))
	return fwd.dot(delta.normalized()) >= 0.25


## Applies a server-synced apartment state to the currently open room.
func apply_state(owner: String, stand: Dictionary) -> void:
	if not owner_id.is_empty() and not owner.is_empty() and owner != owner_id:
		return
	_pending_state = stand.duplicate(true)
	var r := room()
	if r != null and r.floor_node() != null:
		furnishing.apply(r, _pending_state)


## Apartment model for the house [param house_id] ("group/model@x,z"); start
## apartment for unknown groups.
func kind_for(house_id: String) -> String:
	return str(kinds.get(house_id.get_slice("/", 0), start_key))


## Fade out, load the apartment of house [param house_id], put [body] in, fade in.
## [back]: way back.
func go_home(
	body: Node3D, back: Dictionary, house_id: String = "", owner: String = ""
) -> void:
	if busy or start_key.is_empty() or site >= 0:
		return
	busy = true
	owner_id = owner
	model_key = kind_for(house_id)
	_back = back
	if back.is_empty():
		# Started at home (or came in from the street): leave through this house door.
		_back = {"door": body.global_position}
	await _fade_to(1.0)
	site = _streamer.open_instance(model_key, 0, body.global_position)
	var t_end := Time.get_ticks_msec() + LOAD_TIMEOUT_MS
	while room() == null and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
	var r := room()
	if r != null:
		if not _pending_state.is_empty():
			furnishing.apply(r, _pending_state)
		body.global_position = r.to_global(r.arrival() - r.door_outward() * 1.6)
		# Facing the door: the camera is then inside the room, not in front of the open door.
		var out := r.global_basis * r.door_outward()
		_face(body, atan2(out.x, out.z))
	entered.emit(owner_id, model_key)
	await _fade_to(0.0)
	busy = false


## Back into the elevator (or in front of the entrance), release the apartment.
func leave(body: Node3D, fallback: Vector3) -> void:
	if busy or site < 0:
		return
	busy = true
	await _fade_to(1.0)
	furnishing.clear()
	_pending_state = {}
	var back_room: InteriorRoom = null
	if _back.has("site"):
		back_room = _streamer.room_of(int(_back["site"]))
	if _back.has("door"):
		body.global_position = _back["door"]
	elif back_room != null:
		body.global_position = back_room.to_global(back_room.lift_point(int(_back["lift"])))
	else:
		body.global_position = fallback
	_streamer.close(site)
	site = -1
	owner_id = ""
	model_key = ""
	left.emit()
	await _fade_to(0.0)
	busy = false


## In front of the door of the nearest apartment entrance (way back without a known elevator).
func entrance_door(from: Vector3) -> Vector3:
	var best := from
	var best_d := INF
	for i: int in _streamer.site_count():
		if not is_entrance(_streamer.site_key(i)):
			continue
		var door := _streamer.door_world(i) + _streamer.door_outward(i) * 2.0
		var d := Vector2(door.x - from.x, door.z - from.z).length()
		if d < best_d:
			best = door
			best_d = d
	return best


static func _face(body: Node3D, yaw: float) -> void:
	body.set("yaw", yaw)
	body.rotation.y = yaw
	var cam: Variant = body.get("camera")
	if cam is OrbitCamera:
		(cam as OrbitCamera).reset_behind(yaw)


func _fade_to(alpha: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", alpha, FADE)
	await tw.finished
