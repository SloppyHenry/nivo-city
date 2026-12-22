extends SceneTree
## Dedicated server for `nacht_zwei.sh`: the normal server at half past eleven at night, new
## players start in front of the club (or else the bar) with the most people around. Writes
## where that is to `.tmp/nacht_zwei/ort.json`. Untyped: game classes load after the autoloads.

const BAR := 2
const PUB_DOOR := 16
const CLUB := 17
const HOURS := 23.5
const OUT := "res://.tmp/nacht_zwei/ort.json"


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	change_scene_to_file("res://src/game/server/dedicated_server.tscn")
	while current_scene == null or current_scene.get("host") == null:
		await process_frame
	var city: Node = current_scene.get_node("ServerCity")
	while (city.get("life") as Node).call("pending_units") > 0:
		await process_frame
	var core: Object = current_scene.get("host").call("server_core")
	core.get("clock").set("seconds", (HOURS - 21.0) * 60.0)
	var w: Dictionary = (core.get("clock").get("weather") as Dictionary).duplicate(true)
	w["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}
	core.get("clock").set("weather", w)
	(core.get("homes") as Array).clear()
	var at := _venue(city.get("life").get("citizens").get("crowd"))
	var start: Vector2 = at[1] + at[2] * 3.0 + at[3] * 9.0
	core.set("spawn", {"x": start.x, "z": start.y, "yaw": 0.0, "modus": 0})
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(
		JSON.stringify(
			{"x": at[1].x, "z": at[1].y, "ox": at[2].x, "oz": at[2].y, "sx": at[3].x, "sz": at[3].y}
		)
	)
	file.close()
	print("NACHT Server: Lokal Art %d bei %s" % [at[0], at[1]])


## [kind, door, direction out of it, direction along the facade] of the venue whose
## sidewalks draw most people.
func _venue(crowd: Object) -> Array:
	var spots: PackedFloat32Array = crowd.call("place_spots")
	var best := []
	var most := -1
	for k: int in range(0, spots.size() - 8, 3):
		var kind := int(spots[k])
		if not kind in [BAR, CLUB] or int(spots[k + 6]) != PUB_DOOR:
			continue
		var door := Vector2(spots[k + 1], spots[k + 2])
		var a := Vector2(spots[k + 4], spots[k + 5])
		var along := (Vector2(spots[k + 7], spots[k + 8]) - a).normalized()
		var out := a - door
		out = (out - along * out.dot(along)).normalized()
		var n: int = (
			(crowd.call("budget", door, 60.0) as Vector2i).x + (1000 if kind == CLUB else 0)
		)
		if n > most:
			most = n
			best = [kind, door, out, along]
	return best
