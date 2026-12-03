class_name InteriorStreamer
extends Node3D
## Mischform der Innenräume (GI.7, `docs/konzepte/INNENRAEUME_KONZEPT.md` Abschnitt 2):
## Erdgeschosse nahtlos (Vorladen beim Annähern, Anzeige sobald fertig,
## Freigabe nach dem Weggehen), obere Etagen über [method ride], Sonderorte
## über [method open_instance]. Die Außenhüllen stehen in der Stadt; der
## Streamer zeigt nur Innenleben. Kein Bauen im Hauptthread.

signal floor_shown(model_key: String, floor_index: int)
## Aufzug angekommen, Türen sind wieder offen.
signal lift_arrived(site: int, floor_index: int)

## Vorladen ab diesem Abstand zur Tür (m), wenn der Blick grob zur Tür zeigt.
const PREFETCH_DIST := 25.0
const FACING_DOT := 0.2
## Ab diesem Abstand und nach dieser Zeit wird ein Innenraum freigegeben.
const RELEASE_DIST := 35.0
const RELEASE_AFTER := 5.0
## Lage der Sonderorte unter der Karte (m).
const INSTANCE_Y := -400.0
## Kürzeste Fahrt (ms): auch eine fertige Etage fährt man kurz, sonst wirkt es wie ein Schnitt.
const MIN_RIDE_MS := 900
## So lange darf sich die Etagenwahl nicht mehr ändern, bevor gebaut wird (ms).
const SETTLE_MS := 300

var loader := InteriorLoader.new()
## Gebäude: {key, xf: Transform3D, shell: Node|null, room: InteriorRoom|null, fern_seit: float}.
var _sites: Array[Dictionary] = []
## Laufende Fahrt: {site, body: Node3D}; leer = keine.
var _ride: Dictionary = {}
## Wartende Wünsche: {site, etage, hülle}.
var _wanted: Array[Dictionary] = []


func _ready() -> void:
	loader.name = "Lader"
	add_child(loader)
	loader.floor_ready.connect(_on_floor_ready)


## Meldet ein betretbares Gebäude der Stadt an; gibt den Index zurück.
## [shell]: dessen Außenhülle in der Stadt (Fensterleuchten werden zu Glas, solange innen da ist).
## Eine Node wird versteckt, ein [InteriorCityShell] weggeschaltet.
func add_site(model_key: String, xf: Transform3D, shell: Object = null) -> int:
	_sites.append({"key": model_key, "xf": xf, "shell": shell, "room": null, "fern_seit": 0.0})
	return _sites.size() - 1


## Aufzüge von [site] mit Taste W (vor dem ersten Laden).
func set_home_key(site: int, on: bool) -> void:
	_sites[site]["wohnung"] = on


func site_count() -> int:
	return _sites.size()


func site_key(site: int) -> String:
	return _sites[site]["key"]


func room_of(site: int) -> InteriorRoom:
	return _sites[site]["room"]


## Je Frame mit Lage und Blickrichtung (xz) der Figur aufrufen.
func update(pos: Vector3, forward: Vector3, now_s: float) -> void:
	for i: int in _sites.size():
		var s := _sites[i]
		if bool(s.get("instanz", false)):
			continue
		var d := _door_distance(s, pos)
		var to_door := _door_world(s) - pos
		var facing := Vector2(forward.x, forward.z).dot(Vector2(to_door.x, to_door.z).normalized())
		_set_inside(s, s["room"] != null and (s["room"] as InteriorRoom).contains(pos))
		if d <= PREFETCH_DIST and (facing >= FACING_DOT or d < 6.0) and s["room"] == null:
			_want(i, 0, false)
		if d > RELEASE_DIST and s["room"] != null:
			if float(s["fern_seit"]) == 0.0:
				s["fern_seit"] = now_s
			elif now_s - float(s["fern_seit"]) >= RELEASE_AFTER:
				_release(i)
		else:
			s["fern_seit"] = 0.0


## Steht die Figur im Gebäude, ist dessen Stadt-Hülle aus und der Raum zeigt die
## Hülle nur der aktuellen Etage (Fenster klar). Von außen ändert sich nichts.
## (Ein Material-Tausch auf der ganzen Stadt-Hülle kostete bis 230 ms je Bild.)
func _set_inside(s: Dictionary, inside: bool) -> void:
	if bool(s.get("drin", false)) == inside:
		return
	s["drin"] = inside
	var shell: Object = s["shell"]
	if shell is Node3D:
		(shell as Node3D).visible = not inside
	elif shell is InteriorCityShell:
		(shell as InteriorCityShell).set_shown(not inside)
	if s["room"] != null:
		(s["room"] as InteriorRoom).show_shell(inside)


func is_riding() -> bool:
	return not _ride.is_empty()


## Aufzug [lift] in [site] nach [floor_index]: Türen zu, Etage im Hintergrund
## bauen und hinter den Türen tauschen, [body] fährt mit, Türen auf.
func ride_lift(site: int, lift: int, floor_index: int, body: Node3D) -> void:
	var room := room_of(site)
	if room == null or lift < 0 or lift >= room.lifts.size():
		return
	floor_index = clampi(floor_index, 0, room.floors() - 1)
	if is_riding():  # Weitere Wahl während der Fahrt: nur das Ziel ändern, Türen bleiben zu.
		if int(_ride["site"]) == site:
			_ride["ziel"] = floor_index
		return
	if floor_index == room.current_floor:
		return
	_ride = {"site": site, "body": body, "ziel": floor_index}
	var cab := room.lifts[lift]
	cab.move_doors(false)
	await cab.doors_moved
	var target := -1
	var chosen := -1
	var chosen_at := 0
	var t_end := Time.get_ticks_msec() + MIN_RIDE_MS
	while target < 0 or room.current_floor != target or Time.get_ticks_msec() < t_end:
		var now := Time.get_ticks_msec()
		if int(_ride["ziel"]) != chosen:  # Wahl geändert: kurz abwarten, ob noch mehr kommt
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
	cab.move_doors(true)
	await cab.doors_moved
	lift_arrived.emit(site, target)


## Etage [floor_index] von [site] laden und zeigen (gespeicherter Ort).
func request_floor(site: int, floor_index: int) -> void:
	_want(site, floor_index, false)


## Ziel-Etage der laufenden Fahrt, sonst -1.
func ride_target() -> int:
	return int(_ride.get("ziel", -1))


## Sonderort [model_key] als Instanz unter der Karte (mit Hülle); Index zurück.
## [at]: Lage in xz (sonst Platz [slot]); die Instanz liegt immer bei [const INSTANCE_Y].
func open_instance(model_key: String, slot := 0, at := Vector3.INF) -> int:
	var xf := Transform3D(Basis(), Vector3(slot * 100.0, INSTANCE_Y, 0.0))
	if at != Vector3.INF:
		xf.origin = Vector3(at.x, INSTANCE_Y, at.z)
	var site := add_site(model_key, xf)
	_sites[site]["instanz"] = true
	_want(site, 0, true)
	return site


## Gibt Sonderort oder Innenraum [site] frei.
func close(site: int) -> void:
	_release(site)


func _want(site: int, floor_index: int, shell: bool) -> void:
	var key: String = _sites[site]["key"]
	for w: Dictionary in _wanted.duplicate():
		if w["site"] == site and w["etage"] == floor_index:
			return
		if w["site"] == site and not bool(w["huelle"]):
			_wanted.erase(w)  # ältere Wahl im selben Gebäude ist überholt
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
		floor_shown.emit(model_key, floor_index)


func _show(s: Dictionary, data: Dictionary) -> void:
	var room: InteriorRoom = s["room"]
	if room == null:
		room = InteriorRoom.new()
		room.name = "Innen_" + String(s["key"]).get_file()
		room.transform = s["xf"]
		room.home_key = bool(s.get("wohnung", false))
		add_child(room)
		s["room"] = room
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
	_set_inside(s, false)
	s["fern_seit"] = 0.0
	loader.release(s["key"])


## Erste Tür von [site] in Weltkoordinaten (Boden).
func door_world(site: int) -> Vector3:
	return _door_world(_sites[site])


## Richtung der ersten Tür von [site] nach außen (Welt).
func door_outward(site: int) -> Vector3:
	var door := _first_door(_sites[site])
	var dir: Vector3 = door.get("richtung", Vector3.BACK)
	return ((_sites[site]["xf"] as Transform3D).basis * dir).normalized()


func _first_door(s: Dictionary) -> Dictionary:
	var entry := loader.catalog.entry(s["key"]) if loader.catalog != null else {}
	var doors: Array = entry.get("tueren", [])
	return doors[0] if not doors.is_empty() else {}


func _door_world(s: Dictionary) -> Vector3:
	var local: Vector3 = _first_door(s).get("pos", Vector3.ZERO)
	return (s["xf"] as Transform3D) * local


func _door_distance(s: Dictionary, pos: Vector3) -> float:
	var door := _door_world(s)
	return Vector2(door.x - pos.x, door.z - pos.z).length()
