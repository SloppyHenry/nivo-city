extends Node
## Pictures of the furniture for public rooms in a home, into `.tmp/shots/`: a loft furnished
## with it through the rules of the editor, people sitting on it, and its entries in the
## catalog of the editor.
##   godot --path . res://tools/dev/bilder/new_furniture_shot.tscn

const OUT_DIR := "res://.tmp/shots"
const KEY := "innen/wohnen/loft"
const OWNER := "lokal"
## [piece, x, z, quarter turns, used by]: chairs stand partly under their table.
const PIECES: Array = [
	["buecherregal_voll", 1.2, 6.28, 0, ""],
	["buecherregal_voll", 2.4, 6.28, 0, ""],
	["buecherregal_voll_schmal", 3.35, 6.28, 0, ""],
	["globus", 4.0, 6.2, 0, ""],
	["besprechungstisch", 2.2, 4.0, 0, ""],
	["stuhl_besucher", 1.6, 4.62, 0, "anna"],
	["stuhl_besucher", 2.7, 4.62, 0, ""],
	["stuhl_schule", 1.6, 3.38, 2, ""],
	["stuhl_schule", 2.7, 3.38, 2, "ben"],
	["topf_strelitzie", 5.0, 5.9, 0, ""],
	["schirmstaender", 0.3, 6.2, 0, ""],
	["klavier", 5.15, 3.2, 1, ""],
	["klavierhocker", 4.45, 3.2, 3, ""],
]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	get_window().size = Vector2i(1280, 720)
	_add_env()
	var cat := InteriorCatalog.load_file()
	var scene := load("res://assets/models/%s.glb" % KEY) as PackedScene
	var model := InteriorModel.from_scene(KEY, scene, cat.entry(KEY))
	var room := InteriorRoom.new()
	add_child(room)
	room.show_floor(model, model.floor_data(0, true))
	var homes: Dictionary = HomeRules.ensure({}, OWNER, KEY).get("wohnungen", {})
	for m: Dictionary in (homes["eintraege"][OWNER]["moebel"] as Array).duplicate():
		homes = _act(homes, {"art": "einlagern", "uid": m["uid"]})
	for p: Array in PIECES:
		var a := {"art": "setzen", "teil": p[0], "x": p[1], "z": p[2], "rot": p[3]}
		homes = _act(homes, a)
		if not str(p[4]).is_empty():
			var stand: Dictionary = homes["eintraege"][OWNER]
			var uid := str((stand["moebel"] as Array).back()["uid"])
			var used := HomeRules.use_piece(homes, OWNER, uid, str(p[4]), 0)
			print("%s: %s" % [p[0], used.get("wirkung", used.get("fehler"))])
			homes = used["wohnungen"]
	var stand: Dictionary = homes["eintraege"][OWNER]
	var furn := HomeFurnishing.new()
	furn.apply(room, stand)
	for uid: String in stand["belegt"]:
		_sit(furn.piece_nodes[uid] as Node3D)
	var cam := Camera3D.new()
	cam.fov = 62.0
	add_child(cam)
	cam.look_at_from_position(Vector3(-0.9, 2.3, 1.0), Vector3(2.6, 0.7, 4.8))
	cam.make_current()
	await _snap("neue_moebel_wohnung.png")
	cam.look_at_from_position(Vector3(0.3, 1.5, 5.9), Vector3(2.5, 0.65, 3.8))
	await _snap("neue_moebel_sitzen.png")
	var hud := CanvasLayer.new()
	add_child(hud)
	var editor := HomeEditor.new()
	add_child(editor)
	editor.open(room, null, hud, stand, 9000)
	for i: int in 30:
		await get_tree().process_frame
	editor.set_tool(&"moebel")
	for word: String in ["", "stuhl", "regal", "pult"]:
		var search := hud.find_child("Suche", true, false) as LineEdit
		search.text = word
		search.text_changed.emit(word)
		await _snap("neue_moebel_editor_%s.png" % (word if not word.is_empty() else "alle"))
	get_tree().quit()


func _act(homes: Dictionary, action: Dictionary) -> Dictionary:
	var res := HomeRules.apply(homes, OWNER, KEY, action, 9000)
	if not str(res.get("fehler", "")).is_empty():
		print("not placed: ", action, " ", res["fehler"])
	return res["wohnungen"] if res.get("wohnungen") is Dictionary else homes


func _sit(seat: Node3D) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = HomeUseLook.seat_point(seat)
	holder.rotation.y = HomeUseLook.seat_yaw(seat)
	var figure := Avatar.new()
	holder.add_child(figure)
	figure.apply(AvatarProfile.config({}))
	HomeUseLook.pose(figure, "sitzen", seat)


func _add_env() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.WINDOW_WARM.lerp(Color.WHITE, 0.6)
	env.environment.ambient_light_energy = 0.6
	add_child(env)


func _snap(file: String) -> void:
	for i: int in 50:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_DIR + "/" + file)
