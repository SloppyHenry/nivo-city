class_name MapDownload
extends RefCounted
## Setzt die Karte eines Servers aus den Stücken zusammen, prüft Größe und Prüfsumme und
## legt sie als neue Karte unter `user://karten/server_…/` ab. Vorhandenes wird nie
## überschrieben.

## Kennzeichnet heruntergeladene Karten in ihrem Ordner.
const MARKER := "vom_server.json"
const PREFIX := "server_"
## Mehr Stücke kann eine erlaubte Karte nicht haben.
const MAX_PARTS := MapData.MAX_BYTES / MapShare.PART_BYTES + 2

## Nächstes fehlendes Stück.
var next: int = 0
var parts: int = 0
## "" solange nichts schiefging.
var error: String = ""
## Ordner der fertigen Karte; "" solange unfertig.
var dir: String = ""

var _checksum: String
var _size: int = 0
var _packed := PackedByteArray()
var _server: String


## [param checksum] aus der Auskunft; [param server] kommt in die Kennzeichnung.
func _init(checksum: String, server: String = "") -> void:
	_checksum = checksum
	_server = server


func done() -> bool:
	return not dir.is_empty() or not error.is_empty()


func progress() -> float:
	return 0.0 if parts == 0 else float(next) / parts


## Nimmt eine Nachricht `karte_stueck`; fremde oder doppelte Stücke bleiben unbeachtet.
func accept(msg: Dictionary) -> void:
	if done() or int(msg["ab"]) != next:
		return
	if next == 0:
		parts = int(msg["teile"])
		_size = int(msg["groesse"])
		if parts < 1 or parts > MAX_PARTS or _size < 1 or _size > MapData.MAX_BYTES:
			error = "Die Karte des Servers ist zu groß"
			return
	var data := Marshalls.base64_to_raw(str(msg["daten"]))
	if str(msg["pruefsumme"]) != _checksum or data.is_empty():
		error = "Die Karte des Servers kam beschädigt an"
		return
	_packed.append_array(data)
	if _packed.size() > MapData.MAX_BYTES + MapShare.PART_BYTES:
		error = "Die Karte des Servers ist zu groß"
		return
	next += 1
	if next == parts:
		_finish()


func _finish() -> void:
	var raw := _packed.decompress(_size, FileAccess.COMPRESSION_GZIP)
	if raw.size() != _size or _sha256(raw) != _checksum:
		error = "Die Karte des Servers kam beschädigt an (Prüfsumme)"
		return
	var target := _free_dir()
	if target.is_empty() or not _write(target, raw):
		error = "Die Karte ließ sich nicht speichern"
	elif MapStore.load_map(target) == null:
		MapLibrary.delete_map(target.get_file())
		error = "Die Karte des Servers ist ungültig"
	else:
		dir = target


## Ein noch nicht vorhandener Ordner; "" wenn sich keiner findet.
func _free_dir() -> String:
	var base := PREFIX + _checksum.left(12)
	for n: int in range(1, 100):
		var path := MapLibrary.user_dir(base if n == 1 else "%s_%d" % [base, n])
		if not path.is_empty() and not DirAccess.dir_exists_absolute(path):
			return path
	return ""


func _write(target: String, raw: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(target) != OK:
		return false
	var map := FileAccess.open(target.path_join(MapData.FILE), FileAccess.WRITE)
	var mark := FileAccess.open(target.path_join(MARKER), FileAccess.WRITE)
	if map == null or mark == null:
		return false
	return map.store_buffer(raw) and mark.store_string(JSON.stringify({"server": _server}))


static func _sha256(data: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish().hex_encode()
