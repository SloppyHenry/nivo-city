extends Node
## Headless-Client für die Ende-zu-Ende-Läufe: ein echter [GameClient] über [NetLink].
##   godot --headless --path . --script tools/dev/g1b_start.gd -- --role a|b|pruefe|laeufer
##         --port N [--name Anna] [--tls] [--x 0 --z 0 --dauer 60]
## "a"/"b" laufen zusammen (siehe g1b_e2e.sh), "pruefe" prüft den gespeicherten Stand,
## "laeufer" geht nur hin und her. Ausgabe "E2E ok|FEHLER …", "E2E MESSUNG …".

## Länge des Messfensters in s.
const WINDOW := 10.0

var _args: Dictionary = {}
var _client: GameClient
var _link: NetLink
## Zuletzt gemeldete Mitspieler je ID.
var _others: Dictionary = {}
var _lists := 0
## Empfangene Figuren je ID, in der Reihenfolge des Eintreffens.
var _figures: Dictionary = {}
var _latencies: Array[float] = []
var _pings: Array[float] = []
var _rejected: Array[String] = []
var _gone := ""
var _walking := false
var _origin := Vector2.ZERO
var _failed := 0


func _ready() -> void:
	Engine.max_fps = 60
	var raw := OS.get_cmdline_user_args()
	for i: int in raw.size():
		if raw[i].begins_with("--"):
			_args[raw[i].substr(2)] = raw[i + 1] if i + 1 < raw.size() else ""
	_origin = Vector2(float(_args.get("x", "0")), float(_args.get("z", "0")))
	get_tree().process_frame.connect(_walk)
	_run()


func _run() -> void:
	var role := str(_args.get("role", "a"))
	var name := str(_args.get("name", "Anna"))
	if await _join(name):
		match role:
			"a":
				await _role_a(name)
			"b":
				await _role_b()
			"pruefe":
				_check("Neustart: Geld behalten", _client.state.cash == int(_args["geld"]))
				_check("Neustart: Lage behalten", not _client.state.spot.is_empty())
				_check("Neustart: Figur behalten", _wears(name))
			_:
				_walking = true
				await _wait(float(_args.get("dauer", "60")), func() -> bool: return _gone != "")
	if _client != null:
		_client.leave()
		await _wait(0.5, func() -> bool: return false)
	print("E2E ENDE %s Fehler: %d" % [role, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _join(name: String) -> bool:
	_gone = ""
	var tls: TLSOptions = NetTls.client_options() if _args.has("tls") else null
	_link = NetLink.connect_to("127.0.0.1", int(_args["port"]), tls)
	_client = GameClient.new()
	_client.setup(_link, PlayerName.id_of(name), name)
	_client.map_checksum = SaveGame.map_checksum(MapSource.NEONTAL_DIR)
	_client.players_changed.connect(_on_players)
	_client.ping_measured.connect(func(ms: float) -> void: _pings.append(ms))
	_client.rejected.connect(func(code: String, _t: String) -> void: _rejected.append(code))
	_client.disconnected.connect(func(reason: String) -> void: _gone = reason)
	_client.profile_received.connect(_on_profile)
	if str(_args.get("role", "a")) != "pruefe":
		_client.avatar_wish = _look(name)
	var started := Time.get_ticks_msec()
	get_tree().root.add_child(_client)
	var ok := await _wait(20.0, func() -> bool: return _client.state.welcomed or _gone != "")
	ok = ok and _client.state.welcomed
	_check("%s: Beitritt" % name, ok, _gone)
	if ok:
		print("E2E MESSUNG %s Beitritt ms: %d" % [name, Time.get_ticks_msec() - started])
	return ok


## Die Figur, die der Client zu [param key] wählt (für alle nachrechenbar).
static func _look(key: String) -> Dictionary:
	return AvatarProfile.generate(key.hash()).to_dict()


func _on_profile(player_id: String, _name: String, avatar: Dictionary) -> void:
	if not _figures.has(player_id):
		_figures[player_id] = []
	_figures[player_id].append(AvatarCheck.clean(avatar))


## Hat [param player_id] laut Server (auch) die Figur zu [param key] gezeigt?
func _got(player_id: String, key: String) -> bool:
	return _figures.get(player_id, []).has(AvatarCheck.clean(_look(key)))


## Zu Fuß 1 m/s hin und her; die Blickrichtung trägt die Sendezeit für die Latenzmessung.
func _walk() -> void:
	if not _walking or _client == null or not _client.state.welcomed:
		return
	var now := Time.get_unix_time_from_system()
	var x := _origin.x + pingpong(now, 6.0)
	var stamp := fposmod(now, 1000.0)
	_client.report_movement(Vector2(x, _origin.y), stamp, PlayerModeSwitch.Mode.FUSS)


func _on_players(list: Array) -> void:
	_lists += 1
	var now := fposmod(Time.get_unix_time_from_system(), 1000.0)
	var seen := {}
	for raw: Variant in list:
		var entry := RemotePlayers.clean(raw)
		if entry.is_empty():
			continue
		var before: Dictionary = _others.get(entry["id"], {})
		if not before.is_empty() and before["yaw"] != entry["yaw"]:
			_latencies.append(fposmod(now - float(entry["yaw"]), 1000.0) * 1000.0)
		seen[entry["id"]] = entry
	_others = seen


func _role_a(name: String) -> void:
	_walking = true
	_check("sieht Ben", await _wait(30.0, func() -> bool: return _others.has("ben")))
	_check("Annas Figur beim Server", _wears(name))
	_check("Bens Figur erhalten", await _wait(10.0, func() -> bool: return _got("ben", "Ben")))
	await _measure(name)
	_client.request_test_booking()
	var booked := await _wait(5.0, func() -> bool: return _client.state.cash == 210)
	_check("Testbuchung: 210 CR", booked, str(_client.state.cash))
	await _second_login(name)
	var changed := func() -> bool: return _got("ben", "Ben neu")
	_check("Bens neue Figur erhalten", await _wait(15.0, changed))
	_check("Ben ist weg", await _wait(30.0, func() -> bool: return not _others.has("ben")))
	_check("keine abgelehnte Anfrage", _rejected.is_empty(), str(_rejected.slice(0, 5)))
	_walking = false
	_client.leave()
	await _wait(1.0, func() -> bool: return false)
	_client.queue_free()
	if await _join(name):
		_check("zurück: 210 CR", _client.state.cash == 210, str(_client.state.cash))
		_check("zurück: Lage bekannt", not _client.state.spot.is_empty())


func _role_b() -> void:
	_walking = true
	_check("sieht Anna", await _wait(30.0, func() -> bool: return _others.has("anna")))
	var from: Vector2 = _others.get("anna", {}).get("pos", Vector2.ZERO)
	var moved := await _wait(
		5.0, func() -> bool: return _others.get("anna", {}).get("pos", from).distance_to(from) > 1.0
	)
	_check("sieht Anna gehen", moved)
	_check("Annas Figur erhalten", await _wait(10.0, func() -> bool: return _got("anna", "Anna")))
	await _measure("Ben")
	_client.request_avatar(_look("Ben neu"))
	var dressed := await _wait(5.0, func() -> bool: return _wears("Ben neu"))
	_check("Aussehen geändert", dressed)
	await _wait(4.0, func() -> bool: return false)
	_check("fremde Buchung ändert nichts", _client.state.cash == 200, str(_client.state.cash))
	_check("keine abgelehnte Anfrage", _rejected.is_empty(), str(_rejected.slice(0, 5)))


func _wears(key: String) -> bool:
	return AvatarCheck.clean(_client.state.avatar) == AvatarCheck.clean(_look(key))


## Derselbe Name ein zweites Mal wird abgewiesen.
func _second_login(name: String) -> void:
	var link := NetLink.connect_to(
		"127.0.0.1", int(_args["port"]), NetTls.client_options() if _args.has("tls") else null
	)
	var other := GameClient.new()
	other.setup(link, PlayerName.id_of(name), name)
	var reason: Array[String] = []
	other.disconnected.connect(func(text: String) -> void: reason.append(text))
	get_tree().root.add_child(other)
	await _wait(5.0, func() -> bool: return not reason.is_empty())
	var ok := not reason.is_empty() and reason[0].contains("schon in der Runde")
	_check("doppelter Name abgewiesen", ok, str(reason))
	other.queue_free()


## Bandbreite, Antwortzeit und Verzögerung der Bewegungen über [constant WINDOW] Sekunden.
func _measure(name: String) -> void:
	await _wait(1.0, func() -> bool: return false)
	_latencies.clear()
	_pings.clear()
	var up := _link.bytes_sent
	var down := _link.bytes_received
	var lists := _lists
	var from := Time.get_ticks_usec()
	await _wait(WINDOW, func() -> bool: return false)
	var seconds := (Time.get_ticks_usec() - from) / 1.0e6
	var rate := [(_link.bytes_sent - up) / seconds, (_link.bytes_received - down) / seconds]
	print("E2E MESSUNG %s Nutzdaten B/s: hoch %.0f, runter %.0f" % [name, rate[0], rate[1]])
	print("E2E MESSUNG %s Rundsendungen je s: %.1f" % [name, (_lists - lists) / seconds])
	print("E2E MESSUNG %s Ping ms: %s" % [name, _stats(_pings)])
	print("E2E MESSUNG %s Bewegung bis Mitspieler ms: %s" % [name, _stats(_latencies)])
	_check("%s: höchstens 10 Rundsendungen je s" % name, (_lists - lists) / seconds <= 10.5)


static func _stats(values: Array[float]) -> String:
	if values.is_empty():
		return "keine Werte"
	var sorted := values.duplicate()
	sorted.sort()
	var p95: float = sorted[mini(int(sorted.size() * 0.95), sorted.size() - 1)]
	return (
		"Median %.1f, p95 %.1f, max %.1f (n=%d)"
		% [sorted[sorted.size() / 2], p95, sorted[-1], sorted.size()]
	)


## Wartet höchstens [param seconds], bis [param done] wahr ist.
func _wait(seconds: float, done: Callable) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		await get_tree().process_frame
	return done.call()


func _check(label: String, cond: bool, info: String = "") -> void:
	if cond:
		print("E2E ok ", label)
	else:
		_failed += 1
		print("E2E FEHLER ", label, " ", info)
