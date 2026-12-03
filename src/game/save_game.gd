class_name SaveGame
extends RefCounted
## Spielstände unter `user://spielstaende/<platz>/` (stand.json + vorschau.png), getrennt von
## Karten. Ein Stand verweist nur auf die Karte (Art, Kennung, Prüfsumme der karte.json).
## Gelesen wird nur Text; jede Abweichung ergibt einen leeren Stand statt eines Absturzes.
## Die Abschnitte `profil`, `geld` und `uhr` schreibt nur der Server ([ServerSections]);
## sind sie kaputt, gelten dort Standardwerte. Stände der Version 1 werden umgewandelt.

const ROOT := "user://spielstaende"
const FILE := "stand.json"
const PREVIEW := "vorschau.png"
const VERSION := 2
## Älteste Version, die noch gelesen wird.
const FIRST_VERSION := 1
const MAX_BYTES := 64 * 1024
const SLOT_COUNT := 5
const QUICK := "schnell"
const AUTO := "auto"
const KIND_NEONTAL := "neontal"
const KIND_USER := "user"
const LIMIT := 1.0e6

enum MapCheck { SAME, CHANGED, MISSING }

## Wurzelordner; Tests setzen einen eigenen.
static var root: String = ROOT


## Alle Plätze in Anzeigereihenfolge: Schnellspeicher, Autosave, Platz 1 bis 5.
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


## Prüfsumme der Kartendatei in [param map_dir]; "" wenn es sie nicht gibt.
static func map_checksum(map_dir: String) -> String:
	var path := map_dir.path_join(MapData.FILE)
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""


## Kartenordner zur Angabe `karte` im Stand; "" wenn die Karte fehlt.
static func map_dir(karte: Dictionary) -> String:
	if str(karte.get("art", "")) == KIND_USER:
		var dir := MapLibrary.user_dir(str(karte.get("id", "")))
		return (
			dir
			if not dir.is_empty() and FileAccess.file_exists(dir.path_join(MapData.FILE))
			else ""
		)
	return MapSource.NEONTAL_DIR


## `karte` für die gerade aktive Kartenquelle ([param active_dir] wie [member MapSource.active_dir]).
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


## Zustand der Karte seit dem Speichern.
static func map_state(data: Dictionary) -> int:
	var karte: Dictionary = data.get("karte", {})
	var dir := map_dir(karte)
	if dir.is_empty():
		return MapCheck.MISSING
	var sum := map_checksum(dir)
	if sum.is_empty():
		return MapCheck.MISSING
	return MapCheck.SAME if sum == str(karte.get("pruefsumme", "")) else MapCheck.CHANGED


## Schreibt [param data] samt optionalem Vorschaubild; atomar über eine Temp-Datei.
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


## Liest und bereinigt einen Stand; {} bei fehlender oder beschädigter Datei.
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


## Prüft Typen und Wertebereiche; liefert {} bei jedem Mangel.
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
	return out


## Geprüfte Kartenangabe mit gekürzten Texten.
static func _bounded_map(karte: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["art", "id", "name", "pruefsumme"]:
		out[key] = str(karte[key]).left(80)
	return out


## Server-Abschnitte eines Stands der Version 1: Name „Gast“, Figur aus dem festen Seed,
## Startgeld; die Uhr übernimmt die alte Spielzeit.
static func _from_v1(old: Dictionary) -> Dictionary:
	var out := ServerSections.defaults()
	out["uhr"] = {"sekunden": old.get("spielzeit")}
	return out


static func _num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) < LIMIT


## Übersicht aller Plätze für Menüs: {slot, label, leer, ok, daten, vorschau}.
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


## Uhrzeit (Stunden) aus der Spielzeit: Beginn 21 Uhr, eine Spielstunde je Minute.
static func clock_hours(play_seconds: float) -> float:
	return fposmod(21.0 + play_seconds / 60.0, 24.0)


## „21:30“ aus Stunden.
static func clock_text(hours: float) -> String:
	var h := int(hours)
	return "%02d:%02d" % [h, int((hours - float(h)) * 60.0)]


## „1 h 05 min“ aus Sekunden.
static func duration_text(seconds: float) -> String:
	var m := int(seconds / 60.0)
	return "%d h %02d min" % [m / 60, m % 60]
