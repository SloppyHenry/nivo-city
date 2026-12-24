extends "res://tools/dev/npc/nacht_gast.gd"
## One of the two games of `zwei.sh`: notes type, colour, length and place of the cars around
## the building with bays and how far its gates are open while the fire engine leaves; then
## Anna drives off in a car and leaves it standing, and Ben takes pictures of it.

const SECONDS := 24.0


func _watch(mirror: Node) -> void:
	var at: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "ort.json"))
	var home := Vector3(at["x"], at["y"], at["z"])
	var out := Vector3(at["ox"], 0.0, at["oz"])
	var side := Vector3(at["sx"], 0.0, at["sz"])
	var life: Node = mirror.get("life")
	var traffic: Node = life.get("vehicles")
	life.add_child(_cam)
	await create_timer(12.0).timeout
	_cam.look_at_from_position(
		home + out * 15.0 - side * 10.0 + Vector3.UP * 3.6, home + out * 3.0 + Vector3.UP * 1.4
	)
	_cam.make_current()
	_mark("da_" + _name, 1)
	while not (FileAccess.file_exists(DIR + "da_Anna") and FileAccess.file_exists(DIR + "da_Ben")):
		await create_timer(0.1).timeout
	var notes := []
	var shot := -1
	var until := Time.get_unix_time_from_system() + SECONDS
	while Time.get_unix_time_from_system() < until:
		var now := Time.get_unix_time_from_system()
		notes.append([now, _cars(traffic, home), _gates(traffic)])
		if int(now) / 3 != shot:
			shot = int(now) / 3
			root.get_texture().get_image().save_png("%s%s_%d.png" % [DIR, _name, shot])
		var next := floorf(now * 2.0 + 1.0) / 2.0
		while Time.get_unix_time_from_system() < next:
			await process_frame
	_mark(_name + ".json", notes)
	await _ride(traffic)


## Anna takes over the nearest car of the traffic (a far one would be corrected by the
## server) and Ben looks at her.
func _ride(traffic: Node) -> void:
	if _name == "Anna":
		await _drive_off(traffic)
		return
	while not FileAccess.file_exists(DIR + "faehrt"):
		await create_timer(0.1).timeout
	await create_timer(3.0).timeout
	for p: Node3D in root.find_children("*", "Node3D", true, false):
		var script: Script = p.get_script()
		if script == null or script.get_global_name() != &"RemotePlayer" or not p.visible:
			continue
		var car: Node3D = p.get("car")
		var size := _length(car) if car != null else 0.0
		var look := [p.get("mode"), p.get("taken"), size]
		print("NACHT Ben sieht Modus %d, fährt %s, %.1f m lang" % look)
		_cam.look_at_from_position(p.position + Vector3(5.0, 3.5, 7.0), p.position + Vector3.UP)
		await create_timer(1.0).timeout
		root.get_texture().get_image().save_png(DIR + "Ben_sieht.png")
	await _look_at_standing()


## Ben looks at the car Anna got out of.
func _look_at_standing() -> void:
	while not FileAccess.file_exists(DIR + "steht"):
		await create_timer(0.1).timeout
	await create_timer(2.0).timeout
	var cars := root.find_child("RemoteParkedCars", true, false)
	for car: Node3D in cars.get_children():
		print("NACHT Ben sieht stehen: %s, %.1f m lang" % [car.get_meta(&"look"), _length(car)])
		if (car.get_meta(&"look") as Dictionary).is_empty():
			continue
		_cam.look_at_from_position(car.position + Vector3(5.0, 3.5, 7.0), car.position + Vector3.UP)
		await create_timer(1.0).timeout
		root.get_texture().get_image().save_png(DIR + "Ben_sieht_stehen.png")


func _drive_off(traffic: Node) -> void:
	var drive := root.find_child("DriveController", true, false)
	var me: Vector3 = root.find_child("PlayerModeSwitch", true, false).get("avatar").position
	var best: Node3D = null
	for v: Node3D in traffic.get("vehicles"):
		if best == null or v.position.distance_to(me) < best.position.distance_to(me):
			best = v
	var far := best.position.distance_to(me)
	var size: float = 2.0 * best.call("half_length")
	print("NACHT Anna fährt %s, %.1f m lang, war %.0f m weg" % [best.get("typ"), size, far])
	var at := Vector2(best.position.x, best.position.z)
	var yaw := best.rotation.y
	drive.call("start", best)
	var taken: Vector3 = drive.get("car").position
	print(
		(
			"NACHT Anna: Auto nach dem Einsteigen %.0f m versetzt"
			% Vector2(taken.x, taken.z).distance_to(at)
		)
	)
	# A guest's car drivers do not know where the shown cars are.
	drive.get("car").call("place", at, yaw)
	await create_timer(3.0).timeout
	if drive.get("car") == null:
		print("NACHT FEHLER Anna: Server hat sie aus dem Auto geholt")
	else:
		var car: Node3D = drive.get("car")
		_cam.look_at_from_position(car.position + Vector3(5.0, 3.5, 7.0), car.position + Vector3.UP)
		_cam.make_current()
		await create_timer(1.0).timeout
		root.get_texture().get_image().save_png(DIR + "Anna_faehrt.png")
	_mark("faehrt", 1)
	await create_timer(8.0).timeout
	root.find_child("PlayerModeSwitch", true, false).call("leave_car")
	await create_timer(1.0).timeout
	_mark("steht", 1)
	await create_timer(8.0).timeout


func _length(car: Node3D) -> float:
	var box := AABB()
	for mi: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and mi.mesh != null:
			var here := car.global_transform.affine_inverse() * mi.global_transform
			box = box.merge(here * mi.mesh.get_aabb())
	return box.size.z


func _cars(traffic: Node, home: Vector3) -> Dictionary:
	var out := {}
	for v: Node3D in traffic.get("vehicles"):
		if v.visible and v.position.distance_to(home) < 120.0:
			var look := [
				str(v.get("typ")), (v.get("color") as Color).to_html(), v.call("half_length")
			]
			out[str(v.name)] = [v.position.x, v.position.z] + look
	return out


func _gates(traffic: Node) -> Array:
	var gates := traffic.get_node_or_null("StationGates")
	return Array(gates.call("shares")) if gates != null else []


func _mark(label: String, what: Variant) -> void:
	var file := FileAccess.open(DIR + label, FileAccess.WRITE)
	file.store_string(JSON.stringify(what))
	file.close()
