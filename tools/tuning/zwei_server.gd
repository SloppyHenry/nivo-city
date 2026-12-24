extends SceneTree
## Dedicated server for `zwei.sh`: everyone starts at the same free spot of a street and is
## rich. Untyped: game classes load after the autoloads.

const DIR := "res://.tmp/nacht_zwei/"
const CASH := 90000


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	change_scene_to_file("res://src/game/server/dedicated_server.tscn")
	while current_scene == null or current_scene.get("host") == null:
		await process_frame
	var life: Node = current_scene.get_node("ServerCity").get("life")
	while life.call("pending_units") > 0:
		await process_frame
	var core: Object = current_scene.get("host").call("server_core")
	(core.get("homes") as Array).clear()
	var car: Node3D = (life.get("vehicles").get("vehicles") as Array)[0]
	var at := car.position + car.basis.x.normalized() * 5.0
	core.set("spawn", {"x": at.x, "z": at.z, "yaw": 0.0, "modus": 0})
	var file := FileAccess.open(DIR + "ort.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"x": at.x, "z": at.z}))
	file.close()
	var rich := {}
	while true:
		for player: Object in core.call("records"):
			if not rich.has(player.get("id")):
				rich[player.get("id")] = true
				player.get("wallet").set("cash", CASH)
		await create_timer(0.2).timeout
