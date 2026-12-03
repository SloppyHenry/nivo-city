class_name InteriorHome
extends Node
## Eigene Wohnung (GI Phase B): Sonderort mit Blende. Taste W im Aufzug eines
## Eingangsgebäudes ([const DATA]) blendet ab, lädt die Startwohnung als
## Instanz unter dem Gebäude (gleiches xz, die Bewegungsprüfung des Servers
## sieht keinen Sprung) und blendet auf; an der Wohnungstür führt die
## Interaktion zurück in den Aufzug. Wem welche Wohnung gehört, steht in Daten.

const DATA := "res://resources/interiors/wohnungen.json"
const FADE := 0.3
const LOAD_TIMEOUT_MS := 15000
## So nah an der Wohnungstür wirkt die Interaktion.
const DOOR_REACH := 1.6
## Ort, den der Client meldet; der Server setzt die eigene Kennung ein.
const PLACE := {"gebaeude": "wohnung:", "stock": 0}

## Index der offenen Wohnung beim Streamer, -1 ohne.
var site := -1
var start_key := ""
var entrances: PackedStringArray = []
var busy := false
var _streamer: InteriorStreamer = null
var _fade := ColorRect.new()
## Rückweg: {site, lift}; leer = an die Tür des nächsten Eingangs.
var _back: Dictionary = {}


func setup(streamer: InteriorStreamer, hud: CanvasLayer) -> void:
	_streamer = streamer
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if data is Dictionary:
		start_key = str((data as Dictionary).get("start_wohnung", ""))
		entrances = PackedStringArray((data as Dictionary).get("eingang", []))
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


## Steht [p] an der Wohnungstür (innen)?
func at_door(p: Vector3) -> bool:
	var r := room()
	if r == null or r.model == null:
		return false
	var door := r.to_global(r.door_point())
	return Vector2(door.x - p.x, door.z - p.z).length() <= DOOR_REACH


## Blende zu, Wohnung laden, [body] hinein, Blende auf. [back]: Rückweg.
func go_home(body: Node3D, back: Dictionary) -> void:
	if busy or start_key.is_empty() or site >= 0:
		return
	busy = true
	_back = back
	await _fade_to(1.0)
	site = _streamer.open_instance(start_key, 0, body.global_position)
	var t_end := Time.get_ticks_msec() + LOAD_TIMEOUT_MS
	while room() == null and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
	var r := room()
	if r != null:
		body.global_position = r.to_global(r.arrival() - r.door_outward() * 1.6)
		# Blick zur Tür: die Kamera steht dann im Raum, nicht vor der offenen Tür.
		var out := r.global_basis * r.door_outward()
		_face(body, atan2(out.x, out.z))
	await _fade_to(0.0)
	busy = false


## Zurück in den Aufzug (oder vor den Eingang), Wohnung freigeben.
func leave(body: Node3D, fallback: Vector3) -> void:
	if busy or site < 0:
		return
	busy = true
	await _fade_to(1.0)
	var back_room: InteriorRoom = null
	if not _back.is_empty():
		back_room = _streamer.room_of(int(_back["site"]))
	if back_room != null:
		body.global_position = back_room.to_global(back_room.lift_point(int(_back["lift"])))
	else:
		body.global_position = fallback
	_streamer.close(site)
	site = -1
	await _fade_to(0.0)
	busy = false


## Vor der Tür des nächsten Wohnungs-Eingangs (Rückweg ohne bekannten Aufzug).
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
