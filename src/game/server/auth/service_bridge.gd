class_name ServiceBridge
extends RefCounted
## Connects a [GameHost] to the admin service: join check, events,
## metrics, chat and the service's commands (settings, disconnect, mute, delete chat,
## message to all, restart). Everything goes through [ServerHub] and [ServerCore].

## The service requests a restart (the game server saves and exits).
signal restart_requested

const STATS_SECONDS := 5.0
const SERVER_NAME := "Server"

var link: ServiceLink
var gate: JoinGate
var companions: CompanionDesk
var stats := ServerStats.new()
var map_id: String = ""
## Message for the next connection (e.g. the last run didn't exit cleanly).
var startup_note: String = ""
var _host: GameHost
var _since_stats: float = 0.0
var _started_ms: int = Time.get_ticks_msec()
var _welcome: String = ""
## Line number at the service → line number in the game (for deleting).
var _line_ids: Dictionary[int, int] = {}


func _init(host: GameHost, url: String, secret: String) -> void:
	_host = host
	link = ServiceLink.new(url, secret)
	gate = JoinGate.new(link)
	link.message.connect(_on_message)
	link.connected.connect(_on_connected)
	var hub := host.server_hub()
	hub.gate = gate
	companions = CompanionDesk.new(hub, link.send)
	host.server_core().accounts = RemoteAccounts.new(gate)
	hub.chat.said.connect(_on_said)
	host.player_joined.connect(_on_joined)
	host.player_left.connect(
		func(id: String, why: String) -> void:
			event("verlassen", "%s verlässt (%s)" % [_name(id), why], id)
	)


## Once per frame with the tick duration in milliseconds.
func tick(delta: float, tick_ms: float) -> void:
	link.poll(delta)
	gate.tick(delta)
	companions.tick(delta)
	stats.tick_took(tick_ms)
	_since_stats += delta
	if _since_stats >= STATS_SECONDS:
		_since_stats = 0.0
		var hub := _host.server_hub()
		var uptime := (Time.get_ticks_msec() - _started_ms) / 1000
		var karte := MapFeatures.for_guests(_host.server_core().map_info)
		link.send(
			stats.sample(
				hub.players().size(),
				hub.message_count,
				hub.bytes_total(),
				map_id,
				uptime,
				karte.get("format", {})
			)
		)


func _on_connected() -> void:
	companions.clear()
	event("start", "Spielserver verbunden (Karte %s)" % map_id, "")
	if not startup_note.is_empty():
		event("ausfall", startup_note, "")
		startup_note = ""
	for id: String in _host.server_hub().players():
		event("beitritt", "%s ist online" % _name(id), id)


func event(kind: String, text: String, account: String) -> void:
	link.send({"typ": "ereignis", "art": kind, "text": text, "konto": account})


func _name(id: String) -> String:
	return _host.player_name(id)


func _on_joined(id: String) -> void:
	event("beitritt", "%s tritt bei" % _name(id), id)
	var entry := gate.confirmed.values().filter(
		func(e: Dictionary) -> bool: return e["konto"] == id
	)
	if not entry.is_empty():
		_host.server_hub().chat.muted[id] = float(entry[0]["stumm_bis"])
	if not _welcome.is_empty():
		_system_to([id], _welcome)


func _on_said(id: int, player_id: String, name: String, text: String) -> void:
	link.send({"typ": "chat", "anfrage": id, "konto": player_id, "name": name, "text": text})


func _on_message(msg: Dictionary) -> void:
	if companions.take(msg):
		return
	var hub := _host.server_hub()
	match str(msg.get("typ", "")):
		"einstellungen":
			ServerSettingsFile.apply_live(msg.get("werte", {}), _host)
			_welcome = str((msg.get("werte", {}) as Dictionary).get("begruessung", ""))
		"trennen":
			gate.forget(str(msg["konto"]))
			hub.kick(str(msg["konto"]), str(msg.get("grund", "")))
		"konto_loeschen":
			var account := str(msg.get("konto", ""))
			gate.forget(account)
			hub.kick(account, "Konto gelöscht")
			PlayerRemoval.run(hub.core, account)
		"stumm":
			hub.chat.muted[str(msg["konto"])] = float(msg.get("bis", 0))
		"chat_id":
			if _line_ids.size() > 2000:
				_line_ids.clear()
			_line_ids[int(msg.get("id", 0))] = int(msg.get("anfrage", 0))
		"chat_loeschen":
			var line := int(_line_ids.get(int(msg.get("id", 0)), -1))
			for to: String in hub.core.connected_ids():
				hub.deliver([ChatMessage.removed(to, line)])
		"nachricht_an_alle":
			_system_to(hub.core.connected_ids(), str(msg.get("text", "")))
		"neustart":
			restart_requested.emit()


func _system_to(ids: Array[String], text: String) -> void:
	var hub := _host.server_hub()
	hub.deliver(
		hub.chat.lines(
			hub.chat.next_id(), ChatMessage.SERVER, SERVER_NAME, ChatMessage.clean(text), ids
		)
	)
