extends Node
## Pictures of the furniture homes share with shops, clubs and cinemas
## (`tools/dev/furniture_shared.json`), into `.tmp/shots/`: all of it set up by the rules of the
## editor in as many penthouses as needed, a lounge with hanging lamps and people on the seats,
## and the editor with a lamp in hand. Prints what found no place.
##   godot --path . res://tools/dev/bilder/shared_furniture_shot.tscn

const OUT_DIR := "res://.tmp/shots"
const LIST := "res://tools/dev/furniture_shared.json"
const KEY := "innen/wohnen/penthouse"
const OWNER := "lokal"
const CASH := 900000
const GAP := 0.45
## [piece, x, z, quarter turns, used by].
const LOUNGE: Array = [
	["nacht_sitznische_gruen", -5.5, 3.3, 0, "anna"],
	["nacht_sitznische_leder", -3.7, 3.3, 0, ""],
	["pendelleuchte_kegel_rot", -5.5, 3.3, 0, ""],
	["pendelleuchte_kegel_senf", -3.7, 3.3, 0, ""],
	["luxussitz_paar", -1.2, 3.2, 0, "ben"],
	["kinositz_reihe_3", 1.4, 3.4, 0, "cem"],
	["paerchensitz", 3.4, 3.4, 0, "dana"],
	["nacht_liegestuhl_petrol", 4.9, 3.2, 0, "emil"],
	["nacht_biergarnitur", -4.9, 0.4, 0, "fee"],
	["pendelleuchte_wagenrad", -4.9, 0.4, 0, ""],
	["nacht_tisch_75", -1.6, 0.4, 0, ""],
	["pendelleuchte_lampion", -1.6, 0.4, 0, ""],
	["palettensofa", 1.0, 0.6, 0, "gabi"],
	["friseurstuhl", 2.9, 0.6, 0, "hugo"],
	["nacht_musikbox", 4.4, 0.6, 0, ""],
	["nacht_laterne_orange_35", 3.6, 0.6, 0, ""],
]

var _room: InteriorRoom
var _furn := HomeFurnishing.new()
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
	_room = InteriorRoom.new()
	add_child(_room)
	_room.show_floor(model, model.floor_data(0, true))
	_cam.fov = 62.0
	add_child(_cam)
	_cam.make_current()
	await _all_pieces()
	await _lounge()
	get_tree().quit()


## Every piece once, in rows; wall pieces side by side on the walls.
func _all_pieces() -> void:
	var rest: Array = (JSON.parse_string(FileAccess.get_file_as_string(LIST)) as Dictionary).keys()
	var count := rest.size()
	var defs := {}
	for d: Dictionary in HomeRules.catalog()["moebel"]:
		defs[str(d["id"])] = d
	rest.sort_custom(
		func(a: String, b: String) -> bool: return float(defs[a]["hoehe"]) > float(defs[b]["hoehe"])
	)
	var home := 0
	while not rest.is_empty() and home < 8:
		home += 1
		var homes := _empty()
		var left: Array = []
		var spot := {"boden": Vector2(-6.2, 8.6), "decke": Vector2(-6.2, 5.8), "wand": -8.7}
		for id: String in rest:
			var res := _try(homes, defs[id], spot)
			if res.is_empty():
				left.append(id)
			else:
				homes = res
		if left.size() == rest.size():
			break
		rest = left
		_furn.apply(_room, homes["eintraege"][OWNER])
		_room.set_ceiling_visible(true)
		for view: Array in [[Vector3(0, 2.4, 0.5), 9.0], [Vector3(0, 2.4, 1.5), -9.0]]:
			_cam.look_at_from_position(view[0], Vector3(0.0, 1.6, float(view[1])))
			await _snap("fundus_%d%s.png" % [home, "a" if float(view[1]) > 0.0 else "b"])
		_cam.look_at_from_position(Vector3(-5.9, 2.4, -7.5), Vector3(1.0, 1.4, 2.0))
		await _snap("fundus_%dc.png" % home)
	print("FUNDUS %d Teile, ohne Platz: %s" % [count, rest])


## Next free spot of the layer in rows from the back; {} when the home is full.
func _try(homes: Dictionary, def: Dictionary, spot: Dictionary) -> Dictionary:
	var kind := str(def["montage"])
	var id := str(def["id"])
	if kind == "wand":
		while float(spot["wand"]) < 8.7:
			var a := {"art": "setzen", "teil": id, "x": 6.4, "z": spot["wand"], "ort": "auto"}
			var res := HomeRules.apply(homes, OWNER, KEY, a, CASH)
			spot["wand"] = float(spot["wand"]) + 0.25
			if str(res.get("fehler", "")).is_empty():
				return res["wohnungen"]
		return {}
	var at: Vector2 = spot["decke" if kind == "decke" else "boden"]
	while at.y > -8.0:
		var a := {"art": "setzen", "teil": id, "rot": 0}
		a["x"] = at.x + float(def["breite"]) * 0.5
		a["z"] = at.y - float(def["tiefe"]) * 0.5
		var res := HomeRules.apply(homes, OWNER, KEY, a, CASH)
		if str(res.get("fehler", "")).is_empty():
			spot["decke" if kind == "decke" else "boden"] = (
				at + Vector2(float(def["breite"]) + GAP, 0)
			)
			return res["wohnungen"]
		at.x += 0.25
		if at.x > 6.0:
			at = Vector2(-6.2, at.y - 2.0)
	return {}


func _lounge() -> void:
	var homes := _empty()
	for p: Array in LOUNGE:
		var a := {"art": "setzen", "teil": p[0], "x": p[1], "z": p[2], "rot": p[3]}
		var res := HomeRules.apply(homes, OWNER, KEY, a, CASH)
		if not str(res.get("fehler", "")).is_empty():
			print("FUNDUS nicht gesetzt: ", p[0], " ", res["fehler"])
			continue
		homes = res["wohnungen"]
		var uid := str((homes["eintraege"][OWNER]["moebel"] as Array).back()["uid"])
		if not str(p[4]).is_empty():
			homes = _use(homes, uid, str(p[0]), str(p[4]))
		elif HomeCeiling.is_hung(str(p[0])):
			homes = _use(homes, uid, str(p[0]), OWNER)
	var stand: Dictionary = homes["eintraege"][OWNER]
	_furn.apply(_room, stand)
	for m: Dictionary in stand["moebel"]:
		if str(m["uid"]) in (stand["an"] as Array):
			HomeUseLook.show(_furn.piece_nodes[m["uid"]] as Node3D, "lampe", true)
	for uid: String in stand["belegt"]:
		_sit(_furn.piece_nodes[uid] as Node3D)
	_cam.look_at_from_position(Vector3(-3.4, 2.0, -4.4), Vector3(-3.6, 1.7, 3.0))
	await _snap("fundus_lounge_links.png")
	_cam.look_at_from_position(Vector3(2.0, 1.9, -3.6), Vector3(2.0, 1.1, 3.0))
	await _snap("fundus_lounge_rechts.png")
	_cam.look_at_from_position(Vector3(-4.6, 1.8, 1.0), Vector3(-4.6, 1.5, 4.0))
	await _snap("fundus_nische.png")
	_cam.look_at_from_position(Vector3(3.5, 1.4, 1.6), Vector3(4.6, 0.7, 3.4))
	await _snap("fundus_liegestuhl.png")
	await _editor(stand)


## A lamp in hand over the floor, then a hanging one picked by a click on it.
func _editor(stand: Dictionary) -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var editor := HomeEditor.new()
	add_child(editor)
	editor.open(_room, null, hud, stand, CASH)
	await _frames(40)
	editor.set_tool(&"licht")
	editor.tool.choose("pendelleuchte_sputnik")
	var ctx := editor.ctx
	var low := ctx.cam.unproject_position(ctx.frame.to_global(Vector3(0.5, 0.05, 1.0)))
	editor.tool.motion(low)
	await _snap("fundus_editor_lampe.png")
	print("FUNDUS Vorschau: ", editor.tool.valid(), " ", editor.tool.reason())
	editor.set_tool(&"select")
	for m: Dictionary in stand["moebel"]:
		if str(m["teil"]) != "pendelleuchte_wagenrad":
			continue
		var body := HomeEditorCtx.pos_of(m) + Vector3.DOWN * 0.8
		var screen := ctx.cam.unproject_position(ctx.frame.to_global(body))
		var hit := HomeEditorPick.piece_at(ctx, screen)
		print("FUNDUS Klick trifft Lampe: ", hit == str(m["uid"]))
		ctx.select_one(hit)
	await _snap("fundus_editor_auswahl.png")


func _empty() -> Dictionary:
	var homes: Dictionary = HomeRules.ensure({}, OWNER, KEY).get("wohnungen", {})
	(homes["eintraege"][OWNER] as Dictionary)["moebel"] = []
	(homes["eintraege"][OWNER] as Dictionary)["waende"] = []
	return homes


func _use(homes: Dictionary, uid: String, teil: String, who: String) -> Dictionary:
	var used := HomeRules.use_piece(homes, OWNER, uid, who, 0)
	print("FUNDUS %s: %s" % [teil, used.get("wirkung", used.get("fehler"))])
	return used["wohnungen"] if used.get("wohnungen") is Dictionary else homes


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


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func _snap(file: String) -> void:
	await _frames(50)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_DIR + "/" + file)
