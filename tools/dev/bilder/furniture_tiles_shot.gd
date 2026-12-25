extends Node
## Pictures of furniture with cloth and wood tiles, into `.tmp/shots/`: in a home as sold and
## recoloured, the same pieces from the furniture list of a house, and the colours in the editor.
##   godot --path . res://tools/dev/bilder/furniture_tiles_shot.tscn

const OUT_DIR := "res://.tmp/shots"
const KEY := "innen/wohnen/loft"
const OWNER := "lokal"
## [piece, x, z, quarter turns, colour].
const PIECES: Array = [
	["sofa_3sitzer_grau", 1.4, 5.7, 0, "standard"],
	["schreibtisch_holz", 3.6, 5.9, 0, "standard"],
	["sofa_3sitzer_grau", 1.4, 3.4, 0, "#b8583e|#ffe14a"],
	["schreibtisch_holz", 3.6, 3.4, 0, "#f8f6f2|#22e7ff"],
]

## More rooms: three pieces side by side, seen from the front.
const ROOMS: Array = [
	["fernseher_wand_luxus", "sofa_l_gruen", "buecherregal_voll"],
	["schreibtisch_pc_komplett_buero", "pc_monitor_crt_schrott", "wand_pinnwand"],
	["arcade_automat_wohnung", "spielautomat_1", "spielautomat_3"],
	["bett_doppel", "nachttisch_schubladen", "kommode_4_schubladen"],
]

var _cam := Camera3D.new()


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
		var a := {"art": "setzen", "teil": p[0], "x": p[1], "z": p[2], "rot": p[3], "farbe": p[4]}
		homes = _act(homes, a)
	var stand: Dictionary = homes["eintraege"][OWNER]
	var furn := HomeFurnishing.new()
	furn.apply(room, stand)
	_cam.fov = 62.0
	add_child(_cam)
	_cam.make_current()
	await _views("wohnung")
	var holder := HomeFurnishing.holder_of(room)
	holder.visible = false
	var listed := _listed(stand["moebel"], holder)
	await _views("haus")
	listed.free()
	holder.visible = true
	holder.visible = false
	for i: int in ROOMS.size():
		await _row(ROOMS[i], room, "kacheln_reihe_%d.png" % i)
	holder.visible = true
	await _editor(room, homes, furn)
	get_tree().quit()


func _views(place: String) -> void:
	_cam.look_at_from_position(Vector3(5.5, 2.3, 4.9), Vector3(2.7, 0.3, 3.9))
	await _snap("kacheln_%s_raum.png" % place)
	_cam.look_at_from_position(Vector3(1.9, 1.2, 4.35), Vector3(1.3, 0.45, 5.7))
	await _snap("kacheln_%s_sofa.png" % place)
	_cam.look_at_from_position(Vector3(3.0, 1.3, 4.7), Vector3(3.6, 0.5, 5.9))
	await _snap("kacheln_%s_tisch.png" % place)


func _row(pieces: Array, room: Node3D, file: String) -> void:
	var row := Node3D.new()
	room.add_child(row)
	row.position = Vector3(0.7, 0.0, 5.6)
	var x := 0.0
	for i: int in pieces.size():
		var node := HomeFurnishing.instantiate_piece(str(pieces[i]))
		var box := HomeUseLook._box(node)
		x += box.size.x * 0.5
		var lift := 1.1 if str(pieces[i]).contains("wand") else 0.0
		node.position = Vector3(x - box.get_center().x, lift, 0.4 - box.end.z)
		if str(pieces[i]).contains("monitor"):
			node.position.y = 0.7
		x += box.size.x * 0.5 + 0.25
		row.add_child(node)
	var mid := row.position + Vector3(x * 0.5, 0.85, 0.0)
	_cam.look_at_from_position(mid + Vector3(-0.9, 0.55, -2.9), mid)
	await _snap(file)
	row.free()


## The same pieces the way houses draw them.
func _listed(pieces: Array, beside: Node3D) -> Node3D:
	var node := Node3D.new()
	beside.get_parent().add_child(node)
	for d: Dictionary in pieces:
		var piece := load(InteriorPiece.path(str(d["teil"]))) as InteriorPiece
		var spot := Node3D.new()
		spot.position = Vector3(float(d["x"]), float(d["y"]), float(d["z"]))
		spot.rotation.y = int(d.get("rot", 0)) * PI * 0.5
		node.add_child(spot)
		_mesh(spot, piece.near, InteriorPiece.material())
		for i: int in piece.extras.size():
			_mesh(spot, piece.extras[i], piece.extra_material(i, ""))
	return node


func _mesh(parent: Node3D, mesh: Mesh, look: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = look
	parent.add_child(mi)


func _editor(room: InteriorRoom, homes: Dictionary, furn: HomeFurnishing) -> void:
	var stand: Dictionary = homes["eintraege"][OWNER]
	var hud := CanvasLayer.new()
	add_child(hud)
	var editor := HomeEditor.new()
	add_child(editor)
	editor.open(room, null, hud, stand, 9000)
	editor.action_requested.connect(
		func(action: Dictionary) -> void:
			var now: Dictionary = _act(homes, action)["eintraege"][OWNER]
			furn.apply(room, now)
			editor.update_state(now, 9000)
	)
	for i: int in 30:
		await get_tree().process_frame
	editor.set_tool(&"select")
	editor.ctx.select_one(str((stand["moebel"] as Array)[0]["uid"]))
	await _snap("kacheln_editor_auswahl.png")
	var row := hud.find_child("Farben", true, false)
	(row.find_children("*", "Button", true, false)[0] as Button).pressed.emit()
	await _snap("kacheln_editor_umgefaerbt.png")
	print("KACHELN recoloured: ", editor.ctx.pieces()[0].get("farbe"))
	editor.set_tool(&"moebel")
	var search := hud.find_child("Suche", true, false) as LineEdit
	search.text = "schreibtisch"
	search.text_changed.emit(search.text)
	await _snap("kacheln_editor_katalog.png")


func _act(homes: Dictionary, action: Dictionary) -> Dictionary:
	var res := HomeRules.apply(homes, OWNER, KEY, action, 9000)
	if not str(res.get("fehler", "")).is_empty():
		print("not placed: ", action, " ", res["fehler"])
	return res["wohnungen"] if res.get("wohnungen") is Dictionary else homes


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
