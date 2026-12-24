extends SceneTree
## Dedicated server for `nehmen.sh`: everyone starts at the door of the same car of the
## traffic, which stands still until somebody has got in. Untyped, see nacht_server.gd.

const DIR := "res://.tmp/nacht_zwei/"
## Room (m) around the chosen car, so nobody reaches another one.
const ALONE := 14.0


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
	if not OS.get_environment("OHNE_NUMMER").is_empty():
		core.set("city", null)  # as before: the game does not say which car it takes
	var traffic: Node = life.get("vehicles")
	var car := _lonely(traffic.get("vehicles"))
	var at := car.position + car.basis.x.normalized() * 1.5
	core.set("spawn", {"x": at.x, "z": at.z, "yaw": 0.0, "modus": 0})
	print("NEHMEN Auto %s (%s)" % [car.name, car.get("typ")])
	var file := FileAccess.open(DIR + "ort.json", FileAccess.WRITE)
	file.store_string(
		JSON.stringify({"auto": str(car.name), "typ": str(car.get("typ")), "x": at.x, "z": at.z})
	)
	file.close()
	var before: int = (traffic.get("vehicles") as Array).size()
	while not FileAccess.file_exists(DIR + "los"):
		traffic.process_mode = Node.PROCESS_MODE_DISABLED
		await process_frame
	traffic.process_mode = Node.PROCESS_MODE_INHERIT
	while true:
		var now: int = (traffic.get("vehicles") as Array).size()
		if now != before:
			print("NEHMEN Server: %d statt %d Autos im Verkehr" % [now, before])
			before = now
		await process_frame


## A car (no bus, no bay) with nobody else near.
func _lonely(cars: Array) -> Node3D:
	for car: Node3D in cars:
		if not str(car.get("typ")).begins_with("car_"):
			continue
		var others := cars.filter(
			func(o: Node3D) -> bool:
				return o != car and o.position.distance_to(car.position) < ALONE
		)
		if others.is_empty():
			return car
	return cars[0]
