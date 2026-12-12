extends Node
## Interactive test launcher for the Sims-style apartment furnishing editor.
## Starts directly inside the furnished apartment backed by a real ServerCore/HomeDesk
## with 2500 CR and quick buttons to switch between Einzimmer, WG-Zimmer, Loft and Penthouse.

const ROOMS: Array = [
	["innen/wohnen/einzimmer", "Einzimmer"],
	["innen/wohnen/wg_zimmer", "WG-Zimmer"],
	["innen/wohnen/loft", "Loft"],
	["innen/wohnen/penthouse", "Penthouse"],
]

var _core := ServerCore.new()
var _room: InteriorRoom = null
var _furn := HomeFurnishing.new()
var _editor := HomeEditor.new()
var _hud := CanvasLayer.new()
var _preview_cam := Camera3D.new()
var _hint := Label.new()
var _model_key := "innen/wohnen/einzimmer"
var _stand: Dictionary = {}
var _req_id := 0


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	get_window().title = "Nivo City – Einrichtungsmodus (Test)"
	_core.handle(GameMessage.hello(1, GameMessage.LOCAL_PLAYER, "Tester"))
	_core.record(GameMessage.LOCAL_PLAYER).wallet.book(14800, "test", 0.0)
	_setup_env()
	add_child(_hud)
	_setup_switcher()
	_setup_hint()
	add_child(_editor)
	_editor.action_requested.connect(_on_action)
	_editor.closed.connect(_on_editor_closed)
	_load_room.call_deferred(_model_key)


func _setup_env() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.AMBIENT
	env.environment.ambient_light_energy = 0.85
	env.environment.glow_enabled = true
	env.environment.glow_intensity = 0.7
	env.environment.glow_bloom = 0.22
	env.environment.glow_hdr_threshold = 1.0
	add_child(env)
	_preview_cam.fov = 60.0
	add_child(_preview_cam)
	_preview_cam.position = Vector3(-1.4, 1.55, -2.8)
	_preview_cam.look_at(Vector3(0.6, 0.9, 1.2), Vector3.UP)


func _setup_switcher() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	bar.offset_top = 34.0
	bar.offset_left = -140.0
	bar.offset_right = 140.0
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 4)
	_hud.add_child(bar)
	for entry: Array in ROOMS:
		var key := str(entry[0])
		var b := Button.new()
		b.text = str(entry[1])
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 5)
		b.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
		b.add_theme_stylebox_override(
			"normal", NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.45), 6, 5.0, 2.0, 0.8)
		)
		b.pressed.connect(func() -> void: _load_room(key))
		bar.add_child(b)


func _setup_hint() -> void:
	_hint.text = "F / E: Einrichtungsmodus wieder öffnen"
	_hint.visible = false
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_top = -40.0
	_hint.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
	_hud.add_child(_hint)


func _load_room(key: String) -> void:
	if _editor.active:
		_editor.close()
	_furn.clear()
	if _room != null:
		_room.queue_free()
		_room = null
	_model_key = key
	_core.homes_state = {}
	_req_id += 1
	var out := _core.handle(
		HomeMessage.fetch(_req_id, GameMessage.LOCAL_PLAYER, GameMessage.LOCAL_PLAYER, _model_key)
	)
	_stand = out[0]["stand"] if not out.is_empty() and out[0].has("stand") else {}
	var cat := InteriorCatalog.load_file()
	var scene := load("res://assets/models/%s.glb" % _model_key) as PackedScene
	var model := InteriorModel.from_scene(_model_key, scene, cat.entry(_model_key))
	_room = InteriorRoom.new()
	add_child(_room)
	_room.show_floor(model, model.floor_data(0, true))
	_furn.apply(_room, _stand)
	_open_editor()


func _open_editor() -> void:
	_hint.visible = false
	var cash := _core.record(GameMessage.LOCAL_PLAYER).wallet.cash
	_editor.open(_room, null, _hud, _stand, cash)


func _on_editor_closed() -> void:
	_preview_cam.make_current()
	_hint.visible = true


func _on_action(action: Dictionary) -> void:
	_req_id += 1
	var msg := HomeMessage.change(_req_id, GameMessage.LOCAL_PLAYER, action, _model_key)
	for r: Dictionary in _core.handle(msg):
		if str(r["typ"]) == GameMessage.FEHLER:
			_editor.show_error(str(r["text"]))
		elif str(r["typ"]) == HomeMessage.WOHNUNG_STAND:
			_stand = r["stand"]
			_furn.apply(_room, _stand)
			_editor.update_state(_stand, _core.record(GameMessage.LOCAL_PLAYER).wallet.cash)


func _unhandled_input(event: InputEvent) -> void:
	if _editor.active:
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		if k.physical_keycode == KEY_F or k.physical_keycode == KEY_E:
			get_viewport().set_input_as_handled()
			_open_editor()
