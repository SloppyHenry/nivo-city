extends Node
## Screenshots of using furniture in the starter Spilunke into `.tmp/shots/`: the room with
## lamp, TV and radio off, then switched on through the Rust use rules with a figure seated
## on the sofa ([HomeUseLook], [HomeUse] poses).

const OUT_DIR := "res://.tmp/shots"
const KEY := "innen/wohnen/einzimmer"
const OWNER := "lokal"
const EXTRA: Array = [
	{"art": "setzen", "teil": "stehlampe_bogen", "x": -0.4, "z": -0.8, "rot": 0},
	{"art": "setzen", "teil": "fernseher_wand_luxus", "x": 0.6, "z": 3.4, "ort": "auto"},
	{"art": "setzen", "teil": "plattenspieler_neon", "x": 0.3, "z": 1.7, "rot": 2},
]

var _room: InteriorRoom
var _furn := HomeFurnishing.new()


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
	var homes: Dictionary = HomeRules.ensure({}, OWNER, KEY).get("wohnungen", {})
	for a: Dictionary in EXTRA:
		var res := HomeRules.apply(homes, OWNER, KEY, a, 9000)
		if res.get("wohnungen") is Dictionary and str(res.get("fehler", "")).is_empty():
			homes = res["wohnungen"]
		else:
			print("not placed: ", a["teil"], " ", res.get("fehler", ""))
	var cam := Camera3D.new()
	cam.fov = 62.0
	add_child(cam)
	cam.position = Vector3(-1.4, 1.55, -2.8)
	cam.look_at(Vector3(0.6, 0.9, 1.2), Vector3.UP)
	cam.make_current()
	_show(homes, false)
	await _snap("nutzen_aus.png")
	for teil: String in ["stehlampe_bogen", "lampe_schrott", "fernseher_wand_luxus"]:
		homes = _use(homes, teil, "lokal")
	homes = _use(homes, "plattenspieler_neon", "lokal")
	homes = _use(homes, "sofa_schrott", "lokal")
	homes = _use(homes, "bett_schrott", "gast")
	_show(homes, true)
	await _snap("nutzen_an_sitzen.png")
	cam.position = Vector3(0.0, 1.9, -0.4)
	cam.look_at(Vector3(1.9, 0.4, -2.4), Vector3.UP)
	await _snap("nutzen_liegen.png")
	var party := HomeRules.apply(homes, OWNER, KEY, {"art": "szene", "name": "party"}, 0)
	print("party: ", party.get("fehler", ""))
	if party.get("wohnungen") is Dictionary:
		homes = party["wohnungen"]
	cam.position = Vector3(-1.4, 1.55, -2.8)
	cam.look_at(Vector3(0.6, 0.9, 1.2), Vector3.UP)
	_show(homes, false)
	await _snap("stimmung_party.png")
	await _value_shot(homes)
	get_tree().quit()


## The editor with the home value panel open.
func _value_shot(homes: Dictionary) -> void:
	var stand: Dictionary = (homes["eintraege"][OWNER] as Dictionary).duplicate(true)
	stand["wohnwert"] = HomeRules.home_value(homes, OWNER, OWNER)
	var hud := CanvasLayer.new()
	add_child(hud)
	var editor := HomeEditor.new()
	add_child(editor)
	editor.open(_room, null, hud, stand, 2450)
	editor.update_state(stand, 2450)
	editor.ctx.dock.value_panel.toggle()
	await _snap("wohnwert_editor.png")
	editor.ctx.dock.value_panel.toggle()
	editor.ctx.dock.mood_panel.toggle()
	await _snap("stimmung_editor.png")
	editor.ctx.dock.mood_panel.toggle()
	editor.ctx.dock.photo.toggle()
	editor.ctx.cam.pitch = 12.0
	editor.ctx.cam._pitch_goal = 12.0
	await _snap("fotomodus.png")
	await editor.ctx.dock.photo.shoot()
	print(
		"photo: ",
		editor.ctx.dock.photo.last_path,
		" ",
		FileAccess.file_exists(editor.ctx.dock.photo.last_path)
	)


func _use(homes: Dictionary, teil: String, who: String) -> Dictionary:
	var stand: Dictionary = homes["eintraege"][OWNER]
	for m: Dictionary in stand["moebel"]:
		if str(m["teil"]) == teil:
			var res := HomeRules.use_piece(homes, OWNER, str(m["uid"]), who, 0)
			print("%s: %s" % [teil, res.get("wirkung", res.get("fehler"))])
			return res["wohnungen"] if res.get("wohnungen") is Dictionary else homes
	return homes


func _show(homes: Dictionary, seated: bool) -> void:
	var stand: Dictionary = homes["eintraege"][OWNER]
	_furn.apply(_room, stand)
	var usage := HomeUseDesk.usage()
	for uid: String in _furn.piece_nodes:
		var node := _furn.piece_nodes[uid] as Node3D
		var piece: Dictionary = node.get_meta("piece", {})
		var on := uid in (stand.get("an", []) as Array)
		var mood := HomeMood.light_of(stand, uid)
		HomeUseLook.show(node, str(usage.get(str(piece["teil"]), "")), on, mood)
	if not seated:
		return
	for uid: String in stand.get("belegt", {}):
		var av := Avatar.new()
		add_child(av)
		av.apply(AvatarProfile.config({}))
		var seat := _furn.piece_nodes[uid] as Node3D
		av.global_position = HomeUseLook.seat_point(seat)
		av.rotation.y = HomeUseLook.seat_yaw(seat)
		var kind := str(HomeUseDesk.usage().get(str(seat.get_meta("piece", {})["teil"]), ""))
		var holder := Node3D.new()
		add_child(holder)
		holder.global_position = av.global_position
		holder.rotation.y = av.rotation.y
		av.reparent(holder, false)
		av.position = Vector3.ZERO
		av.rotation = Vector3.ZERO
		HomeUseLook.pose(av, kind, seat)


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


func _snap(file_name: String) -> void:
	for _i: int in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_DIR.path_join(file_name))
	print("Saved: %s" % OUT_DIR.path_join(file_name))
