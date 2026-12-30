extends "res://tools/dev/npc/nacht_gast.gd"
## One of the two games of `lokal_zwei.sh`: walks into the pub, notes who is there and what
## they do; Anna sits down and gets up, Ben watches her and then takes the same seat.
## Result: `.tmp/nacht_zwei/<name>.json`, pictures and "LOKAL …" lines.

const NOTES := 24

var _use: Node
var _modes: Node


func _watch(mirror: Node) -> void:
	var at: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "ort.json"))
	var door := Vector2(at["x"], at["z"])
	var out := Vector2(at["ox"], at["oz"])
	_modes = root.find_child("PlayerModeSwitch", true, false)
	_use = root.find_child("NachtNutzen", true, false)
	await _together("da")
	await _walk(door + out * 1.5)
	await create_timer(4.0).timeout
	await _walk(door - out * 2.5)
	await create_timer(3.0).timeout
	print("LOKAL %s: steht drinnen %s" % [_name, _use.get("client").get("place")])
	await _together("drin")
	var life: Node = _use.get("life")
	life.add_child(_cam)
	var mine := _modes.get("avatar") as Node3D
	var seat := []
	if _name == "Anna":
		seat = await _sit(mine)
		_store("platz", seat)
	await _together("sitzt")
	await create_timer(2.0).timeout
	seat = _load_note("platz")
	_check(_sitting(seat, "Anna"), "Anna sitzt auf Platz %s" % [seat])
	var notes := []
	for k: int in NOTES:
		notes.append([life.get("clock").call(), _people_inside(life)])
		await create_timer(0.5).timeout
	_store("leute_" + _name, notes)
	root.get_texture().get_image().save_png("%s%s_sitzt.png" % [DIR, _name])
	await _together("gesehen")
	if _name == "Anna":
		_check(_use.call("escape_close"), "Anna steht auf")
	await create_timer(1.5).timeout
	await _together("auf")
	_check((_use.get("life").get("taken") as Dictionary).is_empty(), "Platz wieder frei")
	if _name == "Ben" and not str(seat[0]).is_empty():
		var spot: Vector3 = _use.get("venues").call("venue", seat[0]).call("spot", int(seat[1]))
		await _walk(Vector2(spot.x, spot.z))
		_use.call("_ask", seat[0], int(seat[1]))
	await _together("gefragt")
	await create_timer(2.0).timeout
	_check(_sitting(seat, "Ben"), "Ben sitzt auf demselben Platz")
	await _together("ende")
	var mirror_ok: bool = mirror.get("active")
	_check(mirror_ok, "Verbindung hält")


## Takes a free stand of the ground floor, the nearest first; [house, stand].
func _sit(av: Node3D) -> Array:
	for k: int in 12:
		_use.call("_aim", av.global_position)
		if int(_use.get("_stand")) >= 0:
			break
		var free := _free_stands(av.global_position)
		if free.is_empty():
			await create_timer(1.0).timeout
			continue
		await _walk(free[k % free.size()])
	var v: Object = _use.get("_venue")
	var i: int = _use.get("_stand")
	if v == null or i < 0:
		print("LOKAL FEHLER kein freier Platz in Reichweite")
		return ["", -1]
	_use.call("_ask", v.get("id"), i)
	return [v.get("id"), i]


## Where the free stands on this floor of the house around [param at] are, nearest first.
func _free_stands(at: Vector3) -> Array:
	var out := []
	var here := Vector2(at.x, at.z)
	for v: Object in _use.get("venues").call("near", here, 1.0):
		var busy := {}
		var guests: PackedFloat32Array = _use.get("life").call("people", v)
		for k: int in range(0, guests.size(), 4):
			busy[int(guests[k])] = true
		var stands: Array = v.get("stands")
		for i: int in stands.size():
			var p: Vector3 = v.call("spot", i)
			if stands[i]["frei"] and not busy.has(i) and absf(p.y - at.y) < 1.0:
				out.append(Vector2(p.x, p.z))
	out.sort_custom(
		func(a: Vector2, b: Vector2) -> bool: return a.distance_to(here) < b.distance_to(here)
	)
	return out


func _sitting(seat: Array, who: String) -> bool:
	var taken: Dictionary = _use.get("life").get("taken")
	var stands: Dictionary = taken.get(seat[0], {})
	var id := str(stands.get(str(int(seat[1])), ""))
	var poses: Dictionary = _use.get("_poses")
	print("LOKAL %s sieht %s auf %s, Figuren %d" % [_name, who, id.left(4), poses.size()])
	return not id.is_empty() and poses.has(id)


func _people_inside(life: Node) -> Dictionary:
	var out := {}
	var figures: Dictionary = life.get("_figures")
	for key: String in figures:
		out[key] = [figures[key].get("person"), figures[key].get("clip")]
	return out


func _walk(goal: Vector2) -> void:
	var av: Node3D = _modes.get("avatar")
	av.set_physics_process(false)
	var still := 0
	for k: int in 700:
		var way := goal - Vector2(av.position.x, av.position.z)
		if way.length() < 0.1 or still > 40:
			break
		var before := av.position
		av.call("step", 1.0 / 60.0, way.normalized(), false)
		still = still + 1 if av.position.distance_to(before) < 0.005 else 0
		await physics_frame
	av.set_physics_process(true)


## Waits until both games have come this far.
func _together(label: String) -> void:
	_store("%s_%s" % [label, _name], 1)
	for k: int in 1200:
		if (
			FileAccess.file_exists(DIR + label + "_Anna")
			and FileAccess.file_exists(DIR + label + "_Ben")
		):
			return
		await create_timer(0.1).timeout
	print("LOKAL FEHLER %s wartet vergeblich: %s" % [_name, label])


func _store(label: String, what: Variant) -> void:
	var file := FileAccess.open(DIR + label, FileAccess.WRITE)
	file.store_string(JSON.stringify(what))
	file.close()


func _load_note(label: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR + label))


func _check(ok: bool, what: String) -> void:
	print("LOKAL %s %s: %s" % ["ok" if ok else "FEHLER", _name, what])
