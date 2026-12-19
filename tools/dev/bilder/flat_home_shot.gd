extends Node
## Screenshots of a bought apartment furnished in the game into `.tmp/shots/`: the generated
## flat with pieces placed through the Rust rules (room frame of [FlatHome]), and the
## furnishing editor opened inside it.

const OUT_DIR := "res://.tmp/shots"
const ADDRESS := "altstadt/haus_a@10,20#2.1"
const PLAN_MIN := Vector2(9.0, 10.2)
const PIECES: Array = [
	{"art": "setzen", "teil": "sofa_3sitzer_grau", "x": 0.0, "z": 1.2, "rot": 2},
	{"art": "setzen", "teil": "stehlampe_bogen", "x": 1.4, "z": 1.4, "rot": 0},
	{"art": "setzen", "teil": "pflanze_monstera", "x": -1.4, "z": 1.5, "rot": 0},
	{"art": "setzen", "teil": "esstisch_rund", "x": 0.0, "z": -0.6, "rot": 0},
]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	get_window().size = Vector2i(1280, 720)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.AMBIENT
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var key := "wohnung:" + ADDRESS
	var model := InteriorFlatModel.for_flat(key, InteriorFlatModel.entry_for(ADDRESS, PLAN_MIN))
	var room := InteriorRoom.new()
	add_child(room)
	room.show_floor(model, model.floor_data(0, true))
	var typ := FlatHome.model_of(ADDRESS, PLAN_MIN)
	var homes: Dictionary = HomeRules.ensure({}, "lokal|" + ADDRESS, typ).get("wohnungen", {})
	for a: Dictionary in PIECES:
		var res := HomeRules.apply(homes, "lokal|" + ADDRESS, typ, a, 99999)
		print("%s: %s" % [a["teil"], res.get("fehler", "")])
		if str(res.get("fehler", "")).is_empty():
			homes = res["wohnungen"]
	var stand: Dictionary = homes["eintraege"]["lokal|" + ADDRESS]
	var size: Vector3 = model.plan.get("size", Vector3(6, 3, 6))
	var frame := Node3D.new()
	frame.position = Vector3(size.x * 0.5, FlatHome.RAISE, size.z * 0.5)
	room.add_child(frame)
	var furn := HomeFurnishing.new()
	furn.apply(room, stand, frame)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(size.x * 0.5, 6.5, -1.5)
	cam.look_at(Vector3(size.x * 0.5, 0.0, size.z * 0.55), Vector3.UP)
	cam.make_current()
	room.set_ceiling_visible(false)
	await _snap("wohnung_gekauft.png")
	var fh := FlatHome.new()
	fh.editor = HomeEditor.new()
	add_child(fh)
	fh._frame = frame
	fh.pets_source = func() -> Array:
		return [
			{"id": "t1", "art": "hund", "name": "Bello", "fell": 0, "ort": "daheim"},
			{"id": "t2", "art": "katze", "name": "Mimi", "fell": 0, "ort": "daheim"}
		]
	fh._show_pets(stand)
	cam.position = Vector3(size.x * 0.5, 9.0, size.z * 0.5 + 0.5)
	cam.look_at(Vector3(size.x * 0.5, 0.0, size.z * 0.5), Vector3.BACK)
	await _snap("wohnung_haustier.png")
	cam.position = Vector3(size.x * 0.5, 6.5, -1.5)
	cam.look_at(Vector3(size.x * 0.5, 0.0, size.z * 0.55), Vector3.UP)
	var hud := CanvasLayer.new()
	add_child(hud)
	var editor := HomeEditor.new()
	add_child(editor)
	var inner := Vector2(size.x - 2.0 * FlatHome.WALL, size.z - 2.0 * FlatHome.WALL)
	editor.set_meta(&"rahmen", {"frame": frame, "size": inner, "hoehe": size.y})
	editor.open(room, null, hud, stand, 5000)
	editor.remove_meta(&"rahmen")
	await _snap("wohnung_gekauft_editor.png")
	get_tree().quit()


func _snap(file_name: String) -> void:
	for _i: int in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_DIR.path_join(file_name))
	print("Saved: %s" % OUT_DIR.path_join(file_name))
