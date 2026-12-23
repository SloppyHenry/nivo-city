class_name WorldStore
extends RefCounted
## World state of a multiplayer server under `<root>/<welt>/welt.sqlite` (rows per player,
## written by Rust `WorldStoreNative`): map, clock, market and per `spieler_id` profile, money
## and last position. An old `welt.json` is taken over once and kept as `welt.json.alt`.
## Only the server reads and writes it.

const ROOT := "user://server"
const FILE := "welt.sqlite"
## Former whole-file format, migrated on first read.
const LEGACY := "welt.json"
const LEGACY_DONE := "welt.json.alt"
## An unreadable file is renamed to this so it doesn't get overwritten.
const BROKEN := "welt.sqlite.defekt"
const VERSION := 1
## Copy of the state from before stored homes were converted to other room sizes (`masse`).
const BEFORE_REBUILD := "welt.sqlite.vor_masse_%d"
## Copy of the state from before homes moved to other houses ([HomeMove]), one per day.
const BEFORE_MOVE := "welt.sqlite.vor_umzug_%s"
const MAX_BYTES := 8 * 1024 * 1024

## Root folder; tests set their own.
static var root: String = ROOT


## File path of world [param world]; "" for an unusable name.
static func path(world: String) -> String:
	if not MapStore.is_valid_name(world):
		return ""
	return root.path_join(world).path_join(FILE)


## Everything worth saving from [param core].
static func capture(core: ServerCore) -> Dictionary:
	var players := {}
	for record: PlayerRecord in core.records():
		var entry := record.to_dict(true)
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
		"markt": core.market,
		"wohnungen": core.homes_state,
	}


## Takes a read state into [param core]; broken parts give defaults.
static func apply(core: ServerCore, data: Dictionary) -> void:
	core.restore_clock(ServerSections.clock(data.get("uhr")))
	var market: Variant = data.get("markt")
	core.market = MarketRules.sanitize(market if market is Dictionary else {})
	var homes: Variant = data.get("wohnungen")
	core.homes_state = HomeRules.sanitize(homes if homes is Dictionary else {})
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


## Writes the state in one transaction; only changed rows hit the disk. With [param wait]
## false a Rust thread writes it ([method WorldStoreNative.take_failed] reports failures).
static func write(world: String, data: Dictionary, wait: bool = true) -> bool:
	var target := path(world)
	if target.is_empty() or DirAccess.make_dir_recursive_absolute(target.get_base_dir()) != OK:
		return false
	var file := ProjectSettings.globalize_path(target)
	if not wait:
		WorldStoreNative.write_later(file, JSON.stringify(data))
		return true
	return WorldStoreNative.write(file, JSON.stringify(data))


## The world state; {} if there is none. Takes over an old `welt.json` once.
static func read(world: String) -> Dictionary:
	var target := path(world)
	if target.is_empty():
		return {}
	var raw := WorldStoreNative.read(ProjectSettings.globalize_path(target))
	if raw.is_empty() and not FileAccess.file_exists(target):
		return _migrate(world)
	var data: Variant = JSON.parse_string(raw)
	if data is Dictionary and int(str(data.get("version", 0))) == VERSION:
		_keep_before_rebuild(target, data)
		return data
	push_warning("Weltstand unlesbar, beiseitegelegt: %s" % target)
	DirAccess.rename_absolute(target, target.get_base_dir().path_join(BROKEN))
	return {}


## Loading converts homes stored for other room sizes for good, and an older game can't read
## them back: the file as it was stays next to the world, once per conversion.
static func _keep_before_rebuild(target: String, data: Dictionary) -> void:
	var size := _rebuild_to(data.get("wohnungen"))
	if size == 0:
		return
	var copy := target.get_base_dir().path_join(BEFORE_REBUILD % size)
	if FileAccess.file_exists(copy):
		return
	if DirAccess.copy_absolute(target, copy) == OK:
		print("SERVER Sicherung vor dem Umbau der Wohnungen: %s" % copy)
	else:
		push_warning("Sicherung vor dem Umbau der Wohnungen fehlgeschlagen: %s" % copy)


## Keeps the file of [param world] as it was before homes moved ([HomeMove]).
static func keep_before_move(world: String) -> void:
	var target := path(world)
	if target.is_empty() or not FileAccess.file_exists(target):
		return
	var day := Time.get_date_string_from_system()
	var copy := target.get_base_dir().path_join(BEFORE_MOVE % day)
	if FileAccess.file_exists(copy):
		return
	if DirAccess.copy_absolute(target, copy) == OK:
		print("SERVER Sicherung vor dem Umzug von Wohnungen: %s" % copy)
	else:
		push_warning("Sicherung vor dem Umzug von Wohnungen fehlgeschlagen: %s" % copy)


## Room sizes (`masse`) the stored [param homes] get on loading; 0 if nothing changes.
static func _rebuild_to(homes: Variant) -> int:
	if not homes is Dictionary:
		return 0
	var old: Variant = (homes as Dictionary).get("eintraege")
	if not old is Dictionary:
		return 0
	var fresh: Dictionary = HomeRules.sanitize(homes).get("eintraege", {})
	for key: String in fresh:
		var size := int((fresh[key] as Dictionary).get("masse", 1))
		if size > int(((old as Dictionary)[key] as Dictionary).get("masse", 1)):
			return size
	return 0


## Reads a legacy `welt.json`, stores it as SQLite and renames the file; {} if none.
static func _migrate(world: String) -> Dictionary:
	var legacy := path(world).get_base_dir().path_join(LEGACY)
	if not FileAccess.file_exists(legacy):
		return {}
	var f := FileAccess.open(legacy, FileAccess.READ)
	var json := JSON.new()
	if f == null or f.get_length() > MAX_BYTES or json.parse(f.get_as_text()) != OK:
		return {}
	f.close()
	if not json.data is Dictionary or int(str(json.data.get("version", 0))) != VERSION:
		return {}
	if write(world, json.data):
		DirAccess.rename_absolute(legacy, legacy.get_base_dir().path_join(LEGACY_DONE))
	return json.data
