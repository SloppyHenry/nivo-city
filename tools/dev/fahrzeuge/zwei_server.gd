extends SceneTree
## Dedicated server for `zwei.sh`: new players start in front of the building with bays that
## has a fire engine; once both games are there a call comes in for it. Writes where that is
## to `.tmp/nacht_zwei/ort.json`. Untyped: game classes load after the autoloads.

const DIR := "res://.tmp/nacht_zwei/"
const FIRE := 3.0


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
	var host: Object = current_scene.get("host")
	var core: Object = host.call("server_core")
	(core.get("homes") as Array).clear()
	var traffic: Node = life.get("vehicles")
	var engine: Node3D = null
	for v: Node3D in traffic.get("vehicles"):
		if v.get("typ") == &"emg_fire_truck" and v.get("driver") != null:
			engine = v
			break
	var out := engine.basis.z.normalized()
	var side := out.cross(Vector3.UP)
	var at := engine.position + out * 15.0 - side * 9.0
	core.set("spawn", {"x": at.x, "z": at.z, "yaw": 0.0, "modus": 0})
	var where := {"x": engine.position.x, "y": engine.position.y, "z": engine.position.z}
	where.merge({"ox": out.x, "oz": out.z, "sx": side.x, "sz": side.z})
	var file := FileAccess.open(DIR + "ort.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(where))
	file.close()
	while not (_there("Anna") and _there("Ben")):
		await create_timer(0.2).timeout
	await create_timer(6.0).timeout
	host.set("_street", null)  # it would replace this call by those of the crowd
	var far := engine.position + out * 60.0 + side * 150.0
	traffic.get("sim").call(&"emergency", PackedFloat32Array([FIRE, far.x, far.z]))
	print("NACHT Server: Notruf")


func _there(who: String) -> bool:
	return FileAccess.file_exists(DIR + "da_" + who)
