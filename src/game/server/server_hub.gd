class_name ServerHub
extends RefCounted
## Verbindet die Leitungen mit dem [ServerCore]: bindet jede Verbindung an ihre Spieler-ID,
## setzt Rate, Länge und Zeitüberschreitung durch und stellt Antworten und Rundsendungen zu.
## Reine Logik ohne Node; [method tick] ruft der Besitzer einmal je Frame.

signal player_joined(player_id: String)
signal player_left(player_id: String, reason: String)

## Bis dahin muss ein Gast `hallo` geschickt haben.
const HELLO_SECONDS := 5.0
## So lange darf ein Gast schweigen.
const IDLE_SECONDS := 10.0
## Ein Bildaussetzer des Servers zählt höchstens so viel.
const MAX_STEP := 1.0
## Längste Anfrage eines Gasts in Bytes.
const MAX_REQUEST_BYTES := 4096
## Verbindungen ohne Anmeldung, die über die Spielerzahl hinaus geduldet werden.
const SPARE_PEERS := 8
## So lange darf eine geschlossene Verbindung noch senden.
const CLOSE_SECONDS := 2.0
## Pause nach einer fehlgeschlagenen Konten-Anfrage, Trennung nach so vielen Fehlern.
const LOGIN_PAUSE := 1.0
const MAX_LOGIN_FAILS := 10

const TIMEOUT_TEXT := "Zeitüberschreitung"
const FULL_TEXT := "Der Server ist voll"
const SLOW_TEXT := "Anmeldung dauert zu lange"
const ABUSE_TEXT := "Zu viele Nachrichten"
const LOGIN_WAIT_TEXT := "Bitte kurz warten und erneut versuchen"
const LOGIN_ABUSE_TEXT := "Zu viele Fehlversuche"

var core: ServerCore
var chat := ChatRelay.new()
## Beitrittsprüfung beim Verwaltungsdienst; null = keine (Listen-Server, Tests).
var gate: JoinGate
## Beitrittspasswort ("" = keins) und Zusatzangaben der Auskunft ([ChatMessage.OPTIONAL]).
var join_password: String = ""
var info_extra: Dictionary = {}
## Gezählte Nachrichten (rein und raus) und Bytes geschlossener Leitungen.
var message_count: int = 0
var _bytes_gone: int = 0

var _peers: Array[ServerPeer] = []
## Geschlossene Verbindungen, die noch auslaufen: [Leitung, Restzeit].
var _closing: Array[Array] = []


func _init(p_core: ServerCore) -> void:
	core = p_core


## Der Spieler im selben Prozess; er ist immer [constant GameMessage.LOCAL_PLAYER].
func add_local(link: GameLink) -> void:
	_add(ServerPeer.new(link, true))


## Eine Verbindung von außen.
func add_guest(link: GameLink) -> void:
	if _peers.size() >= core.max_guests + SPARE_PEERS:
		_retire(link, FULL_TEXT)
		return
	if link is NetLink:
		(link as NetLink).max_incoming = MAX_REQUEST_BYTES
	_add(ServerPeer.new(link))


## IDs der angemeldeten Spieler.
func players() -> Array[String]:
	var out: Array[String] = []
	for peer: ServerPeer in _peers:
		if not peer.player_id.is_empty():
			out.append(peer.player_id)
	return out


## Zeit weiterzählen, Post zustellen, Grenzen prüfen.
func tick(delta: float) -> void:
	deliver(core.tick(delta))
	var step := clampf(delta, 0.0, MAX_STEP)
	for peer: ServerPeer in _peers.duplicate():
		peer.age += step
		peer.idle += step
		peer.guard.refill(step)
		peer.login_wait = maxf(peer.login_wait - step, 0.0)
		peer.link.poll()
		if _peers.has(peer):
			_check(peer)
	_drain(step)


## Rundsendungen an die angemeldeten Empfänger (`spieler_id`) verteilen.
func deliver(messages: Array[Dictionary]) -> void:
	for msg: Dictionary in messages:
		for peer: ServerPeer in _peers:
			if peer.player_id == str(msg.get("spieler_id", "")):
				peer.link.send_request(msg)
				message_count += 1


## Alle Gäste trennen (Server endet).
func close_guests(reason: String) -> void:
	for peer: ServerPeer in _peers.duplicate():
		if not peer.local:
			_remove(peer, reason)


## true, solange geschlossene Verbindungen noch senden.
func is_draining() -> bool:
	return not _closing.is_empty()


## Nur auslaufende Verbindungen weitertreiben (beim Herunterfahren).
func drain(delta: float) -> void:
	_drain(delta)


func _add(peer: ServerPeer) -> void:
	_peers.append(peer)
	peer.link.message_received.connect(_on_message.bind(peer))
	peer.link.closed.connect(_on_closed.bind(peer))


func _on_message(msg: Dictionary, peer: ServerPeer) -> void:
	if not _peers.has(peer):
		return
	peer.idle = 0.0
	message_count += 1
	if not peer.local and not _admit(msg, peer):
		return
	if msg["typ"] == ChatMessage.CHAT_SENDEN:
		var name := core.record(peer.player_id).name
		deliver(chat.take(msg, peer.player_id, name, core.connected_ids()))
		return
	var hello: bool = (
		not peer.local and peer.player_id.is_empty() and msg["typ"] == GameMessage.HALLO
	)
	if hello and not _hello_allowed(msg, peer):
		return
	_handle(msg, peer)


## `hallo` eines Gasts: Passwort prüfen, beim Dienst nachfragen (wartet dann).
func _hello_allowed(msg: Dictionary, peer: ServerPeer) -> bool:
	if not join_password.is_empty() and str(msg.get("server_passwort", "")) != join_password:
		_refuse(msg, peer, "Falsches Beitrittspasswort")
		return false
	if gate == null or gate.passed(msg):
		return true
	gate.check(msg, _after_gate.bind(msg, peer))
	return false


func _after_gate(ok: bool, reason: String, msg: Dictionary, peer: ServerPeer) -> void:
	if not _peers.has(peer):
		return
	if ok:
		_handle(msg, peer)
	else:
		_refuse(msg, peer, reason)


func _refuse(msg: Dictionary, peer: ServerPeer, reason: String) -> void:
	peer.link.send_request(GameMessage.error(ServerCore.ERR_TOKEN, reason, msg))
	_remove(peer, reason)


## Spieler [param player_id] trennen (Verwaltung); false, wenn er nicht verbunden ist.
func kick(player_id: String, reason: String) -> bool:
	for peer: ServerPeer in _peers:
		if peer.player_id == player_id and not peer.local:
			peer.link.send_request(GameMessage.error(ServerCore.ERR_FORBIDDEN, reason))
			_remove(peer, reason)
			return true
	return false


func bytes_total() -> int:
	var sum := _bytes_gone
	for peer: ServerPeer in _peers:
		sum += _bytes_of(peer.link)
	return sum


static func _bytes_of(link: GameLink) -> int:
	var net := link as NetLink
	return 0 if net == null else net.bytes_sent + net.bytes_received


func _handle(msg: Dictionary, peer: ServerPeer) -> void:
	var account := AccountMessage.is_request(str(msg["typ"])) and not peer.local
	if account and peer.login_wait > 0.0:
		peer.link.send_request(GameMessage.error(ServerCore.ERR_RATE, LOGIN_WAIT_TEXT, msg))
		return
	var replies := core.handle(msg)
	if account and replies[0]["typ"] == GameMessage.FEHLER:
		_login_failed(replies, peer)
		return
	if peer.player_id.is_empty() and msg["typ"] == GameMessage.HALLO:
		_bind(str(msg["spieler_id"]), replies, peer)
		return
	for reply: Dictionary in replies:
		if reply["typ"] == GameMessage.KARTE_STUECK:
			_count_part(peer)
		elif reply["typ"] == GameMessage.AUSKUNFT_ANTWORT:
			reply.merge(info_extra)
		peer.link.send_request(reply)


## Fehlversuch einer Verbindung: Pause, nach [constant MAX_LOGIN_FAILS] trennen.
func _login_failed(replies: Array[Dictionary], peer: ServerPeer) -> void:
	for reply: Dictionary in replies:
		peer.link.send_request(reply)
	peer.login_fails += 1
	peer.login_wait = LOGIN_PAUSE
	if peer.login_fails >= MAX_LOGIN_FAILS:
		_remove(peer, LOGIN_ABUSE_TEXT)


## Wer die Karte lädt, darf sich dafür Zeit lassen, aber nur für höchstens zwei Durchgänge.
func _count_part(peer: ServerPeer) -> void:
	peer.map_parts += 1
	if peer.player_id.is_empty() and peer.map_parts <= core.map_share.parts() * 2:
		peer.age = 0.0


## Antwort auf ein `hallo`: binden oder mit Begründung trennen.
func _bind(player_id: String, replies: Array[Dictionary], peer: ServerPeer) -> void:
	for reply: Dictionary in replies:
		peer.link.send_request(reply)
	if replies.is_empty() or replies[0]["typ"] != GameMessage.WILLKOMMEN:
		if not peer.local:
			_remove(peer, str(replies[0].get("text", "")) if not replies.is_empty() else "")
		return
	peer.player_id = player_id
	player_joined.emit(player_id)


## Rate und Bindung eines Gasts prüfen.
func _admit(msg: Dictionary, peer: ServerPeer) -> bool:
	if not peer.guard.take():
		if peer.guard.strikes == 1:
			peer.link.send_request(GameMessage.error(ServerCore.ERR_RATE, ABUSE_TEXT, msg))
		return false
	var claimed := str(msg.get("spieler_id", ""))
	var problem := ""
	if claimed == GameMessage.LOCAL_PLAYER:
		problem = "Diese Spieler-ID ist vergeben"
	elif not peer.player_id.is_empty() and claimed != peer.player_id:
		problem = "Fremde Spieler-ID"
	elif peer.player_id.is_empty() and not ServerCore.is_open_request(str(msg["typ"])):
		problem = "Erst „hallo“ schicken"
	if problem.is_empty():
		return true
	peer.link.send_request(GameMessage.error(ServerCore.ERR_FORBIDDEN, problem, msg))
	return false


func _check(peer: ServerPeer) -> void:
	if peer.local:
		return
	# Unlesbare Nachrichten zählen wie Verstöße gegen die Rate.
	peer.guard.strikes += peer.link.dropped - peer.counted_drops
	peer.counted_drops = peer.link.dropped
	if peer.guard.is_abusive():
		_remove(peer, ABUSE_TEXT)
	elif peer.player_id.is_empty() and peer.age > HELLO_SECONDS:
		_remove(peer, SLOW_TEXT)
	elif peer.idle > IDLE_SECONDS:
		_remove(peer, TIMEOUT_TEXT)


func _on_closed(reason: String, peer: ServerPeer) -> void:
	if _peers.has(peer):
		_remove(peer, reason)


func _remove(peer: ServerPeer, reason: String) -> void:
	_peers.erase(peer)
	_bytes_gone += _bytes_of(peer.link)
	if not peer.link.is_closed():
		_retire(peer.link, reason)
	if not peer.player_id.is_empty():
		core.leave(peer.player_id)
		player_left.emit(peer.player_id, reason)


func _retire(link: GameLink, reason: String) -> void:
	link.close(reason)
	_closing.append([link, CLOSE_SECONDS])


func _drain(delta: float) -> void:
	for entry: Array in _closing.duplicate():
		var link: GameLink = entry[0]
		entry[1] = float(entry[1]) - delta
		link.poll()
		if link.is_closed() or float(entry[1]) <= 0.0:
			_closing.erase(entry)
