class_name SaveGame
extends RefCounted
## Save games under `user://spielstaende/<slot>/` (stand.json + vorschau.png), separate from
## maps. A save only refers to the map (kind, ID, checksum of karte.json).
## Only text is read; any deviation gives an empty save instead of a crash.
## The sections `profil`, `geld` and `uhr` are written by the server only ([ServerSections]);
## if they are broken, defaults apply there. Version 1 saves are converted.

const ROOT := "user://spielstaende"
const FILE := "stand.json"
const PREVIEW := "vorschau.png"
## Copy of a save from before its homes were converted to other room sizes (`masse`).
const BEFORE_REBUILD := "stand.json.vor_masse_%d"
## Copy of a save from before homes moved to other houses ([HomeMove]), one per day.
const BEFORE_MOVE := "stand.json.vor_umzug_%s"
const VERSION := 2
## Oldest version that is still read.
const FIRST_VERSION := 1
## Room for every home a player can own, fully furnished (about 20 KB each).
const MAX_BYTES := 2 * 1024 * 1024
const SLOT_COUNT := 5
const QUICK := "schnell"
const AUTO := "auto"
const KIND_NEONTAL := "neontal"
const KIND_USER := "user"
const LIMIT := 1.0e6

enum MapCheck { SAME, CHANGED, MISSING }

## Root folder; tests set their own.
static var root: String = ROOT


## All slots in display order: quick save, autosave, slots 1 to 5.
static func slots() -> Array[String]:
	var out: Array[String] = [QUICK, AUTO]
	for i: int in SLOT_COUNT:
		out.append("platz%d" % (i + 1))
	return out


static func is_valid_slot(slot: String) -> bool:
	return slots().has(slot)


static func slot_dir(slot: String) -> String:
	return "" if not is_valid_slot(slot) else root.path_join(slot)


static func slot_label(slot: String) -> String:
	if slot == QUICK:
		return "Schnellspeicher"
	if slot == AUTO:
		return "Autosave"
	return "Platz %s" % slot.trim_prefix("platz")


## Checksum of the map file in [param map_dir]; "" if it doesn't exist.
static func map_checksum(map_dir: String) -> String:
	var path := map_dir.path_join(MapData.FILE)
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


## Map folder for the save's `karte` value; "" if the map is missing.
static func map_dir(karte: Dictionary) -> String:
	if str(karte.get("art", "")) == KIND_USER:
		var dir := MapLibrary.user_dir(str(karte.get("id", "")))
		return (
			dir
			if not dir.is_empty() and FileAccess.file_exists(dir.path_join(MapData.FILE))
			else ""
		)
	return MapSource.NEONTAL_DIR


## `karte` for the currently active map source ([param active_dir] like [member MapSource.active_dir]).
static func map_ref(active_dir: String, display_name: String) -> Dictionary:
	var dir := active_dir if not active_dir.is_empty() else MapSource.NEONTAL_DIR
	var user := not active_dir.is_empty()
	var id := ""
	if user:
		id = active_dir.trim_prefix(MapLibrary.root + "/").get_slice("/", 0)
	return {
		"art": KIND_USER if user else KIND_NEONTAL,
		"id": id,
		"name": display_name,
		"pruefsumme": map_checksum(dir),
	}


## State of the map since saving.
static func map_state(data: Dictionary) -> int:
	var karte: Dictionary = data.get("karte", {})
	var dir := map_dir(karte)
	if dir.is_empty():
		return MapCheck.MISSING
	var sum := map_checksum(dir)
	if sum.is_empty():
		return MapCheck.MISSING
	return MapCheck.SAME if sum == str(karte.get("pruefsumme", "")) else MapCheck.CHANGED


## Writes [param data] plus an optional preview image; atomically via a temp file.
static func write(slot: String, data: Dictionary, preview: Image = null) -> bool:
	var dir := slot_dir(slot)
	if dir.is_empty() or DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	data["version"] = VERSION
	var tmp := dir.path_join(FILE + ".tmp")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if preview != null and not preview.is_empty():
		preview.save_png(dir.path_join(PREVIEW))
	var target := dir.path_join(FILE)
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(target)
	return DirAccess.rename_absolute(tmp, target) == OK


## Reads and sanitizes a save; {} for a missing or damaged file.
static func read(slot: String) -> Dictionary:
	var dir := slot_dir(slot)
	if dir.is_empty():
		return {}
	var path := dir.path_join(FILE)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_BYTES:
		return {}
	var raw: Variant = JSON.parse_string(f.get_as_text())
	return sanitize(raw)


## Like [method read], for playing on: names the slot (`platz`) and, if loading converts the
## homes, keeps the file as it was. To go back, rename the copy to [constant FILE].
static func open(slot: String) -> Dictionary:
	var data := read(slot)
	if data.is_empty():
		return data
	data["platz"] = slot
	var raw: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(slot_dir(slot).path_join(FILE))
	)
	var size := HomeRules.rebuild_to(raw.get("wohnungen"))
	if size > 0:
		_keep(slot, BEFORE_REBUILD % size)
	return data


## Keeps the save in [param slot] as it was before homes moved; call it before saving again.
static func keep_before_move(slot: String) -> void:
	_keep(slot, BEFORE_MOVE % Time.get_date_string_from_system())


## Copies the save in [param slot] to [param name] next to it. An earlier copy stays; a
## different save in the same slot gets a number.
static func _keep(slot: String, name: String) -> void:
	var dir := slot_dir(slot)
	if dir.is_empty() or not FileAccess.file_exists(dir.path_join(FILE)):
		return
	var source := dir.path_join(FILE)
	var sum := FileAccess.get_sha256(source)
	var copy := dir.path_join(name)
	var number := 1
	while FileAccess.file_exists(copy):
		if FileAccess.get_sha256(copy) == sum:
			return
		number += 1
		copy = dir.path_join("%s_%d" % [name, number])
	if DirAccess.copy_absolute(source, copy) == OK:
		print("Spielstand vor dem Umbau der Wohnungen gesichert: %s" % copy)
	else:
		push_warning("Sicherung des Spielstands fehlgeschlagen: %s" % copy)


## Checks types and value ranges; returns {} on any defect.
static func sanitize(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	var version: Variant = d.get("version")
	if not _num(version) or int(version) < FIRST_VERSION or int(version) > VERSION:
		return {}
	var karte: Variant = d.get("karte")
	var spieler: Variant = d.get("spieler")
	if not karte is Dictionary or not spieler is Dictionary:
		return {}
	var k: Dictionary = karte
	var s: Dictionary = spieler
	for key: String in ["art", "id", "name", "pruefsumme"]:
		if not k.get(key) is String:
			return {}
	if not [KIND_NEONTAL, KIND_USER].has(str(k["art"])):
		return {}
	for key: String in ["x", "z", "yaw"]:
		if not _num(s.get(key)):
			return {}
	var out := {
		"version": VERSION,
		"karte": _bounded_map(k),
		"spieler":
		{
			"modus": clampi(int(s.get("modus", 2)), 0, 2),
			"x": float(s["x"]),
			"z": float(s["z"]),
			"yaw": float(s["yaw"]),
		},
		"datum": str(d.get("datum", "")).left(40),
	}
	var place := ServerPlace.of(s.get("ort"))
	if not place.is_empty():
		out["spieler"]["ort"] = place
	out.merge(ServerSections.sanitize(d if int(version) == VERSION else _from_v1(d)))
	# Furnished homes and the furniture storage; [method GameHost.restore] validates them.
	if d.get("wohnungen") is Dictionary:
		out["wohnungen"] = d["wohnungen"]
	if d.get("parkanlagen") is Dictionary:
		out["parkanlagen"] = d["parkanlagen"]
	if d.get(DoorDesk.SECTION) is Dictionary:
		out[DoorDesk.SECTION] = d[DoorDesk.SECTION]
	return out


## Validated map reference with truncated texts.
static func _bounded_map(karte: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["art", "id", "name", "pruefsumme"]:
		out[key] = str(karte[key]).left(80)
	return out


## Server sections of a version 1 save: name "Gast", figure from the fixed seed,
## starting money; the clock takes over the old play time.
static func _from_v1(old: Dictionary) -> Dictionary:
	var out := ServerSections.defaults()
	out["uhr"] = {"sekunden": old.get("spielzeit")}
	return out


static func _num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) < LIMIT


## Overview of all slots for menus: {slot, label, leer, ok, daten, vorschau}.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for slot: String in slots():
		var dir := slot_dir(slot)
		var exists := FileAccess.file_exists(dir.path_join(FILE))
		var data := read(slot) if exists else {}
		(
			out
			. append(
				{
					"slot": slot,
					"label": slot_label(slot),
					"leer": not exists,
					"ok": exists and not data.is_empty(),
					"daten": data,
					"vorschau": dir.path_join(PREVIEW),
				}
			)
		)
	return out


static func delete(slot: String) -> bool:
	var dir := slot_dir(slot)
	if dir.is_empty() or not DirAccess.dir_exists_absolute(dir):
		return false
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	return DirAccess.remove_absolute(dir) == OK


## Time of day (hours) from the play time: starts at 21:00, one game hour per minute, unless
## the map's day rule [param rule] (`uhr.tag`, [MapEnvironment]) says otherwise.
static func clock_hours(play_seconds: float, rule: Dictionary = {}) -> float:
	return MapEnvironment.hours(play_seconds, rule)


## "21:30" from hours.
static func clock_text(hours: float) -> String:
	var h := int(hours)
	return "%02d:%02d" % [h, int((hours - float(h)) * 60.0)]


## "1 h 05 min" from seconds.
static func duration_text(seconds: float) -> String:
	var m := int(seconds / 60.0)
	return "%d h %02d min" % [m / 60, m % 60]
