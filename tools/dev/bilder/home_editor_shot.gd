extends Node
## Screenshots of the starter Spilunke and the furnishing editor in its states
## into `.tmp/shots/`: catalog open, placing valid and invalid, wall being drawn,
## selection with properties, surfaces, sell frame and the top view; with pieces in the
## furniture storage (catalog with stock, placing from the storage, "Einlagern").

const OUT_DIR := "res://.tmp/shots"
const KEY := "innen/wohnen/einzimmer"
const STORAGE: Array = [
	{"teil": "sofa_solide", "farbe": "standard", "anzahl": 2},
	{"teil": "stuhl_holz", "farbe": "cyan", "anzahl": 1},
]

var _room: InteriorRoom
var _editor := HomeEditor.new()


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
	var stand := _stand_with_table()
	var furn := HomeFurnishing.new()
	furn.apply(_room, stand)
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.position = Vector3(-1.4, 1.55, -2.8)
	cam.look_at(Vector3(0.6, 0.9, 1.2), Vector3.UP)
	cam.make_current()
	await _snap("spilunke_innen.png")
	var hud := CanvasLayer.new()
	add_child(hud)
	add_child(_editor)
	_editor.storage_source = func() -> Array: return STORAGE
	_editor.open(_room, null, hud, stand, 2450)
	await _states()
	get_tree().quit()


func _states() -> void:
	var ctx := _editor.ctx
	await _settle(30)
	await _snap("einrichten_start.png")
	_editor.set_tool(&"moebel")
	await _snap("einrichten_katalog.png")
	_editor.tool.choose("sofa_solide")
	_free_spot(_editor.tool as HomeToolPlace)
	await _snap("einrichten_platzieren_gueltig.png")
	var first := ctx.pieces()[0] as Dictionary
	_editor.tool.motion(_screen(HomeEditorCtx.pos_of(first)))
	await _snap("einrichten_platzieren_ungueltig.png")
	_editor.set_tool(&"wand")
	_editor.tool.press(_screen(Vector3(-1.0, 0.0, 0.5)), false, false)
	_editor.tool.motion(_screen(Vector3(1.0, 0.0, 0.5)))
	await _snap("einrichten_wand.png")
	_editor.set_tool(&"select")
	ctx.select_one(str(first["uid"]))
	await _snap("einrichten_auswahl.png")
	await _on_top_and_drag()
	_editor.set_tool(&"flaeche")
	_editor.tool.hover_item("boden_parkett")
	await _snap("einrichten_flaechen.png")
	_editor.set_tool(&"verkaufen")
	var pa := _screen(HomeEditorCtx.pos_of(ctx.pieces()[1] as Dictionary))
	var pb := _screen(HomeEditorCtx.pos_of(ctx.pieces()[2] as Dictionary))
	var a := pa.min(pb) - Vector2(30.0, 30.0)
	var b := pa.max(pb) + Vector2(30.0, 30.0)
	_editor.tool.press(a, false, false)
	_editor.tool.motion(b)
	await _snap("einrichten_verkaufen.png")
	_editor.tool.cancel()
	_editor.set_tool(&"select")
	HomeEditorFx.camera(ctx, &"top")
	await _settle(40)
	await _snap("einrichten_draufsicht.png")


## Starter Spilunke plus a round table (something to put a lamp on).
func _stand_with_table() -> Dictionary:
	var homes: Dictionary = HomeRules.ensure({}, "lokal", KEY).get("wohnungen", {})
	var table := {"art": "setzen", "teil": "esstisch_rund", "x": 0.16, "z": -2.45, "rot": 0}
	var res := HomeRules.apply(homes, "lokal", KEY, table, 5000)
	return res["stand"] if res.get("stand") is Dictionary else HomeRules.view({}, "lokal", KEY)


## A lamp over a carrier, then a carrier dragged (with the lamp preview gone).
func _on_top_and_drag() -> void:
	var ctx := _editor.ctx
	var carrier := {}
	for raw: Variant in ctx.pieces():
		if HomeEditorCarry.top_of(ctx.def_of(str((raw as Dictionary)["teil"]))) > 0.0:
			carrier = raw
			break
	if carrier.is_empty():
		return
	_editor.set_tool(&"licht")
	_editor.tool.choose("tischlampe_rund")
	_editor.tool.motion(_screen(HomeEditorCtx.pos_of(carrier)))
	await _snap("einrichten_auf_moebel.png")
	_editor.set_tool(&"select")
	var from := _screen(HomeEditorCtx.pos_of(carrier))
	_editor.tool.press(from, false, false)
	_editor.tool.motion(from + Vector2(-40.0, 20.0))
	await _snap("einrichten_ziehen.png")
	_editor.tool.cancel()
	ctx.clear_selection()


## Moves the piece in hand over the floor until the rules take it.
func _free_spot(place: HomeToolPlace) -> void:
	for z: int in range(-6, 7):
		for x: int in range(-4, 5):
			place.motion(_screen(Vector3(x * 0.5, 0.0, z * 0.5)))
			if place.valid():
				return


## Screen point of a local room point on the floor.
func _screen(local: Vector3) -> Vector2:
	var p := local
	p.y = HomeEditorSnap.FLOOR_Y
	return _editor.ctx.cam.unproject_position(_room.to_global(p))


func _add_env() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.AMBIENT
	env.environment.ambient_light_energy = 0.7
	add_child(env)


func _settle(frames: int) -> void:
	for _i: int in frames:
		await get_tree().process_frame


func _snap(file_name: String) -> void:
	await _settle(6)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_DIR.path_join(file_name))
	print("Saved: %s" % OUT_DIR.path_join(file_name))
