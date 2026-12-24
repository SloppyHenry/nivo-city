extends "res://tools/dev/kino/kino_probe_lauf.gd"
## Sequence for [code]kino_zwei_gast.gd[/code]: in each of the small halls Anna shares a film,
## Ben comes in while it runs, both note what they see of each other and where the film is.
## Notes: `.tmp/kino_zwei/<name>.json`, compared by `kino_zwei.py`.

const DIR := "res://.tmp/kino_zwei/"
const HALLS: Array[int] = [2, 3, 4, 5]
const NAMES: Array[String] = ["Anna", "Ben"]
const SAMPLES := 30
const PATIENCE := 150.0
## So long (s) the server may take to answer a wish for a seat, and seats tried.
const ANSWER := 8.0
const TRIES := 6

var _me := ""
var _other := ""
var _notes := {}
var _visit: CinemaVisit


func start_as(who: String) -> void:
	_me = who
	_other = NAMES[1 - NAMES.find(who)]
	if not (await _boot() or await _boot()) or not _find("xxl_kino"):
		print("KINO ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_visit = get_tree().current_scene.get_node("Kinobesuch") as CinemaVisit
	print("KINO %s: verbunden" % _me)
	await _meet("start")
	for hall: int in HALLS:
		await _hall_together(hall)
	var file := FileAccess.open(DIR + _me + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify(_notes))
	file.close()
	await _meet("ende")
	print("KINO ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _hall_together(hall: int) -> void:
	var label := "Saal %d" % hall
	var first := _me == "Anna"
	if not first:
		await _for("film_%d" % hall)
	var seat := await _sit_in(hall)
	var client := _use.client
	var id := str(client.state.cinema.get("saal", ""))
	_check(id.begins_with("saal_%d_" % hall), "%s: Server sieht %s in „%s“" % [label, _me, id])
	if first:
		_wish({"aktion": "teilen", "link": FILM})
		await _until_true(func() -> bool: return not _film_now().is_empty())
		await _wait(6.0)
		_mark("film_%d" % hall)
	await _meet("sitzt_%d" % hall)
	await _wait(2.0)
	_check((client.state.cinema.get("leute", []) as Array).size() == 2, label + ": zwei im Saal")
	_check_other(label, seat)
	var with_film := not CinemaBrowser.path().is_empty()
	if with_film:
		var there := await _until_true(func() -> bool: return not is_nan(_gap()))
		_check(there, label + ": Film auf der Leinwand")
	await _meet("bild_%d" % hall)
	await _wait(6.0)
	var note := {"laeuft": await _sample(SAMPLES), "gaeste": _guests(seat[0])}
	_notes[str(hall)] = note
	await _meet("pause_%d" % hall)
	if first:
		_wish({"aktion": "pause"})
	await _wait(5.0)
	_check(not bool(client.state.cinema.get("laeuft", true)), label + ": Pause bei beiden")
	note["pause"] = await _sample(4)
	await _meet("weiter_%d" % hall)
	if first:
		_wish({"aktion": "spielen"})
	await _wait(4.0)
	_check(bool(client.state.cinema.get("laeuft", false)), label + ": läuft wieder")
	await _hand_over(label, hall, first)


## Anna gets up and leaves; Ben stays, becomes the host and still has his film.
func _hand_over(label: String, hall: int, first: bool) -> void:
	await _meet("geht_%d" % hall)
	if first:
		await _go_out()
		_mark("weg_%d" % hall)
		_check((_use.client.state.cinema as Dictionary).is_empty(), label + ": Anna ist draußen")
	else:
		await _for("weg_%d" % hall)
		await _wait(2.0)
		var cinema := _use.client.state.cinema
		_check(
			cinema.get("gastgeber", "") == _use.client.state.player_id,
			label + ": Ben ist Gastgeber"
		)
		_check(bool(cinema.get("laeuft", false)), label + ": Film läuft bei Ben weiter")
		await _go_out()
	await _meet("fertig_%d" % hall)


func _go_out() -> void:
	if _use.is_seated():
		_use._leave()
	# Until the server says so too, its state would put the figure back on the seat.
	await _until_true(func() -> bool: return not _taken_by_me())
	await _wait(1.0)
	await _set_there(_site * _before_the_door())
	await _until_true(func() -> bool: return _use.client.state.cinema.is_empty())


func _before_the_door() -> Vector3:
	return Vector3(2.0 if _me == "Anna" else -2.0, 0.0, -7.0)


## Sits down on a free seat in the middle of the hall: [venue, stand].
func _sit_in(hall: int) -> Array:
	var v: NightVenues.Venue = null
	for one: NightVenues.Venue in _use.venues.near(Vector2(_site.origin.x, _site.origin.z), 90.0):
		if one.model.ends_with("xxl_kino"):
			v = one
	var place := _place_of(hall)
	var busy: Array[int] = []
	busy.assign(_use.life.taken_in(v))
	var guests := _use.life.people(v)
	for k: int in range(0, guests.size(), 4):
		busy.append(int(guests[k]))
	# Like everybody else through the door: inside a house without rooms the figure is pushed out.
	await _set_there(_site * _before_the_door())
	await _room_there()
	var best := -1
	for i: int in TRIES:  # a guest of the city may be quicker
		best = _free_seat(v, place, busy)
		busy.append(best)
		await _set_there(v.xf * (v.stands[best]["pos"] as Vector3))
		await _wait(2.0)
		_use._ask(v.id, best)
		if await _until_true(func() -> bool: return _use.is_seated(), ANSWER):
			break
	_check(_use.is_seated(), "Saal %d: %s sitzt auf Platz %d" % [hall, _me, best])
	await _until_true(func() -> bool: return not _use.client.state.cinema.is_empty())
	return [v, best]


## The free stand of [param v] closest to the middle of [param place], none of [param busy].
func _free_seat(v: NightVenues.Venue, place: CinemaPlaces.Hall, busy: Array[int]) -> int:
	var goal := place.area.get_center()
	var best := -1
	var far := INF
	for i: int in v.stands.size():
		var p: Vector3 = v.stands[i]["pos"]
		var d := Vector2(p.x - goal.x, p.z - goal.z).length()
		if place.area.has_point(p) and v.stands[i]["frei"] and not busy.has(i) and d < far:
			far = d
			best = i
	return best


func _taken_by_me() -> bool:
	for house: String in _use.life.taken:
		if (_use.life.taken[house] as Dictionary).values().has(_use.client.state.player_id):
			return true
	return false


## The figure moves to [param at] (world) with the server's consent.
func _set_there(at: Vector3) -> void:
	var text := JSON.stringify({"x": at.x, "z": at.z, "nr": Time.get_ticks_msec()})
	_write(_me + "_platz.json", text)
	while _read(_me + "_da") != text:
		await get_tree().process_frame
	_modes.avatar.place(Vector2(at.x, at.z), _site.basis.get_euler().y)
	_modes.avatar.position.y = at.y
	await _wait(0.5)


func _place_of(hall: int) -> CinemaPlaces.Hall:
	for one: CinemaPlaces.Hall in _visit.places.halls:
		if one.id.begins_with("saal_%d_" % hall):
			return one
	return null


## The other player's figure sits on the stand the server gave it, at the right height.
func _check_other(label: String, seat: Array) -> void:
	var v: NightVenues.Venue = seat[0]
	var there: Dictionary = _use.life.taken.get(v.id, {})
	var stand := -1
	for key: String in there:
		if str(there[key]) != _use.client.state.player_id:
			stand = int(key)
	var who := str(there.get(str(stand), ""))
	var figure := _use.others.figure(who)
	_check(stand >= 0 and figure != null, "%s: %s sieht %s" % [label, _me, _other])
	if figure == null:
		return
	var off := figure.global_position - v.spot(stand)
	var text := "%s: %s auf Platz %d, daneben %.2f m, Höhe %+.2f m, sichtbar %s"
	_check(
		Vector2(off.x, off.z).length() < 0.6 and absf(off.y) < 0.6 and figure.is_visible_in_tree(),
		text % [label, _other, stand, Vector2(off.x, off.z).length(), off.y, figure.visible]
	)


## Stands taken by the guests of the city.
func _guests(v: NightVenues.Venue) -> Array[int]:
	var out: Array[int] = []
	var guests := _use.life.people(v)
	for k: int in range(0, guests.size(), 4):
		if v.stands[int(guests[k])]["innen"]:
			out.append(int(guests[k]))
	return out


## [Unix time, second of the film by the server, second on the own screen (or null)] each half second.
func _sample(count: int) -> Array:
	var out := []
	for i: int in count:
		await _wait(0.5)
		var state := _use.client.state.cinema
		var at := float(state.get("position_ms", 0.0)) / 1000.0
		if bool(state.get("laeuft", false)):
			at += _visit.film.delay
			at += (Time.get_ticks_msec() - int(state["empfangen_ms"])) / 1000.0
		var gap := _gap()
		out.append([Time.get_unix_time_from_system(), at, null if is_nan(gap) else at + gap])
	return out


func _film_now() -> Dictionary:
	return _use.client.state.cinema.get("film", {})


func _gap() -> float:
	var screen: Variant = _visit.film.get(&"_screen")
	return NAN if screen == null else float((screen as RefCounted).call(&"get_gap"))


func _until_true(what: Callable, most := PATIENCE) -> bool:
	var end := Time.get_ticks_msec() + int(most * 1000.0)
	while not what.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	return what.call()


## Both games wait here for each other.
func _meet(point: String) -> void:
	_mark("%s_%s" % [_me, point])
	await _for("%s_%s" % [_other, point])


func _mark(point: String) -> void:
	_write(point, "1")


func _for(point: String) -> void:
	_check(
		await _until_true(func() -> bool: return FileAccess.file_exists(DIR + point)),
		"Treffpunkt " + point
	)


static func _read(file: String) -> String:
	return FileAccess.get_file_as_string(DIR + file) if FileAccess.file_exists(DIR + file) else ""


static func _write(file: String, text: String) -> void:
	var out := FileAccess.open(DIR + file, FileAccess.WRITE)
	out.store_string(text)
	out.close()
