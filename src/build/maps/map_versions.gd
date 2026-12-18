class_name MapVersions
extends RefCounted
## Older states of a map: every backup is a folder `<map>/versionen/<unix>_<reason>/` with
## `karte.json` and the preview if there was one. Kept: the newest [constant KEEP], plus the
## newest of every hour of the last [constant HOURS] hours. The folder is never part of the
## map bundle ([MapBundle] packs only the files beside `karte.json`) nor of its checksum.
## Thread-safe (files only), so [MapAutosave] writes from its background task.

const DIR := "versionen"
const KEEP := 20
const HOURS := 24
const PREVIEW := "vorschau.png"


## Version folder of the map folder [param base].
static func root(base: String) -> String:
	return base.path_join(DIR)


## Versions of [param base], newest first: {dir, time, reason, bytes, preview}.
static func list(base: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dir := root(base)
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for name: String in DirAccess.get_directories_at(dir):
		var parts := name.split("_", true, 1)
		if parts.is_empty() or not parts[0].is_valid_int():
			continue
		var sub := dir.path_join(name)
		var f := FileAccess.open(sub.path_join(MapData.FILE), FileAccess.READ)
		if f == null:
			continue
		var preview := sub.path_join(PREVIEW)
		(
			out
			. append(
				{
					"dir": sub,
					"time": int(parts[0]),
					"reason": parts[1] if parts.size() > 1 else "",
					"bytes": f.get_length(),
					"preview": preview if FileAccess.file_exists(preview) else "",
				}
			)
		)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] > b["time"])
	return out


## Writes [param text] as a new version of [param base] (preview copied from
## [param preview_src] if it exists) and drops old ones; returns the folder or "".
static func write(
	text: String, base: String, reason: String, now: int, preview_src: String = ""
) -> String:
	if text.is_empty() or base.is_empty():
		return ""
	var t := now
	while DirAccess.dir_exists_absolute(_folder(base, t, reason)):
		t += 1
	var dir := _folder(base, t, reason)
	if not MapStore.save_text(text, dir):
		return ""
	if not preview_src.is_empty() and FileAccess.file_exists(preview_src):
		DirAccess.copy_absolute(preview_src, dir.path_join(PREVIEW))
	prune(base, now)
	return dir


static func _folder(base: String, t: int, reason: String) -> String:
	return root(base).path_join("%d_%s" % [t, reason])


## Deletes the versions [method keep] doesn't keep.
static func prune(base: String, now: int) -> void:
	var all := list(base)
	var times: Array[int] = []
	for v: Dictionary in all:
		times.append(int(v["time"]))
	var kept := keep(times, now)
	for v: Dictionary in all:
		if not kept.has(int(v["time"])):
			_remove(str(v["dir"]))


## Which of [param times] (newest first) stay: the newest [constant KEEP] and the newest per
## hour of the last [constant HOURS] hours. Pure.
static func keep(times: Array[int], now: int) -> Dictionary:
	var out := {}
	var hours := {}
	for i: int in times.size():
		var t := times[i]
		var age := (now - t) / 3600
		if i < KEEP:
			out[t] = true
			hours[age] = true
			continue
		if age >= 0 and age < HOURS and not hours.has(age):
			hours[age] = true
			out[t] = true
	return out


static func _remove(dir: String) -> void:
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


## Short German line of a version: "18.12. 14:32 · Autosave · 120 KB".
static func label(v: Dictionary) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(v["time"]) + _zone())
	var when := "%02d.%02d. %02d:%02d" % [d["day"], d["month"], d["hour"], d["minute"]]
	var kb := maxi(1, roundi(float(v["bytes"]) / 1024.0))
	return "%s · %s · %d KB" % [when, reason_text(str(v["reason"])), kb]


static func reason_text(reason: String) -> String:
	var names := {
		"auto": "Autosave",
		"vor_gelaende": "vor Gelände erzeugen",
		"vor_laden": "vor Karte laden",
		"vor_wiederherstellen": "vor Wiederherstellen",
	}
	return str(names.get(reason, reason))


static func _zone() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60
