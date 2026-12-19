@tool
extends ScrollContainer
## Sidebar dock for Nivo City inside the Godot Editor: 1-click scene & resource
## launcher, city map switcher, building/prop placer with `karte.json` save bridge,
## and context-aware selectors for the 3D studios.

const SCENES: Array[Array] = [
	["Stadt-Werkbank (3D)", "res://src/editor/city_workbench.tscn"],
	["Spielwelt (world.tscn)", "res://src/world/world.tscn"],
	["Hauptmenü (2D)", "res://src/ui/main_menu/main_menu.tscn"],
	["Einstellungen-UI (2D)", "res://src/ui/settings_menu/settings_menu.tscn"],
	["Ladebildschirm (2D)", "res://src/ui/loading_screen/loading_screen.tscn"],
	["Fahrzeug-Studio (3D)", "res://src/editor/car_studio.tscn"],
	["Avatar-Studio (3D)", "res://src/editor/avatar_studio.tscn"],
	["Innenraum-Studio (3D)", "res://src/editor/interior_studio.tscn"],
	["Asset-Galerie (3D)", "res://src/editor/asset_gallery.tscn"],
]

const RESOURCES: Array[Array] = [
	["Nacht-Look & Himmel", "res://resources/config/night_look_default.tres"],
	["Stadt-Parameter", "res://resources/config/city_config_default.tres"],
	["Ampel-Zeiten", "res://resources/config/traffic_timing_default.tres"],
	["Avatar-Vorschau", "res://resources/config/avatar_preview_default.tres"],
]

const PROP_TYPES: PackedStringArray = [
	"schild", "ampel", "bank", "muelleimer", "poller", "hydrant", "haltestelle", "laterne"
]

var _plugin: EditorPlugin
var _root_box: VBoxContainer
var _status: Label
var _map_opt: OptionButton
var _map_dirs: Array[String] = []
var _cat_opt: OptionButton
var _model_opt: OptionButton
var _tabs: Dictionary = {}
var _prop_opt: OptionButton
var _prop_text: LineEdit
var _studio_box: VBoxContainer
var _studio_opt: OptionButton


func setup(plugin: EditorPlugin) -> void:
	_plugin = plugin
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	custom_minimum_size = Vector2(220.0, 260.0)
	_root_box = VBoxContainer.new()
	_root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_box.add_theme_constant_override("separation", 6)
	add_child(_root_box)
	_build_scenes_section()
	_build_resources_section()
	_build_city_section()
	_build_studio_section()
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Bereit. Öffne die Stadt-Werkbank oder ein Studio."
	_root_box.add_child(_status)
	refresh_context.call_deferred()


func refresh_context() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if _studio_box == null:
		return
	_studio_opt.clear()
	if root is CarStudio:
		_studio_box.visible = true
		for v: String in CarStudio.available_vehicles():
			_studio_opt.add_item(v)
		_select_text(_studio_opt, String((root as CarStudio).vehicle_type))
	elif root is InteriorStudio:
		_studio_box.visible = true
		for k: String in InteriorStudio.available_keys():
			_studio_opt.add_item(k)
		_select_text(_studio_opt, (root as InteriorStudio).interior_key)
	elif root is AssetGallery:
		_studio_box.visible = true
		for c: String in AssetGallery.available_categories():
			_studio_opt.add_item(c)
		_select_text(_studio_opt, (root as AssetGallery).category)
	else:
		_studio_box.visible = false


func _build_scenes_section() -> void:
	_add_header("Szenen & Werkbänke")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_box.add_child(grid)
	for pair: Array in SCENES:
		var btn := Button.new()
		btn.text = str(pair[0])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var path := str(pair[1])
		btn.pressed.connect(func() -> void: _open_scene(path))
		grid.add_child(btn)


func _build_resources_section() -> void:
	_add_header("Look & Konfiguration (.tres)")
	for pair: Array in RESOURCES:
		var btn := Button.new()
		btn.text = str(pair[0])
		var path := str(pair[1])
		btn.pressed.connect(func() -> void: _inspect_resource(path))
		_root_box.add_child(btn)


func _build_city_section() -> void:
	_add_header("Stadt-Werkbank (karte.json)")
	_map_opt = OptionButton.new()
	_refresh_maps()
	_root_box.add_child(_map_opt)
	var row_map := HBoxContainer.new()
	_root_box.add_child(row_map)
	_add_btn(row_map, "Karte laden", _on_switch_map)
	_add_btn(row_map, "Tag / Nacht", _on_toggle_daylight)
	_tabs = BuildingCatalog.tabs()
	_cat_opt = OptionButton.new()
	var tab_names: Array[String] = []
	for k: Variant in _tabs.keys():
		tab_names.append(str(k))
	tab_names.sort()
	for k: String in tab_names:
		_cat_opt.add_item(k)
	_cat_opt.item_selected.connect(func(_i: int) -> void: _refresh_models())
	_root_box.add_child(_cat_opt)
	_model_opt = OptionButton.new()
	_root_box.add_child(_model_opt)
	_refresh_models()
	_add_btn(_root_box, "+ Gebäude vor Kamera setzen", _on_add_building)
	var prop_row := HBoxContainer.new()
	_root_box.add_child(prop_row)
	_prop_opt = OptionButton.new()
	for t: String in PROP_TYPES:
		_prop_opt.add_item(t)
	prop_row.add_child(_prop_opt)
	_prop_text = LineEdit.new()
	_prop_text.placeholder_text = "Schild-Text"
	_prop_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prop_row.add_child(_prop_text)
	_add_btn(_root_box, "+ Prop vor Kamera setzen", _on_add_prop)
	var save_row := HBoxContainer.new()
	_root_box.add_child(save_row)
	_add_btn(save_row, "Aus Karte laden", _on_reload_manual)
	_add_btn(save_row, "In Karte speichern", _on_save_manual)


func _build_studio_section() -> void:
	_studio_box = VBoxContainer.new()
	_studio_box.visible = false
	_root_box.add_child(_studio_box)
	var lbl := Label.new()
	lbl.text = "Aktives Studio wechseln:"
	_studio_box.add_child(lbl)
	_studio_opt = OptionButton.new()
	_studio_opt.item_selected.connect(_on_studio_picked)
	_studio_box.add_child(_studio_opt)


func _refresh_maps() -> void:
	_map_opt.clear()
	_map_dirs.clear()
	for info: Dictionary in EditorCitySync.map_directories():
		_map_opt.add_item(str(info["label"]))
		_map_dirs.append(str(info["dir"]))


func _refresh_models() -> void:
	_model_opt.clear()
	if _cat_opt.item_count == 0:
		return
	var area := _cat_opt.get_item_text(_cat_opt.selected)
	for key: String in _tabs.get(area, []):
		_model_opt.add_item(key)


func _open_scene(path: String) -> void:
	EditorInterface.open_scene_from_path(path)
	_status.text = "Geöffnet: %s" % path.get_file()
	refresh_context.call_deferred()


func _inspect_resource(path: String) -> void:
	var res := load(path)
	if res != null:
		EditorInterface.inspect_object(res)
		_status.text = "Inspector: %s" % path.get_file()


func _on_switch_map() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or _map_opt.selected < 0 or _map_opt.selected >= _map_dirs.size():
		return
	var dir := _map_dirs[_map_opt.selected]
	EditorCitySync.switch_map(root, dir)
	_status.text = "Karte geladen: %s" % dir.get_file()


func _on_toggle_daylight() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var env := EditorCitySync.find_by_class(root, NightEnvironment) as NightEnvironment
	if env == null:
		_status.text = "Keine NightEnvironment in der aktiven Szene."
		return
	env.editor_daylight = not env.editor_daylight
	_status.text = "Editor-Licht: %s" % ("Tag" if env.editor_daylight else "Nacht")


func _on_add_building() -> void:
	var layer := _require_manual_layer()
	if layer == null or _model_opt.item_count == 0:
		return
	var key := _model_opt.get_item_text(_model_opt.selected)
	var pos: Vector3 = _plugin.call(&"camera_ground_point") as Vector3
	var node := layer.add_building(key, pos)
	_select_node(node)
	_status.text = "Gebäude platziert: %s (verschieben & speichern)" % key


func _on_add_prop() -> void:
	var layer := _require_manual_layer()
	if layer == null or _prop_opt.item_count == 0:
		return
	var prop_type := _prop_opt.get_item_text(_prop_opt.selected)
	var pos: Vector3 = _plugin.call(&"camera_ground_point", 20.0) as Vector3
	var node := layer.add_prop(prop_type, pos, _prop_text.text.strip_edges())
	_select_node(node)
	_status.text = "Prop platziert: %s" % prop_type


func _on_reload_manual() -> void:
	var layer := _require_manual_layer()
	if layer != null:
		layer.load_from_map()
		_status.text = layer.last_status()


func _on_save_manual() -> void:
	var layer := _require_manual_layer()
	if layer == null:
		return
	if layer.save_to_map():
		var buildings := EditorCitySync.find_by_class(
			EditorInterface.get_edited_scene_root(), CityBuildings
		)
		if buildings is CityBuildings:
			(buildings as CityBuildings).rebuild_editor_preview()
	_status.text = layer.last_status()


func _on_studio_picked(idx: int) -> void:
	var root := EditorInterface.get_edited_scene_root()
	var text := _studio_opt.get_item_text(idx)
	if root is CarStudio:
		(root as CarStudio).vehicle_type = StringName(text)
	elif root is InteriorStudio:
		(root as InteriorStudio).interior_key = text
	elif root is AssetGallery:
		(root as AssetGallery).category = text


func _require_manual_layer() -> EditorManualLayer:
	var root := EditorInterface.get_edited_scene_root()
	var layer := EditorCitySync.find_by_class(root, EditorManualLayer) as EditorManualLayer
	if layer == null:
		_status.text = "Bitte zuerst 'Stadt-Werkbank (3D)' öffnen."
	return layer


func _select_node(node: Node) -> void:
	var sel := EditorInterface.get_selection()
	if sel != null:
		sel.clear()
		sel.add_node(node)


func _add_header(title: String) -> void:
	_root_box.add_child(HSeparator.new())
	var lbl := Label.new()
	lbl.text = title
	_root_box.add_child(lbl)


func _add_btn(parent: Control, text: String, cb: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(cb)
	parent.add_child(btn)


static func _select_text(opt: OptionButton, target: String) -> void:
	for i: int in opt.item_count:
		if opt.get_item_text(i) == target:
			opt.select(i)
			return
