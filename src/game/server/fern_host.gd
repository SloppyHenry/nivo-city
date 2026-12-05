class_name FernHost
extends RefCounted
## Listen-Server ohne Portfreigabe (docs/server/RELAY.md §4a): Schlüssel je Welt
## (`user://server/<welt>/iroh.key`, gleiche Welt = gleiche ID und gleicher Code),
## Anmeldung beim Koordinator, Serverpasswort (nur als Hash in `zugang.json` der Welt).
## Die Rust-Klasse `IrohServer` nimmt an; jede Verbindung wird ein [IrohGameLink].

## Standard-Höchstzahl beim Hosten (Upload des Hosts ist knapp).
const DEFAULT_MAX := 8
const ACCESS_FILE := "zugang.json"
const KEY_FILE := "iroh.key"
const NATIVE := &"IrohServer"
## So oft gehen Spielerzahl und Name an den Koordinator (Sekunden).
const INFO_EVERY := 10.0

## Fehler beim Start; "" = läuft.
var problem: String = ""

var _native: Object
var _dir: String = ""
var _since: float = 0.0
var _info: Dictionary = {}


## Startet für [param world]. [param password]: neues Passwort ("" = gespeichertes behalten),
## [param no_password] entfernt es. Liefert "" oder den Fehler.
func start(world: String, password: String, no_password: bool, info: Dictionary) -> String:
	if not ClassDB.class_exists(NATIVE):
		problem = FernAddress.NO_LIBRARY
		return problem
	_dir = WorldStore.root.path_join(world)
	DirAccess.make_dir_recursive_absolute(_dir)
	_info = info
	_native = ClassDB.instantiate(NATIVE)
	var key := ProjectSettings.globalize_path(_dir.path_join(KEY_FILE))
	var access := FileAccess.get_file_as_string(_dir.path_join(ACCESS_FILE))
	problem = _native.call(&"start", key, access, "", "", JSON.stringify(info))
	if not problem.is_empty():
		_native = null
		return problem
	if no_password:
		_store(_native.call(&"set_password", ""))
	elif not password.is_empty():
		_store(_native.call(&"set_password", password))
	return ""


func is_running() -> bool:
	return _native != null


## Neue Gäste seit dem letzten Aufruf; meldet nebenbei die Spielerzahl.
func poll(delta: float, players: int) -> Array[IrohGameLink]:
	var out: Array[IrohGameLink] = []
	if _native == null:
		return out
	for native: Object in _native.call(&"take_links"):
		out.append(IrohGameLink.wrap(native))
	_since += delta
	if _since >= INFO_EVERY:
		_since = 0.0
		_info["spieler"] = players
		_native.call(&"set_info", JSON.stringify(_info))
		_store(_native.call(&"access_json"))
	return out


## {id, code, status, passwort, direkt, relay}
func info() -> Dictionary:
	if _native == null:
		return {}
	var data: Variant = JSON.parse_string(_native.call(&"info_json"))
	return data if data is Dictionary else {}


func code() -> String:
	return str(info().get("code", ""))


func reroll_code() -> void:
	if _native != null:
		_native.call(&"reroll_code")


## Zugangstoken verwerfen (wer drin ist, bleibt bis zum Trennen).
func forget_tokens() -> void:
	if _native != null:
		_store(_native.call(&"forget_tokens"))


func stop() -> void:
	if _native == null:
		return
	_store(_native.call(&"access_json"))
	_native.call(&"stop")
	_native = null


func _store(access: String) -> void:
	if access.is_empty() or _dir.is_empty():
		return
	var f := FileAccess.open(_dir.path_join(ACCESS_FILE), FileAccess.WRITE)
	if f != null:
		f.store_string(access)
		f.close()
