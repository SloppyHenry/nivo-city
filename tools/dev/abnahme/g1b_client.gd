extends Node
## Headless client for the end-to-end runs: a real [GameClient] over [NetLink].
##   godot --headless --path . --script tools/dev/abnahme/g1b_start.gd -- --role a|b|pruefe|laeufer
##         --port N [--host H] [--name Anna] [--tls] [--x 0 --z 0 --dauer 60] [--messen 1]
## "a"/"b" run together (see g1b_e2e.sh), "pruefe" checks the saved state, "laeufer"
## walks back and forth (--messen: ping, latency). Output "E2E ok|FEHLER …", "E2E MESSUNG …".

const WINDOW := 10.0  # Length of the measuring window in s
const Konto := preload("res://tools/dev/abnahme/e2e_konto_netz.gd")
const Verkehr := preload("res://tools/dev/abnahme/e2e_verkehr.gd")

var _args: Dictionary = {"host": "127.0.0.1"}
## Map the client joins with.
var _map_dir := MapSource.NEONTAL_DIR
var _client: GameClient
var _link: NetLink
var _others: Dictionary = {}  # Last reported players per ID
var _lists := 0
## Figures received per ID, in order of arrival.
var _figures: Dictionary = {}
var _latencies: Array[float] = []
var _pings: Array[float] = []
var _rejected: Array[String] = []
var _gone := ""
var _walking := false
var _origin := Vector2.ZERO
var _base := Vector2.INF
var _failed := 0
var _traffic := Verkehr.new()


func _ready() -> void:
	Engine.max_fps = 60
	var raw := OS.get_cmdline_user_args()
	for i: int in raw.size():
		if raw[i].begins_with("--"):
			_args[raw[i].substr(2)] = raw[i + 1] if i + 1 < raw.size() else ""
	_origin = Vector2(float(_args.get("x", "0")), float(_args.get("z", "0")))
	# One file per name: the clients run at the same time.
	SessionStore.path = "user://e2e_sitzungen_%s.json" % str(_args.get("name", "Anna")).to_lower()
	if str(_args.get("role", "a")) != "pruefe":
		DirAccess.remove_absolute(SessionStore.path)
	get_tree().process_frame.connect(_walk)
	_run()


func _run() -> void:
	var role := str(_args.get("role", "a"))
	var name := str(_args.get("name", "Anna"))
	if role == "ohnekarte":
		await _fetch_map(name)
	if await _join(name):
		match role:
			"a":
				await _role_a(name)
			"b":
				await _role_b()
			"ohnekarte":
				_check("mit geladener Karte beigetreten", _client.state.welcomed)
			"pruefe":
				_check("Neustart: Geld behalten", _client.state.cash == int(_args["geld"]))
				_check("Neustart: Lage behalten", not _client.state.spot.is_empty())
				_check("Neustart: Figur behalten", _wears(name))
			_:
				_walking = true
				if _args.has("messen"):
					await _measure(name)
				await _wait(float(_args.get("dauer", "60")), func() -> bool: return _gone != "")
	if _client != null:
		_client.leave()
		await _wait(0.5, func() -> bool: return false)
	print("E2E ENDE %s Fehler: %d" % [role, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _join(name: String) -> bool:
	_gone = ""
	var account: Dictionary = await _account(name)
	if account.is_empty():
		return false
	_link = NetLink.dial(_url(), 0)
	_client = GameClient.new()
	_client.setup(_link, str(account["konto"]), str(account["nick"]))
	_client.token = str(account["sitzung"])
	_client.map_checksum = SaveGame.map_checksum(_map_dir)
	_client.players_changed.connect(_on_players)
	_client.ping_measured.connect(func(ms: float) -> void: _pings.append(ms))
	_client.rejected.connect(func(code: String, _t: String) -> void: _rejected.append(code))
	_client.disconnected.connect(func(reason: String) -> void: _gone = reason)
	_client.profile_received.connect(_on_profile)
	_client.traffic_received.connect(_traffic.take)
	if str(_args.get("role", "a")) != "pruefe":
		_client.avatar_wish = _look(name)
	var started := Time.get_ticks_msec()
	get_tree().root.add_child(_client)
	var ok := await _wait(20.0, func() -> bool: return _client.state.welcomed or _gone != "")
	ok = ok and _client.state.welcomed
	_check("%s: Beitritt" % name, ok, _gone)
	if ok:
		print("E2E MESSUNG %s Beitritt ms: %d" % [name, Time.get_ticks_msec() - started])
		# Walking happens next to the spot the server knows; x and z are the offset.
		if _base == Vector2.INF:
			var spot := _client.state.spot
			_base = Vector2(float(spot.get("x", 0.0)), float(spot.get("z", 0.0)))
	return ok


## The figure the client picks for [param key] (reproducible for everyone).
static func _look(key: String) -> Dictionary:
	return AvatarProfile.generate(key.hash()).to_dict()


## Get an account: remembered session, otherwise register or (name taken) log in.
func _account(name: String) -> Dictionary:
	var server := "e2e:%d" % int(_args["port"])
	var result: Dictionary = await Konto.session(self, _url(), name, server)
	var label := "gemerkte Sitzung" if result.has("gemerkt") else "Konto"
	_check("%s: %s" % [name, label], result.has("konto"), str(result))
	return result if result.has("konto") else {}


func _url() -> String:
	return "%s://%s:%d" % ["wss" if _args.has("tls") else "ws", _args["host"], int(_args["port"])]


func _on_profile(_id: String, name: String, avatar: Dictionary) -> void:
	var key := PlayerName.id_of(name)
	if not _figures.has(key):
		_figures[key] = []
	_figures[key].append(AvatarCheck.clean(avatar))


## According to the server, did [param player_id] (also) show the figure for [param key]?
func _got(player_id: String, key: String) -> bool:
	return _figures.get(player_id, []).has(AvatarCheck.clean(_look(key)))


## Guest without the server's map: own empty library, ask, load, check.
func _fetch_map(name: String) -> void:
	MapLibrary.root = "user://e2e_gast_karten"
	for entry: Dictionary in MapLibrary.list():
		MapLibrary.delete_map(str(entry["id"]))
	var probe := JoinProbe.new()
	var got: Array[String] = []
	var shares: Array[float] = []
	probe.answered.connect(func(_m: Dictionary, dir: String) -> void: got.append(dir))
	probe.failed.connect(func(text: String) -> void: got.append("FEHLER " + text))
	probe.progressed.connect(func(r: float) -> void: shares.append(r))
	var from := Time.get_ticks_msec()
	get_tree().root.add_child(probe)
	probe.ask(NetLink.dial(_url(), 0), name, "e2e")
	await _wait(60.0, func() -> bool: return not got.is_empty())
	probe.queue_free()
	var ok := not got.is_empty() and got[0].begins_with(MapLibrary.root + "/server_")
	_check("Karte vom Server geladen", ok, str(got))
	if ok:
		_map_dir = got[0]
		var spent := Time.get_ticks_msec() - from
		print("E2E MESSUNG Karte ms: %d, Fortschrittsmeldungen: %d" % [spent, shares.size()])


## On foot 1 m/s back and forth; the heading carries the send time for the latency measurement.
func _walk() -> void:
	if not _walking or _client == null or not _client.state.welcomed:
		return
	var now := Time.get_unix_time_from_system()
	if _base == Vector2.INF:
		return
	var at := _base + _origin + Vector2(pingpong(now, 6.0), 0.0)
	var stamp := fposmod(now, 1000.0)
	_client.report_movement(at, stamp, PlayerModeSwitch.Mode.FUSS)


func _on_players(list: Array) -> void:
	_lists += 1
	var now := fposmod(Time.get_unix_time_from_system(), 1000.0)
	var seen := {}
	for raw: Variant in list:
		var entry := RemotePlayers.clean(raw)
		if entry.is_empty():
			continue
		var key := PlayerName.id_of(str(entry["name"]))
		var before: Dictionary = _others.get(key, {})
		if not before.is_empty() and before["yaw"] != entry["yaw"]:
			_latencies.append(fposmod(now - float(entry["yaw"]), 1000.0) * 1000.0)
		seen[key] = entry
	_others = seen


func _role_a(name: String) -> void:
	_walking = true
	_check("sieht Ben", await _wait(30.0, func() -> bool: return _others.has("ben")))
	_check("Annas Figur beim Server", _wears(name))
	_check("Bens Figur erhalten", await _wait(10.0, func() -> bool: return _got("ben", "Ben")))
	await _measure(name)
	_check("Anna: Verkehr vom Server", _traffic.ok(), str(_traffic))
	_client.request_test_booking()
	var refused := await _wait(5.0, func() -> bool: return _rejected.has("verboten"))
	_check("Testbuchung als Gast abgelehnt", refused and _client.state.cash == 200)
	_rejected.erase("verboten")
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
		_check("zurück: 200 CR", _client.state.cash == 200, str(_client.state.cash))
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
	_check("Ben: Verkehr vom Server", _traffic.ok(), str(_traffic))
	_client.request_avatar(_look("Ben neu"))
	var dressed := await _wait(5.0, func() -> bool: return _wears("Ben neu"))
	_check("Aussehen geändert", dressed)
	await _wait(4.0, func() -> bool: return false)
	_check("fremde Buchung ändert nichts", _client.state.cash == 200, str(_client.state.cash))
	_check("keine abgelehnte Anfrage", _rejected.is_empty(), str(_rejected.slice(0, 5)))


func _wears(key: String) -> bool:
	return AvatarCheck.clean(_client.state.avatar) == AvatarCheck.clean(_look(key))


## Wrong password and foreign session are rejected.
func _second_login(name: String) -> void:
	var wrong: Dictionary = await Konto.wrong_password(self, _url(), name)
	_check("falsches Passwort abgelehnt", str(wrong.get("feld", "")) == "passwort", str(wrong))
	var other := GameClient.new()
	other.setup(NetLink.dial(_url(), 0), _client.state.player_id, name)
	other.token = "erfunden"
	var reason: Array[String] = []
	other.disconnected.connect(func(text: String) -> void: reason.append(text))
	get_tree().root.add_child(other)
	await _wait(5.0, func() -> bool: return not reason.is_empty())
	var ok := not reason.is_empty() and reason[0].contains("anmelden")
	_check("fremder Rechner ohne Sitzung abgewiesen", ok, str(reason))
	other.queue_free()


## Bandwidth, response time and delay of the movements over [constant WINDOW] seconds.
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


## Waits at most [param seconds] until [param done] is true.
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
