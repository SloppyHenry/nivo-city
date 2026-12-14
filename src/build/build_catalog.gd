class_name BuildCatalog
extends Control
## 2-panel Neon-Voxel build catalog ("BAUEN & INFRASTRUKTUR") matching neonpixel-hud.py:
## dual-neon header, flat color-coded sidebar, sub-group filter bar, 4x2 thumbnail grid
## covering ALL buildings (142), greenery/trees (70), roads (10), districts & terrain brushes,
## and a detached Cyan/Pink detail panel with a Neon-Pink PLATZIEREN button.

signal tool_chosen(id: StringName)
signal item_chosen(tool_id: StringName, item_key: String)
signal closed

const MAIN_W := 364.0
const DETAIL_W := 156.0
const PANEL_H := 234.0
const SIDEBAR_W := 84.0
const PAGE_SIZE := 8

var _tools: Array = []
var _cat_buttons: Dictionary = {}
var _current_cat: StringName = &"house"
var _all_cat_items: Array = []
var _filtered_items: Array = []
var _active_group: String = "Alle"
var _selected_idx: int = 0
var _page: int = 0
var _filter_row: HBoxContainer
var _grid: GridContainer
var _page_dots: HBoxContainer
var _page_lbl: Label
var _det_thumb: TextureRect
var _det_title: Label
var _det_desc: Label
var _det_specs: VBoxContainer
var _det_checks: VBoxContainer


func _init(tools: Array) -> void:
	_tools = tools
	name = "BuildCatalog"
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 24.0
	center.offset_bottom = -30.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.custom_minimum_size = Vector2(MAIN_W + DETAIL_W + 8.0, PANEL_H)
	center.add_child(row)
	_build_main_panel(row)
	_build_detail_panel(row)
	select_category(_current_cat)


func _build_main_panel(parent: HBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(MAIN_W, PANEL_H)
	panel.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.NIGHT_SKY, NeonPalette.NEON_VIOLET, 0.0)
	)
	parent.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	panel.add_child(vbox)
	vbox.add_child(NeonHudStyle.dual_top_bar(NeonPalette.NEON_PINK, NeonPalette.NEON_CYAN))
	_build_header(vbox)
	vbox.add_child(NeonHudStyle.hline(NeonPalette.NEON_VIOLET))
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	vbox.add_child(body)
	_build_sidebar(body)
	var vline := ColorRect.new()
	vline.color = NeonPalette.SIDEWALK_JOINT
	vline.custom_minimum_size.x = 1.0
	body.add_child(vline)
	_build_grid_area(body)


func _build_header(parent: VBoxContainer) -> void:
	var m := _margin(parent, 6, 6, 4, 4)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 5)
	m.add_child(hdr)
	hdr.add_child(PixelIcon.new(&"hammer", NeonPalette.NEON_PINK, 9.0))
	var title := _lbl(hdr, "BAUEN & INFRASTRUKTUR", 6, NeonPalette.NEON_CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var x_btn := Button.new()
	x_btn.text = "X"
	x_btn.focus_mode = Control.FOCUS_NONE
	x_btn.add_theme_font_size_override("font_size", 6)
	x_btn.add_theme_color_override("font_color", NeonPalette.NEON_PINK)
	x_btn.add_theme_stylebox_override("normal", NeonHudStyle.flat_box(Color.TRANSPARENT, 1.0))
	x_btn.add_theme_stylebox_override("hover", NeonHudStyle.flat_box(NeonPalette.SIDEWALK, 1.0))
	x_btn.pressed.connect(hide_catalog)
	hdr.add_child(x_btn)


func _build_sidebar(parent: HBoxContainer) -> void:
	var m := _margin(parent, 4, 4, 5, 4)
	m.custom_minimum_size.x = SIDEBAR_W
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	m.add_child(col)
	var group := ButtonGroup.new()
	for t: Array in _tools:
		var id: StringName = t[0]
		var col_ic: Color = NeonHudStyle.TOOL_COLORS.get(id, NeonPalette.NEON_CYAN)
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 16.0
		b.add_theme_stylebox_override("normal", NeonHudStyle.flat_box(Color.TRANSPARENT, 2.0))
		b.add_theme_stylebox_override("hover", NeonHudStyle.flat_box(NeonPalette.ASPHALT, 2.0))
		var act := NeonHudStyle.panel(NeonHudStyle.active_magenta(), NeonPalette.NEON_PINK, 2.0)
		b.add_theme_stylebox_override("pressed", act)
		b.add_theme_stylebox_override("hover_pressed", act)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 4)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_child(row)
		var ic := PixelIcon.new(id, col_ic, 7.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var lbl := _lbl(row, str(t[1]).to_upper(), 5, NeonPalette.UI_TEXT_DIM)
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(func() -> void: select_category(id))
		col.add_child(b)
		_cat_buttons[id] = [b, lbl]


func _build_grid_area(parent: HBoxContainer) -> void:
	var m := _margin(parent, 5, 5, 4, 3)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	m.add_child(col)
	var fscroll := ScrollContainer.new()
	fscroll.custom_minimum_size.y = 14.0
	fscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	col.add_child(fscroll)
	_filter_row = HBoxContainer.new()
	_filter_row.add_theme_constant_override("separation", 3)
	fscroll.add_child(_filter_row)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	col.add_child(_grid)
	var pager := HBoxContainer.new()
	pager.alignment = BoxContainer.ALIGNMENT_CENTER
	pager.add_theme_constant_override("separation", 4)
	col.add_child(pager)
	_page_btn(pager, "<", -1)
	_page_dots = HBoxContainer.new()
	_page_dots.add_theme_constant_override("separation", 3)
	pager.add_child(_page_dots)
	_page_lbl = _lbl(pager, "", 5, NeonPalette.UI_TEXT_DIM)
	_page_btn(pager, ">", 1)


func _build_detail_panel(parent: HBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(DETAIL_W, PANEL_H)
	panel.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.NIGHT_SKY, NeonPalette.NEON_CYAN, 0.0)
	)
	parent.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	panel.add_child(outer)
	outer.add_child(NeonHudStyle.dual_top_bar(NeonPalette.NEON_PINK, NeonPalette.NEON_PINK))
	var m := _margin(outer, 6, 6, 6, 6)
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	m.add_child(vbox)
	var stage := PanelContainer.new()
	stage.custom_minimum_size.y = 70.0
	stage.add_theme_stylebox_override(
		"panel", NeonHudStyle.panel(NeonPalette.SIGN_PANEL, NeonPalette.SIDEWALK_JOINT, 3.0)
	)
	vbox.add_child(stage)
	_det_thumb = TextureRect.new()
	_det_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_det_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stage.add_child(_det_thumb)
	_det_title = _lbl(vbox, "", 6, NeonPalette.NEON_CYAN)
	_det_desc = _lbl(vbox, "", 5, NeonPalette.UI_TEXT_DIM)
	_det_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_det_specs = VBoxContainer.new()
	_det_specs.add_theme_constant_override("separation", 2)
	vbox.add_child(_det_specs)
	vbox.add_child(NeonHudStyle.hline(NeonPalette.NEON_VIOLET))
	_lbl(vbox, "EIGENSCHAFTEN", 5, NeonPalette.NEON_VIOLET)
	_det_checks = VBoxContainer.new()
	_det_checks.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_det_checks.add_theme_constant_override("separation", 2)
	vbox.add_child(_det_checks)
	var cta := Button.new()
	cta.text = "PLATZIEREN"
	cta.focus_mode = Control.FOCUS_NONE
	cta.custom_minimum_size.y = 18.0
	cta.add_theme_font_size_override("font_size", 6)
	cta.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	cta.add_theme_stylebox_override(
		"normal", NeonHudStyle.panel(NeonHudStyle.cta_magenta(), NeonPalette.NEON_PINK, 2.0)
	)
	cta.add_theme_stylebox_override(
		"hover", NeonHudStyle.panel(NeonPalette.NEON_PINK, NeonPalette.UI_TEXT, 2.0)
	)
	cta.pressed.connect(_on_place)
	vbox.add_child(cta)


func select_category(id: StringName) -> void:
	_current_cat = id
	_active_group = "Alle"
	_page = 0
	_selected_idx = 0
	for k: StringName in _cat_buttons:
		var pair: Array = _cat_buttons[k]
		var on := k == id
		(pair[0] as Button).button_pressed = on
		(pair[1] as Label).add_theme_color_override(
			"font_color", NeonPalette.UI_TEXT if on else NeonPalette.UI_TEXT_DIM
		)
	_all_cat_items = _build_items(id)
	_render_filters()
	_apply_filter("Alle")


func _build_items(id: StringName) -> Array:
	var out: Array = []
	match id:
		&"house":
			for e: Array in CatalogThumbs.all_buildings():
				out.append(
					{
						"name": e[0],
						"group": e[1],
						"key": e[2],
						"tex_path": e[3],
						"desc": "Viertel: %s" % e[1]
					}
				)
		&"green":
			for e: Array in CatalogThumbs.all_greenery():
				out.append(
					{
						"name": e[0],
						"group": e[1],
						"key": e[2],
						"tex_path": e[3],
						"desc": "Kategorie: %s" % e[1]
					}
				)
		&"street":
			for t: Array in RoadRules.TYPES:
				var cls := str(t[0])
				out.append(
					{
						"name": str(t[1]),
						"group": "Straßen",
						"key": cls,
						"tex": CatalogThumbs.road(cls),
						"desc": "Straßentyp: %s" % cls
					}
				)
		&"district":
			for q: String in HouseCatalog.quarters():
				var cap := q.capitalize()
				out.append(
					{
						"name": cap,
						"group": "Viertel",
						"key": q,
						"tex": CatalogThumbs.district(q),
						"desc": "Füllt Blöcke im Stil %s" % cap
					}
				)
		&"terrain":
			for i: int in TerrainBrush.NAMES.size():
				var n := TerrainBrush.NAMES[i]
				out.append(
					{
						"name": n,
						"group": "Pinsel",
						"key": str(i),
						"tex": CatalogThumbs.terrain(i),
						"desc": "Gelände-Werkzeug: %s" % n
					}
				)
		&"start":
			out.append(
				{
					"name": "Auto-Start",
					"group": "Start",
					"key": "start",
					"tex": CatalogThumbs.utility("start"),
					"desc": "Startpunkt im Spielmodus (B)"
				}
			)
		&"demolish":
			out.append(
				{
					"name": "Abreißen",
					"group": "Abriss",
					"key": "demolish",
					"tex": CatalogThumbs.utility("demolish"),
					"desc": "Gebäude oder Block entfernen"
				}
			)
		_:
			out.append(
				{
					"name": "Auswählen",
					"group": "Auswahl",
					"key": "select",
					"tex": CatalogThumbs.utility("select"),
					"desc": "Objekt in der Welt prüfen"
				}
			)
	return out


func _render_filters() -> void:
	for c: Node in _filter_row.get_children():
		c.queue_free()
	var groups: Array[String] = ["Alle"]
	for it: Dictionary in _all_cat_items:
		var g := str(it["group"])
		if not groups.has(g):
			groups.append(g)
	_filter_row.get_parent().visible = groups.size() > 2
	for g: String in groups:
		var on := g == _active_group
		var b := Button.new()
		b.text = g
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 5)
		b.add_theme_color_override(
			"font_color", NeonPalette.NEON_CYAN if on else NeonPalette.UI_TEXT_DIM
		)
		b.add_theme_stylebox_override(
			"normal",
			NeonHudStyle.panel(
				NeonPalette.SIDEWALK if on else NeonPalette.ASPHALT,
				NeonPalette.NEON_CYAN if on else NeonPalette.CURB,
				2.0
			)
		)
		b.pressed.connect(func() -> void: _apply_filter(g))
		_filter_row.add_child(b)


func _apply_filter(grp: String) -> void:
	_active_group = grp
	_page = 0
	_selected_idx = 0
	_filtered_items = []
	for it: Dictionary in _all_cat_items:
		if grp == "Alle" or str(it["group"]) == grp:
			_filtered_items.append(it)
	_render_filters()
	_render_grid()
	_update_detail()


func _render_grid() -> void:
	for c: Node in _grid.get_children():
		c.queue_free()
	var start := _page * PAGE_SIZE
	var end := mini(start + PAGE_SIZE, _filtered_items.size())
	for i: int in range(start, end):
		_grid.add_child(_make_card(i, _filtered_items[i] as Dictionary))
	for c: Node in _page_dots.get_children():
		c.queue_free()
	var pages := maxi(1, ceili(float(_filtered_items.size()) / float(PAGE_SIZE)))
	var max_dots := mini(pages, 8)
	for p: int in max_dots:
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(4.0, 4.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = NeonPalette.NEON_PINK if p == (_page % max_dots) else NeonPalette.SIDEWALK_JOINT
		_page_dots.add_child(dot)
	_page_lbl.text = "%d/%d (%d)" % [_page + 1, pages, _filtered_items.size()]


func _make_card(idx: int, item: Dictionary) -> Button:
	var active := idx == _selected_idx
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(58.0, 70.0)
	b.add_theme_stylebox_override(
		"normal",
		NeonHudStyle.panel(
			NeonPalette.SIDEWALK if active else NeonPalette.ASPHALT,
			NeonPalette.NEON_CYAN if active else NeonPalette.SIDEWALK_JOINT,
			2.0
		)
	)
	b.add_theme_stylebox_override(
		"hover", NeonHudStyle.panel(NeonPalette.SIDEWALK, NeonPalette.NEON_CYAN, 2.0)
	)
	var m := _margin(b, 3, 3, 3, 2)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	m.add_child(col)
	var tr := TextureRect.new()
	tr.texture = _tex_of(item)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(tr)
	var lbl := _lbl(
		col, str(item["name"]), 5, NeonPalette.NEON_CYAN if active else NeonPalette.UI_TEXT_DIM
	)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.pressed.connect(func() -> void: _pick(idx))
	return b


func _tex_of(item: Dictionary) -> Texture2D:
	if item.has("tex") and item["tex"] != null:
		return item["tex"] as Texture2D
	if item.has("tex_path"):
		return load(str(item["tex_path"])) as Texture2D
	return null


func _pick(idx: int) -> void:
	_selected_idx = idx
	_render_grid()
	_update_detail()


func _turn_page(dir: int) -> void:
	var pages := maxi(1, ceili(float(_filtered_items.size()) / float(PAGE_SIZE)))
	_page = wrapi(_page + dir, 0, pages)
	_selected_idx = _page * PAGE_SIZE
	_render_grid()
	_update_detail()


func _update_detail() -> void:
	if _filtered_items.is_empty() or _det_title == null:
		return
	var item: Dictionary = _filtered_items[clampi(_selected_idx, 0, _filtered_items.size() - 1)]
	_det_title.text = str(item["name"]).to_upper()
	_det_desc.text = str(item["desc"])
	_det_thumb.texture = _tex_of(item)
	for n: Node in _det_specs.get_children():
		n.queue_free()
	for n: Node in _det_checks.get_children():
		n.queue_free()
	_spec_row(_det_specs, &"hammer", NeonPalette.NEON_PINK, "Bereich", _cat_label(_current_cat))
	_spec_row(_det_specs, &"grid", NeonPalette.NEON_CYAN, "Gruppe", str(item["group"]))
	_check_row(_det_checks, &"street", NeonPalette.NEON_PINK, "Snapping aktiv")
	_check_row(_det_checks, &"check", NeonPalette.NEON_CYAN, "Undo (Strg+Z)")


func _spec_row(parent: Node, ic: StringName, col: Color, k: String, v: String) -> void:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	r.add_child(PixelIcon.new(ic, col, 6.0))
	var kl := _lbl(r, k, 5, NeonPalette.UI_TEXT_DIM)
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl(r, v, 5, NeonPalette.UI_TEXT)
	parent.add_child(r)


func _check_row(parent: Node, ic: StringName, col: Color, label: String) -> void:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	r.add_child(PixelIcon.new(ic, col, 6.0))
	var l := _lbl(r, label, 5, NeonPalette.UI_TEXT_DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(PixelIcon.new(&"check", NeonPalette.NEON_GREEN, 6.0))
	parent.add_child(r)


func open_for(id: StringName) -> void:
	select_category(id)
	visible = true


func hide_catalog() -> void:
	visible = false
	closed.emit()


func _on_place() -> void:
	visible = false
	tool_chosen.emit(_current_cat)
	if not _filtered_items.is_empty():
		var item: Dictionary = _filtered_items[clampi(_selected_idx, 0, _filtered_items.size() - 1)]
		item_chosen.emit(_current_cat, str(item["key"]))


func _page_btn(parent: Node, txt: String, dir: int) -> void:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 6)
	b.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
	b.add_theme_stylebox_override("normal", NeonHudStyle.flat_box(Color.TRANSPARENT, 1.0))
	b.pressed.connect(func() -> void: _turn_page(dir))
	parent.add_child(b)


func _cat_label(id: StringName) -> String:
	for t: Array in _tools:
		if t[0] == id:
			return str(t[1])
	return str(id)


func _margin(parent: Node, l: int, r: int, t: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_bottom", b)
	parent.add_child(m)
	return m


func _lbl(parent: Node, txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l
