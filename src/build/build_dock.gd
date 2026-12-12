class_name BuildDock
extends Control
## Neon-Glassmorphism Map Editor HUD matching the 1:1 Map Editor reference layout:
## top 7-tab category bar, top-left Minimap frame + center quick-tool & undo/redo pills,
## left 8-tool vertical list with glowing selection, lower wide tool-detail/parameter/catalog bar,
## and bottom view buttons + glowing CTA.

signal tool_selected(tool_id: StringName)
signal catalog_item_chosen(tool_id: StringName, item_key: String)
signal overlay_toggled(on: bool)
signal plan_toggled
signal areas_toggled
signal undo_pressed
signal redo_pressed
signal play_pressed
signal map_menu_pressed
signal check_pressed
signal save_pressed
signal preview_pressed
signal camera_turn_pressed(delta_deg: float)
signal camera_zoom_pressed(delta_h: float)

## (ID, label, from which step usable; "" = now). Kept public for [PadMath].
const TOOLS: Array = [
	[&"select", "Auswählen", ""],
	[&"start", "Spielerstart", ""],
	[&"street", "Straßen bauen", ""],
	[&"district", "Viertel füllen", ""],
	[&"house", "Einzelnes Haus", ""],
	[&"green", "Grün und Deko", ""],
	[&"terrain", "Gelände", ""],
	[&"demolish", "Abreißen", ""],
]
const TOP_TABS: Array = [
	[&"map", &"map", "Karte"],
	[&"terrain", &"terrain", "Terrain"],
	[&"house", &"home", "Gebäude"],
	[&"district", &"district", "Viertel"],
	[&"street", &"road", "Straßen"],
	[&"green", &"leaf", "Grün & Deko"],
	[&"check", &"gear", "Prüfen"],
]
const SIDEBAR_SPECS: Array = [
	[&"select", &"cursor", "Auswählen", "Objekte in der Welt prüfen und auswählen."],
	[&"start", &"flag", "Spielerstart", "Startpunkt für den Spielmodus festlegen."],
	[&"street", &"road", "Straßen bauen", "Straßennetz mit Kurven und Kreuzungen ziehen."],
	[&"district", &"district", "Viertel füllen", "Blöcke automatisch im Viertel-Stil bebauen."],
	[&"house", &"home", "Einzelnes Haus", "Einzelne Gebäude gezielt platzieren."],
	[&"green", &"leaf", "Grün und Deko", "Bäume, Parks und Stadtmöbel setzen."],
	[&"terrain", &"terrain", "Gelände", "Pinsel zum Bearbeiten des Geländes."],
	[&"demolish", &"trash", "Abreißen", "Gebäude, Straßen oder Blöcke entfernen."],
]
const QUICK_TOOLS: Array = [
	[&"select", &"cursor", "Auswählen"],
	[&"terrain", &"terrain", "Gelände-Pinsel"],
	[&"street", &"road", "Straßen bauen"],
	[&"district", &"district", "Viertel füllen"],
	[&"house", &"home", "Einzelnes Haus"],
	[&"green", &"leaf", "Grün und Deko"],
	[&"demolish", &"trash", "Abreißen"],
]
const CATALOG_TOOLS: Array = [
	[&"house", "Gebäude", ""],
	[&"district", "Viertel", ""],
	[&"green", "Grün & Deko", ""],
]

var tools: BuildToolList
var catalog: BuildCatalog
var _tool_buttons := {}
var _current_tool: StringName = &"select"
var _active_top: StringName = &"map"
var _active_key := ""
var _items_cache: Dictionary = {}
var _grid_on := true
var _can_undo := false
var _can_redo := false
var _dirty := false

var _top_row: HBoxContainer
var _quick_row: HBoxContainer
var _undo: Button
var _redo: Button
var _save: Button
var _sidebar_col: VBoxContainer
var _detail_title: Label
var _detail_desc: Label
var _detail_thumb: TextureRect
var _sub_row: HBoxContainer
var _cards_wrap: HBoxContainer
var _card_row: HBoxContainer
var _view_row: HBoxContainer
var _status_lbl: Label


func connect_all(callbacks: Array) -> void:
	var signals := [
		play_pressed,
		undo_pressed,
		redo_pressed,
		plan_toggled,
		areas_toggled,
		overlay_toggled,
		tool_selected,
		map_menu_pressed,
		check_pressed,
	]
	for i: int in mini(callbacks.size(), signals.size()):
		signals[i].connect(callbacks[i])


func _ready() -> void:
	theme = UiTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_tabs()
	_build_minimap_frame()
	_build_center_tools()
	_build_left_tool_list()
	_build_lower_bar()
	_build_bottom_strip()
	_build_compat_nodes()
	_rebuild_top_tabs()
	_rebuild_quick_tools()
	_rebuild_sidebar()
	_rebuild_view_btns()
	set_history(false, false)
	_sync_detail()


func _build_top_tabs() -> void:
	_top_row = HBoxContainer.new()
	_top_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_top_row.offset_left = 8.0
	_top_row.offset_top = 6.0
	_top_row.add_theme_constant_override("separation", 5)
	_top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_top_row)


func _build_minimap_frame() -> void:
	var frame := PanelContainer.new()
	frame.name = "MinimapFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	frame.offset_left = 8.0
	frame.offset_top = 31.0
	frame.custom_minimum_size = Vector2(118.0, 68.0)
	frame.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.72), 8, 2.0, 2.0, 0.45, 0.35)
	)
	add_child(frame)
	var compass := NeonGlassStyle.lbl(frame, "N", 6, NeonPalette.UI_TEXT, true)
	compass.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	compass.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_center_tools() -> void:
	# Center quick-tool pill + undo/redo pill
	var mid := HBoxContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	mid.grow_horizontal = Control.GROW_DIRECTION_BOTH
	mid.offset_top = 31.0
	mid.add_theme_constant_override("separation", 6)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mid)
	var qp := PanelContainer.new()
	qp.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.45), 8, 4.0, 2.0, 0.84, 0.25)
	)
	mid.add_child(qp)
	_quick_row = HBoxContainer.new()
	_quick_row.add_theme_constant_override("separation", 3)
	qp.add_child(_quick_row)
	var ur_p := PanelContainer.new()
	ur_p.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.45), 8, 4.0, 2.0, 0.84, 0.20)
	)
	mid.add_child(ur_p)
	var ur_row := HBoxContainer.new()
	ur_row.add_theme_constant_override("separation", 3)
	ur_p.add_child(ur_row)
	_undo = NeonGlassStyle.icon_tool_btn(&"undo", "Rückgängig (Strg+Z)", false, NeonPalette.UI_TEXT, undo_pressed.emit, Vector2(18.0, 17.0))
	_redo = NeonGlassStyle.icon_tool_btn(&"redo", "Wiederholen (Strg+Y)", false, NeonPalette.UI_TEXT, redo_pressed.emit, Vector2(18.0, 17.0))
	ur_row.add_child(_undo)
	ur_row.add_child(_redo)


func _build_left_tool_list() -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	p.offset_left = 8.0
	p.offset_top = 104.0
	p.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.45), 8, 4.0, 5.0, 0.84, 0.25)
	)
	add_child(p)
	_sidebar_col = VBoxContainer.new()
	_sidebar_col.add_theme_constant_override("separation", 2)
	p.add_child(_sidebar_col)


func _build_lower_bar() -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	p.offset_left = 8.0
	p.offset_right = -8.0
	p.offset_bottom = -31.0
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.48), 9, 7.0, 5.0, 0.86, 0.30)
	)
	add_child(p)
	var main := HBoxContainer.new()
	main.add_theme_constant_override("separation", 8)
	p.add_child(main)
	# Left info + 3D voxel thumbnail (like the Terrain block in the screenshot)
	var info_box := HBoxContainer.new()
	info_box.custom_minimum_size = Vector2(146.0, 46.0)
	info_box.add_theme_constant_override("separation", 6)
	main.add_child(info_box)
	var tc := VBoxContainer.new()
	tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tc.add_theme_constant_override("separation", 2)
	info_box.add_child(tc)
	_detail_title = NeonGlassStyle.lbl(tc, "Auswählen", 7, NeonPalette.UI_TEXT, true)
	_detail_desc = NeonGlassStyle.lbl(tc, "Objekte prüfen und auswählen.", 5, NeonPalette.UI_TEXT_DIM)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var thumb_p := PanelContainer.new()
	thumb_p.custom_minimum_size = Vector2(44.0, 44.0)
	thumb_p.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.55), 6, 2.0, 2.0, 0.72, 0.22)
	)
	info_box.add_child(thumb_p)
	_detail_thumb = TextureRect.new()
	_detail_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_p.add_child(_detail_thumb)
	# Right side: tool parameter bar (TerrainBar / RoadBar / HouseBar) + quick card strip
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 3)
	main.add_child(right_col)
	_sub_row = HBoxContainer.new()
	_sub_row.theme = UiTheme.build(true)
	_sub_row.add_theme_constant_override("separation", 4)
	right_col.add_child(_sub_row)
	_cards_wrap = HBoxContainer.new()
	_cards_wrap.visible = false
	_cards_wrap.add_theme_constant_override("separation", 3)
	right_col.add_child(_cards_wrap)
	var cscroll := ScrollContainer.new()
	cscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cscroll.custom_minimum_size.y = 48.0
	cscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_cards_wrap.add_child(NeonGlassStyle.icon_tool_btn(&"chevron_l", "Links", false, NeonPalette.UI_TEXT_DIM, func() -> void: cscroll.scroll_horizontal = maxi(0, cscroll.scroll_horizontal - 140), Vector2(12.0, 46.0)))
	_cards_wrap.add_child(cscroll)
	_card_row = HBoxContainer.new()
	_card_row.add_theme_constant_override("separation", 4)
	cscroll.add_child(_card_row)
	_cards_wrap.add_child(NeonGlassStyle.icon_tool_btn(&"chevron_r", "Rechts", false, NeonPalette.UI_TEXT_DIM, func() -> void: cscroll.scroll_horizontal += 140, Vector2(12.0, 46.0)))


func _build_bottom_strip() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 8.0
	bar.offset_right = -8.0
	bar.offset_bottom = -5.0
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.add_theme_constant_override("separation", 6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var vp := PanelContainer.new()
	vp.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.45), 8, 4.0, 2.0, 0.84, 0.22)
	)
	bar.add_child(vp)
	_view_row = HBoxContainer.new()
	_view_row.add_theme_constant_override("separation", 3)
	vp.add_child(_view_row)
	var mid := CenterContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(mid)
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.30), 6, 7.0, 2.0, 0.78))
	mid.add_child(sp)
	_status_lbl = NeonGlassStyle.lbl(sp, "", 5, NeonPalette.UI_TEXT_DIM, false, true)
	var cta := NeonGlassStyle.nav_btn(&"play", "Vorschau starten", true, preview_pressed.emit, true)
	cta.custom_minimum_size = Vector2(96.0, 21.0)
	bar.add_child(cta)
	var play_b := NeonGlassStyle.nav_btn(&"home", "Spielen (B)", false, play_pressed.emit, true)
	play_b.custom_minimum_size = Vector2(66.0, 21.0)
	bar.add_child(play_b)


func _build_compat_nodes() -> void:
	catalog = BuildCatalog.new(CATALOG_TOOLS)
	catalog.tool_chosen.connect(_on_tool_pressed)
	catalog.item_chosen.connect(catalog_item_chosen.emit)
	add_child(catalog)
	tools = BuildToolList.new(TOOLS)
	tools.visible = false
	add_child(tools)
	_tool_buttons = tools.buttons
	tools.tool_pressed.connect(_on_tool_pressed)
	set_tool(&"select")


func _rebuild_top_tabs() -> void:
	for c: Node in _top_row.get_children():
		c.queue_free()
	for t: Array in TOP_TABS:
		var tid: StringName = t[0]
		_top_row.add_child(
			NeonGlassStyle.nav_btn(t[1] as StringName, str(t[2]), _active_top == tid, func() -> void: _on_top_tab(tid), true)
		)


func _on_top_tab(tid: StringName) -> void:
	_active_top = tid
	_rebuild_top_tabs()
	if tid == &"map":
		map_menu_pressed.emit()
	elif tid == &"check":
		check_pressed.emit()
	else:
		_on_tool_pressed(tid)


func _rebuild_quick_tools() -> void:
	for c: Node in _quick_row.get_children():
		c.queue_free()
	for qt: Array in QUICK_TOOLS:
		var tid: StringName = qt[0]
		_quick_row.add_child(
			NeonGlassStyle.icon_tool_btn(qt[1] as StringName, str(qt[2]), _current_tool == tid, NeonPalette.UI_TEXT, func() -> void: _on_tool_pressed(tid), Vector2(20.0, 17.0))
		)


func _rebuild_sidebar() -> void:
	for c: Node in _sidebar_col.get_children():
		c.queue_free()
	for s: Array in SIDEBAR_SPECS:
		var tid: StringName = s[0]
		_sidebar_col.add_child(
			NeonGlassStyle.sidebar_btn(s[1] as StringName, str(s[2]), _current_tool == tid, func() -> void: _on_tool_pressed(tid), 110.0)
		)


func _rebuild_view_btns() -> void:
	for c: Node in _view_row.get_children():
		c.queue_free()
	_view_row.add_child(NeonGlassStyle.icon_tool_btn(&"grid_all", "Raster an/aus (G)", false, NeonPalette.NEON_CYAN if _grid_on else NeonPalette.UI_TEXT_DIM, _toggle_grid, Vector2(18.0, 17.0)))
	_view_row.add_child(NeonGlassStyle.icon_tool_btn(&"rotate", "Kamera 45° drehen (Q/E)", false, NeonPalette.UI_TEXT, func() -> void: camera_turn_pressed.emit(45.0), Vector2(18.0, 17.0)))
	_view_row.add_child(NeonGlassStyle.icon_tool_btn(&"layers", "Viertel-Ansicht (V)", false, NeonPalette.NEON_CYAN, areas_toggled.emit, Vector2(18.0, 17.0)))
	_view_row.add_child(NeonGlassStyle.icon_tool_btn(&"map", "2D-Stadtplan (Tab)", false, NeonPalette.UI_TEXT, plan_toggled.emit, Vector2(18.0, 17.0)))
	_save = NeonGlassStyle.icon_tool_btn(&"save", "Karte speichern (Strg+S)", false, NeonPalette.NEON_PINK if _dirty else NeonPalette.NEON_CYAN, save_pressed.emit, Vector2(18.0, 17.0))
	_view_row.add_child(_save)


func _toggle_grid() -> void:
	_grid_on = not _grid_on
	overlay_toggled.emit(_grid_on)
	_rebuild_view_btns()


func _sync_detail() -> void:
	if _detail_title == null:
		return
	for s: Array in SIDEBAR_SPECS:
		if s[0] == _current_tool:
			_detail_title.text = str(s[2])
			_detail_desc.text = str(s[3])
			break
	_detail_thumb.texture = _thumb_for_tool(_current_tool)
	_render_tool_cards()


func _thumb_for_tool(id: StringName) -> Texture2D:
	match id:
		&"terrain":
			return CatalogThumbs.terrain(0)
		&"street":
			return CatalogThumbs.road("stadt")
		&"district":
			return CatalogThumbs.district("mitte")
		&"house":
			var b := CatalogThumbs.all_buildings()
			return load(str(b[0][3])) as Texture2D if not b.is_empty() and ResourceLoader.exists(str(b[0][3])) else null
		&"green":
			var g := CatalogThumbs.all_greenery()
			return load(str(g[0][3])) as Texture2D if not g.is_empty() and ResourceLoader.exists(str(g[0][3])) else null
		_:
			return CatalogThumbs.utility(String(id))


func _render_tool_cards() -> void:
	if _card_row == null:
		return
	for c: Node in _card_row.get_children():
		c.queue_free()
	var items := _items_for(_current_tool)
	_cards_wrap.visible = _current_tool in [&"house", &"green", &"street", &"district"]
	if not _cards_wrap.visible:
		return
	for raw: Variant in items.slice(0, 36):
		var it := raw as Dictionary
		var key := str(it["key"])
		var title := str(it["name"])
		var tex: Texture2D = it["tex"] as Texture2D if it.has("tex") else (load(str(it["tex_path"])) as Texture2D if it.has("tex_path") and ResourceLoader.exists(str(it["tex_path"])) else null)
		var card := NeonGlassStyle.item_card(
			title, "", tex, null, _active_key == key, false,
			func() -> void:
				_active_key = key
				_detail_thumb.texture = tex
				catalog_item_chosen.emit(_current_tool, key)
				_render_tool_cards(),
			Callable()
		)
		card.custom_minimum_size = Vector2(54.0, 44.0)
		_card_row.add_child(card)


func _items_for(cid: StringName) -> Array:
	if _items_cache.has(cid):
		return _items_cache[cid] as Array
	var out: Array = []
	match cid:
		&"house":
			for e: Array in CatalogThumbs.all_buildings():
				out.append({"name": str(e[0]), "key": str(e[2]), "tex_path": str(e[3])})
		&"green":
			for e: Array in CatalogThumbs.all_greenery():
				out.append({"name": str(e[0]), "key": str(e[2]), "tex_path": str(e[3])})
		&"street":
			for t: Array in RoadRules.TYPES:
				var cls := str(t[0])
				out.append({"name": str(t[1]), "key": cls, "tex": CatalogThumbs.road(cls)})
		&"district":
			for q: String in HouseCatalog.quarters():
				out.append({"name": q.capitalize(), "key": q, "tex": CatalogThumbs.district(q)})
	_items_cache[cid] = out
	return out


func _on_tool_pressed(id: StringName) -> void:
	set_tool(id)
	if id != &"house":
		tools.show_thumb(null)
	tool_selected.emit(id)


func set_status(text: String) -> void:
	if _status_lbl != null:
		_status_lbl.text = text


func current_tool() -> StringName:
	return _current_tool


func set_tool(id: StringName) -> void:
	_current_tool = id
	if id in [&"terrain", &"house", &"district", &"street", &"green"]:
		_active_top = id
	else:
		_active_top = &"map"
	var b := get_tool_button(id)
	if b != null:
		b.button_pressed = true
	_rebuild_top_tabs()
	_rebuild_quick_tools()
	_rebuild_sidebar()
	_sync_detail()
	tools.show_help(id, tool_name(id))


func get_tool_button(id: StringName) -> Button:
	return _tool_buttons.get(id) as Button


func tool_name(id: StringName) -> String:
	for t: Array in TOOLS:
		if t[0] == id:
			return str(t[1])
	return str(id)


func set_dirty(dirty: bool) -> void:
	_dirty = dirty
	if _save != null:
		_save.modulate = NeonPalette.NEON_PINK if dirty else Color.WHITE


func set_history(can_undo: bool, can_redo: bool) -> void:
	_can_undo = can_undo
	_can_redo = can_redo
	if _undo != null:
		_undo.disabled = not can_undo
	if _redo != null:
		_redo.disabled = not can_redo


func add_extra(node: Control) -> void:
	if node is BudgetBar:
		node.visible = false
		add_child(node)
		return
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if node is FlowContainer:
		(node as FlowContainer).alignment = FlowContainer.ALIGNMENT_BEGIN
		node.add_theme_constant_override("v_separation", 2)
	_sub_row.add_child(node)
