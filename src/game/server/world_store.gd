class_name WorldStore
extends RefCounted
## Weltstand eines Mehrspieler-Servers unter `<root>/<welt>/welt.json`: Karte, Uhr und je
## `spieler_id` Profil, Geld und letzte Lage. Nur der Server liest und schreibt ihn.

const ROOT := "user://server"
const FILE := "welt.json"
## So heißt eine unlesbare Datei, damit sie nicht überschrieben wird.
const BROKEN := "welt.json.defekt"
const VERSION := 1
const MAX_BYTES := 8 * 1024 * 1024

## Wurzelordner; Tests setzen einen eigenen.
static var root: String = ROOT


## Dateipfad der Welt [param world]; "" bei unbrauchbarem Namen.
static func path(world: String) -> String:
	if not MapStore.is_valid_name(world):
		return ""
	return root.path_join(world).path_join(FILE)


## Alles Speicherwürdige aus [param core].
static func capture(core: ServerCore) -> Dictionary:
	var players := {}
	for record: PlayerRecord in core.records():
		var entry := record.to_dict()
		if record.has_spot:
			entry["lage"] = record.spot_dict()
		if not record.token_hash.is_empty():
			entry["token"] = record.token_hash
		players[record.id] = entry
	return {
		"version": VERSION,
		"karte": core.map_info,
		"uhr": core.clock.to_dict(),
		"spieler": players,
	}


## Übernimmt einen gelesenen Stand in [param core]; kaputte Teile ergeben Standardwerte.
static func apply(core: ServerCore, data: Dictionary) -> void:
	core.restore_clock(ServerSections.clock(data.get("uhr")))
	var players: Variant = data.get("spieler")
	if not players is Dictionary:
		return
	for id: Variant in players:
		var entry: Variant = players[id]
		if not id is String or not entry is Dictionary:
			continue
		if (id as String).is_empty() or (id as String).length() > ServerCore.MAX_ID_LENGTH:
			continue
		var record := core.ensure(id)
		record.restore(ServerSections.sanitize(entry))
		record.restore_spot(ServerSections.spot((entry as Dictionary).get("lage")))
		var hash: Variant = (entry as Dictionary).get("token")
		if PlayerToken.is_digest(hash):
			record.token_hash = hash


## Schreibt den Stand atomar über eine Temp-Datei.
static func write(world: String, data: Dictionary) -> bool:
	var target := path(world)
	if target.is_empty() or DirAccess.make_dir_recursive_absolute(target.get_base_dir()) != OK:
		return false
	var tmp := target + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var stored := f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return stored and DirAccess.rename_absolute(tmp, target) == OK


## Der Stand der Welt; {} wenn es keinen gibt. Eine unlesbare Datei wird beiseitegelegt.
static func read(world: String) -> Dictionary:
	var target := path(world)
	if target.is_empty() or not FileAccess.file_exists(target):
		return {}
	var f := FileAccess.open(target, FileAccess.READ)
	var json := JSON.new()
	if f != null and f.get_length() <= MAX_BYTES and json.parse(f.get_as_text()) == OK:
		if json.data is Dictionary and int(str(json.data.get("version", 0))) == VERSION:
			return json.data
	push_warning("Weltstand unlesbar, beiseitegelegt: %s" % target)
	DirAccess.rename_absolute(target, target.get_base_dir().path_join(BROKEN))
	return {}
