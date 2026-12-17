class_name CentralLogin
extends RefCounted
## The Nivo account of this device ("stay logged in" at the coordinator), in
## `user://nivo_konto.json`: {koordinator, geraet, konto, nick}. The device token only buys
## one-hour tokens from the coordinator, for whichever server is being joined, so one login
## works on every server (public, self-hosted, by IP). It never goes to a game server.
## Never the password.

const PATH := "user://nivo_konto.json"
const MAX_BYTES := 16 * 1024

## File path; tests set their own.
static var path: String = PATH


## The remembered login: {koordinator, geraet, konto, nick}; {} without one.
## With [param coordinator] only if it belongs to that coordinator.
static func read(coordinator: String = "") -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_BYTES:
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		return {}
	var d: Dictionary = data
	for key: String in ["koordinator", "geraet", "konto", "nick"]:
		if not d.get(key) is String or str(d[key]).is_empty():
			return {}
	if not coordinator.is_empty() and _same(str(d["koordinator"]), coordinator):
		return d
	return d if coordinator.is_empty() else {}


## Remembers device token [param device] at [param coordinator] for [param login]
## ({konto, nick}).
static func store(coordinator: String, device: String, login: Dictionary) -> bool:
	var entry := {
		"koordinator": coordinator.strip_edges().trim_suffix("/"),
		"geraet": device,
		"konto": str(login.get("konto", "")),
		"nick": str(login.get("nick", "")),
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	return f != null and f.store_string(JSON.stringify(entry, "\t"))


static func forget() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Name of this device as the account's device list shows it.
static func device_name() -> String:
	var model := OS.get_model_name()
	var text := OS.get_name() if model.is_empty() or model == "GenericDevice" else model
	return ("Nivo City · %s" % text).left(40)


static func _same(a: String, b: String) -> bool:
	return a.strip_edges().trim_suffix("/") == b.strip_edges().trim_suffix("/")
