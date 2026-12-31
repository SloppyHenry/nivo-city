extends "res://tools/dev/abnahme/strassenbau_hoehe_run.gd"
## Sequence for [code]wheel_editor.gd[/code].

const WHEEL := "fahrgeschaefte/mondrad"
const PLAZA := "fahrgeschaefte/mondrad_uferplatz"
const FIRST := Vector2(330, 250)
const SECOND := Vector2(330, 450)
const SCREEN := Vector2(640, 400)
## The city follows once building has paused for two seconds.
const FOLLOWS_S := 40.0

var houses: BuildHouses


func run(scene_tree: SceneTree) -> int:
	tree = scene_tree
	root = tree.root
	bm = tree.current_scene.get_node("BuildMode")
	roads = bm.get("roads")
	terrain = bm.get("terrain")
	cam = bm.get("cam")
	houses = bm.get("houses")
	while not roads.store.is_ready():
		await tree.process_frame
	await idle()
	bm.get("dock").emit_signal("tool_selected", &"house")
	await frames(5)
	await _place()
	await _turned()
	await _demolished()
	print("SH ERGEBNIS %d/%d" % [ok, total])
	return 0 if ok == total else 1


func _place() -> void:
	houses.house.key = WHEEL
	look(FIRST, 260.0)
	houses.house.motion(FIRST, true, SCREEN)
	await shot("rad_vorschau")
	check("gesetzt", houses.house.press())
	check("dreht sich im Editor", await _wheels(1))
	houses.house.motion(FIRST + Vector2(50, 20), true, SCREEN)
	check("zu nah am Rad: abgelehnt", not houses.house.press())
	await side_shot(Vector3(420, 40, 380), Vector3(330, 60, 250), "rad_steht")


func _turned() -> void:
	houses.house.key = PLAZA
	houses.house.rotate_step()
	houses.house.rotate_step()
	houses.house.motion(SECOND, true, SCREEN)
	check("Uferplatz gedreht gesetzt", houses.house.press())
	check("zwei Räder", await _wheels(2))
	var entry: Dictionary = (bm.get("map") as MapData).buildings_placed[-1]
	check("um 90 Grad", is_equal_approx(float(entry["rot"]), 90.0), str(entry))
	var turn := Rides.all()[1].global_basis.get_euler().y if Rides.all().size() > 1 else 0.0
	check("Rad steht auch so", absf(rad_to_deg(turn) - 90.0) < 0.1, str(rad_to_deg(turn)))
	await side_shot(Vector3(470, 30, 500), Vector3(330, 50, 450), "rad_uferplatz")


func _demolished() -> void:
	check("entfernt", houses.actions.remove(houses.cells.house_at(FIRST)))
	check("ein Rad weg", await _wheels(1))
	bm.call("undo")
	check("zurückgeholt", await _wheels(2))
	await side_shot(Vector3(420, 40, 380), Vector3(330, 60, 250), "rad_zurueck")
	var dir := "user://karten_e2e/riesenrad_editor"
	MapStore.save_map(bm.get("map") as MapData, dir)
	var keys := MapStore.load_map(dir).buildings_placed.map(
		func(e: Dictionary) -> String: return str(e["key"])
	)
	check("gespeichert", WHEEL in keys and PLAZA in keys, str(keys))


func _wheels(count: int) -> bool:
	var end := Time.get_ticks_msec() + int(FOLLOWS_S * 1000.0)
	while Time.get_ticks_msec() < end:
		if Rides.all().size() == count:
			return true
		await tree.process_frame
	return false
