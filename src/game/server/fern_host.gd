class_name FernHost
extends RefCounted
## Listen server without port forwarding (docs/multiplayer/REMOTE_ACCESS.md, "Listen server"): key per world
## (`user://server/<welt>/iroh.key`, same world = same ID and same code),
## registration with the coordinator, server password (only as a hash in the world's `zugang.json`).
## The Rust class `IrohServer` accepts; every connection becomes an [IrohGameLink].

## Default maximum when hosting (the host's upload is limited).
const DEFAULT_MAX := 8
const ACCESS_FILE := "zugang.json"
const KEY_FILE := "iroh.key"
const NATIVE := &"IrohServer"
## How often player count and name go to the coordinator (seconds).
const INFO_EVERY := 10.0

## Startup error; "" = running.
var problem: String = ""

var _native: Object
var _dir: String = ""
var _since: float = 0.0
var _info: Dictionary = {}


## Starts for [param world]. [param password]: new password ("" = keep the stored one),
## [param no_password] removes it. Returns "" or the error.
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


## New guests since the last call; also reports the player count.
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


## Discards access tokens (whoever is inside stays until disconnecting).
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
