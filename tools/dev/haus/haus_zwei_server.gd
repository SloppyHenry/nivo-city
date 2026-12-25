extends "res://tools/dev/npc/nacht_server.gd"
## Server of `haus_zwei.sh`: new players start in front of a house that is only sold whole.
## As soon as Anna is there the house belongs to her.

const NOTE := "res://.tmp/nacht_zwei/haus.json"

var _house := ""


func _go() -> void:
	await super()
	var core: Object = current_scene.get("host").call("server_core")
	FileAccess.open(NOTE, FileAccess.WRITE).store_string(JSON.stringify([_house]))
	while true:
		for player: Object in core.call("records"):
			if str(player.get("name")) == "Anna":
				_give(player)
		await create_timer(0.2).timeout


func _give(player: Object) -> void:
	var life: Dictionary = player.get("leben")
	for flat: Dictionary in life.get("eigentum", []):
		if flat["adresse"] == _house:
			return
	var flat := {"adresse": _house, "stand": "leer", "preis": 1, "seit": 0, "mieter": ""}
	flat.merge({"miete": 0, "abgerechnet": 0, "bis": 0, "runde": 0})
	life["eigentum"] = [flat]
	(player.get("wallet") as Object).call("book", 20000, "test", 0.0)
	print("NACHT Server: %s gehört Anna" % _house)


## Whether the house wanted is one that brings its own rooms.
func _with_rooms() -> bool:
	return false


func _own_rooms(address: String) -> bool:
	var rules: GDScript = load("res://src/game/server/home_rules.gd")
	return not (rules.call("house_storeys", address) as Array).is_empty()


func _venue(_crowd: Object) -> Array:
	var doors: GDScript = load("res://src/world/interiors/flat_doors.gd")
	var game: GDScript = load("res://src/world/interiors/interior_game.gd")
	var cat: Object = load("res://src/world/interiors/interior_catalog.gd").call("load_file")
	for p: Object in current_scene.get_node("ServerCity").get("buildings"):
		var key := "%s/%s" % [p.get("group"), p.get("model")]
		var levels := int(doors.call("house_levels", key))
		if levels <= 0 or not cat.call("has", key):
			continue
		var wanted := OS.get_environment("HAUS")
		if not wanted.is_empty() and wanted != key:
			continue
		if _own_rooms(doors.call("address", key + "@0,0", 0, levels)) != _with_rooms():
			continue
		var xf: Transform3D = p.get("transform")
		var door: Dictionary = (cat.call("entry", key)["tueren"] as Array)[0]
		var at := xf * (door["pos"] as Vector3)
		var out := (xf.basis * (door["richtung"] as Vector3)).normalized()
		_house = doors.call("address", game.call("site_id", key, xf), 0, levels)
		var flat := Vector2(out.x, out.z)
		return [BAR, Vector2(at.x, at.z), flat, flat.orthogonal() * 0.05]
	return []
