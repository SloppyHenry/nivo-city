class_name MapBundle
extends RefCounted
## Map as a single file (`*.npkarte`) for uploading in the server admin:
## JSON `{format, version, name, dateien: {datei: base64}}` with `karte.json` and the
## image files from [constant MapData.EXTRA_FILES]. Data only, never code.

const FORMAT := "nivo-city-karte"
const VERSION := 1
const EXTENSION := "npkarte"
const EXPORT_DIR := "user://export"
const MAX_BYTES := 16 * 1024 * 1024


## Bundle of the map in folder [param dir] under the name [param id]; {} without a map.
static func pack(dir: String, id: String) -> Dictionary:
	var files := {}
	var total := 0
	for file: String in [MapData.FILE] + MapData.EXTRA_FILES:
		var raw := FileAccess.get_file_as_bytes(dir.path_join(file))
		if raw.is_empty():
			continue
		total += raw.size()
		files[file] = Marshalls.raw_to_base64(raw)
	if not files.has(MapData.FILE) or total > MAX_BYTES or not MapStore.is_valid_name(id):
		return {}
	return {"format": FORMAT, "version": VERSION, "name": id, "dateien": files}


## Writes the bundle to `user://export/<id>.npkarte`; returns the path or "".
static func export(dir: String, id: String) -> String:
	var bundle := pack(dir, id)
	if bundle.is_empty():
		return ""
	DirAccess.make_dir_recursive_absolute(EXPORT_DIR)
	var path := EXPORT_DIR.path_join("%s.%s" % [id, EXTENSION])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null or not f.store_string(JSON.stringify(bundle)):
		return ""
	return path


## Files of a bundle {file: bytes}; {} if it isn't one or contains foreign content.
static func unpack(bundle: Dictionary) -> Dictionary:
	if bundle.get("format") != FORMAT or int(bundle.get("version", 0)) != VERSION:
		return {}
	var raw: Variant = bundle.get("dateien")
	if not raw is Dictionary or not (raw as Dictionary).has(MapData.FILE):
		return {}
	var out := {}
	for file: Variant in raw:
		if not file is String or not str(file) in [MapData.FILE] + MapData.EXTRA_FILES:
			return {}
		out[file] = Marshalls.base64_to_raw(str(raw[file]))
	return out
