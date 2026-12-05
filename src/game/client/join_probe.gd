class_name JoinProbe
extends Node
## Fragt vor dem Beitritt beim Server nach Karte und Platz. Fehlt die Karte hier, lädt sie
## sie über dieselbe Verbindung herunter ([MapDownload]). Dann trennt sie wieder.

## [param map] ist die Karte des Servers, [param dir] der eigene Ordner dazu.
signal answered(map: Dictionary, dir: String)
signal failed(text: String)
## Fortschritt des Herunterladens von 0 bis 1.
signal progressed(ratio: float)

const TIMEOUT := 10.0
const FERN_TIMEOUT := 25.0
## Abstand zwischen zwei Stücken in s; bleibt unter der Rate des Servers.
const REQUEST_PAUSE := 0.05

var _link: GameLink
var _age: float = 0.0
var _done: bool = false
var _id: String = ""
var _server: String = ""
var _map: Dictionary = {}
var _download: MapDownload
## Wartezeit bis zur nächsten Anfrage; negativ = keine offen.
var _due: float = -1.0
var _request: int = 1


## Frage über [param link] für den Spielernamen [param player_name];
## [param server] benennt den Server in heruntergeladenen Karten.
func ask(link: GameLink, player_name: String, server: String = "") -> void:
	if link == null:
		_fail("Diese Adresse ist unbrauchbar")
		return
	_link = link
	_server = server
	_id = PlayerName.id_of(player_name)
	_link.message_received.connect(_on_message)
	_link.closed.connect(func(reason: String) -> void: _fail(reason))
	_link.send_request(GameMessage.query(_request, _id))


func _process(delta: float) -> void:
	if _link == null:
		return
	_link.poll()
	if _done:
		return
	_age += minf(delta, 1.0)
	if _age > (FERN_TIMEOUT if _link is IrohGameLink else TIMEOUT):
		_fail(NetLink.NO_ANSWER)
		return
	if _due >= 0.0:
		_due -= delta
		if _due < 0.0:
			_request += 1
			_link.send_request(MapMessage.request(_request, _id, _download.next))


func _on_message(msg: Dictionary) -> void:
	if _done:
		return
	if msg["typ"] == GameMessage.FEHLER:
		_fail(str(msg["text"]))
	elif msg["typ"] == GameMessage.AUSKUNFT_ANTWORT and _download == null:
		_on_answer(msg)
	elif msg["typ"] == GameMessage.KARTE_STUECK and _download != null:
		_on_part(msg)


func _on_answer(msg: Dictionary) -> void:
	_map = msg["karte"]
	if not str(msg["grund"]).is_empty():
		_fail(str(msg["grund"]))
		return
	var dir := MapMatch.find(_map)
	if not dir.is_empty():
		_succeed(dir)
		return
	var checksum := str(_map.get("pruefsumme", ""))
	if checksum.is_empty():
		_fail(MapMatch.mismatch_text(_map))
		return
	_download = MapDownload.new(checksum, _server)
	_due = 0.0
	progressed.emit(0.0)


func _on_part(msg: Dictionary) -> void:
	var before := _download.next
	_download.accept(msg)
	if not _download.error.is_empty():
		_fail(_download.error)
	elif _download.next > before:
		_age = 0.0
		progressed.emit(_download.progress())
		if _download.done():
			_succeed(_download.dir)
		else:
			_due = REQUEST_PAUSE


func _succeed(dir: String) -> void:
	if _close():
		answered.emit(_map, dir)


func _fail(text: String) -> void:
	if _close():
		failed.emit(text)


## false, wenn schon ein Ergebnis gemeldet ist.
func _close() -> bool:
	if _done:
		return false
	_done = true
	if _link != null:
		_link.close()
	return true
