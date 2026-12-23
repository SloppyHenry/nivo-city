extends Node
## Screenshots of the usable furniture into `.tmp/shots/`: kitchen and bath as they stand, then
## with doors open, plates glowing and water running, a figure in the shower and one in the tub,
## and the room with the light switched off. All through the Rust rules and [HomeUse].

const OUT_DIR := "res://.tmp/shots"
const KEY := "innen/wohnen/loft"
const OWNER := "lokal"
const HomeStub := preload("res://tools/dev/bilder/home_parts_stub.gd")
const PIECES: Array = [
	["kuehlschrank", -4.6, 5.9, 0],
	["herd_luxus", -3.6, 5.95, 0],
	["kueche_unterschrank_schubladen", -2.6, 5.95, 0],
	["kueche_spuele", -1.6, 5.95, 0],
	["geschirrspueler", -0.7, 5.95, 0],
	["dusche_kabine", 0.6, 5.9, 0],
	["badewanne", 1.9, 5.5, 0],
	["waschmaschine", 2.9, 5.95, 0],
	["kleiderschrank_luxus", -4.9, 1.0, 3],
	["esstisch_oval", 0.0, 1.0, 0],
	["stehlampe_bogen", 3.6, 1.0, 0],
	["kamin", 5.0, -2.0, 1],
]
const PRESS: Array = [
	["kuehlschrank", "tuer_kuehl"],
	["kuehlschrank", "tuer_gefrier"],
	["herd_luxus", "platte_1"],
	["herd_luxus", "platte_4"],
	["herd_luxus", "ofen_an"],
	["kueche_unterschrank_schubladen", "schublade_2"],
	["kueche_unterschrank_schubladen", "schublade_3"],
	["kueche_spuele", "wasser"],
	["kueche_unterschrank_schubladen", "schublade_1"],
	["badewanne", "wasser"],
	["geschirrspueler", "tuer"],
	["geschirrspueler", "korb_unten"],
	["waschmaschine", "tuer"],
	["kleiderschrank_luxus", "tuer_l"],
]

var _home := HomeStub.new()
var _use := HomeUse.new()
var _homes: Dictionary = {}
var _cam := Camera3D.new()
var _room: InteriorRoom


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	get_window().size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)  # screen may be off
	Engine.max_fps = 60
	_add_env()
	_build()
	_cam.fov = 55.0
	add_child(_cam)
	_cam.make_current()
	await _views("zu")
	for p: Array in PRESS:
		_press(str(p[0]), str(p[1]))
	_show()
	for _i: int in 60:
		await get_tree().process_frame
	await _views("auf")
	for p: Array in [["dusche_kabine", "ben"], ["badewanne", "eva"]]:
		var res := HomeRules.use_piece(_homes, OWNER, _uid(str(p[0])), str(p[1]), 0)
		print(p[0], ": ", res.get("wirkung", res.get("fehler")))
		_homes = res["wohnungen"]
	_show()
	_figures()
	for _i: int in 330:
		await get_tree().process_frame
	await _view("bad_benutzt", Vector3(1.3, 1.9, 2.6), Vector3(1.3, 0.8, 5.7))
	await _view("wanne_nah", Vector3(3.1, 1.7, 3.6), Vector3(1.9, 0.5, 5.4))
	print("switch: ", _press(HomeLights.DOOR, "licht"))
	_show()
	for _i: int in 40:
		await get_tree().process_frame
	await _view("dunkel", Vector3(-1.0, 1.7, -4.0), Vector3(1.0, 1.0, 3.0))
	await _switch_view("schalter_dunkel")
	print("switch: ", _press(HomeLights.DOOR, "licht"))
	_show()
	for _i: int in 40:
		await get_tree().process_frame
	await _view("hell", Vector3(-1.0, 1.7, -4.0), Vector3(1.0, 1.0, 3.0))
	await _switch_view("schalter_hell")
	get_tree().quit()


func _build() -> void:
	var cat := InteriorCatalog.load_file()
	var scene := load("res://assets/models/%s.glb" % KEY) as PackedScene
	var model := InteriorModel.from_scene(KEY, scene, cat.entry(KEY))
	_room = InteriorRoom.new()
	add_child(_room)
	_room.show_floor(model, model.floor_data(0, true))
	_homes = HomeRules.ensure({}, OWNER, KEY).get("wohnungen", {})
	(_homes["eintraege"][OWNER] as Dictionary)["moebel"] = []
	(_homes["eintraege"][OWNER] as Dictionary)["waende"] = []
	for p: Array in PIECES:
		var a := {"art": "setzen", "teil": p[0], "x": p[1], "z": p[2], "rot": p[3]}
		var res := HomeRules.apply(_homes, OWNER, KEY, a, 90000)
		if str(res.get("fehler", "")).is_empty():
			_homes = res["wohnungen"]
		else:
			print("not placed: ", p[0], " ", res.get("fehler"))
	_home.shown_room = _room
	_use.home = _home
	_show()


func _stand() -> Dictionary:
	return _homes["eintraege"][OWNER]


func _show() -> void:
	_home.furnishing.update(_room, _stand())
	_use.apply_state(_stand())


func _uid(teil: String) -> String:
	for m: Dictionary in _stand()["moebel"]:
		if str(m["teil"]) == teil:
			return str(m["uid"])
	return teil


func _press(teil: String, part: String) -> String:
	var res := HomeRules.use_part(_homes, OWNER, _uid(teil), part)
	if not str(res.get("fehler", "")).is_empty():
		print(teil, " ", part, ": ", res["fehler"])
		return ""
	_homes = res["wohnungen"]
	return str(res["wirkung"])


func _figures() -> void:
	for uid: String in _stand().get("belegt", {}):
		var node := _home.furnishing.piece_nodes[uid] as Node3D
		var kind := str(HomeUseDesk.usage().get(HomeUseLook.teil_of(node), ""))
		var holder := Node3D.new()
		add_child(holder)
		var spot := HomeBath.spot(node, kind)
		holder.global_position = spot[0]
		holder.rotation.y = spot[1]
		var av := Avatar.new()
		holder.add_child(av)
		av.apply(AvatarProfile.config({}))
		HomeBath.pose(av, kind)


func _views(tag: String) -> void:
	await _view("kueche_" + tag, Vector3(-2.7, 2.0, 3.3), Vector3(-2.7, 0.7, 5.9))
	await _view("kueche_nah_" + tag, Vector3(-3.4, 1.7, 4.0), Vector3(-3.6, 0.8, 5.9))
	await _view("spuele_nah_" + tag, Vector3(-1.3, 1.7, 4.0), Vector3(-1.6, 0.7, 5.9))
	await _view("bad_" + tag, Vector3(2.3, 1.9, 2.4), Vector3(2.3, 0.8, 5.9))
	await _view("besteck_" + tag, Vector3(-2.6, 2.0, 5.0), Vector3(-2.6, 0.7, 5.4))
	await _view("schrank_" + tag, Vector3(-2.6, 1.7, 0.4), Vector3(-4.9, 1.0, 1.0))


func _switch_view(tag: String) -> void:
	var node := _home.furnishing.door_switch
	var into := -node.global_basis.z
	await _view(
		tag, node.global_position + into * 0.9 + Vector3(0.3, 0.25, 0.0), node.global_position
	)


func _view(tag: String, from: Vector3, to: Vector3) -> void:
	_cam.position = from
	_cam.look_at(to, Vector3.UP)
	for _i: int in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_DIR.path_join("moebel_%s.png" % tag))
	print("Saved: ", tag)


func _add_env() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.AMBIENT
	env.environment.ambient_light_energy = 0.45
	env.environment.glow_enabled = true
	add_child(env)
