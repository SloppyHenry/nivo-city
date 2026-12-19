class_name HomeEditorUi
extends Control
## Neon-Glassmorphism furnishing HUD matching the Nivo City 1:1 reference layout:
## floating 4-pill top bar, top-right camera pill, left category sidebar,
## wide lower catalog with sub-category tabs, live search & favorite hearts,
## floating color-zone bar, and bottom 3-pill strip (cost, standalone tools, hotkeys).

signal item_selected(teil: String)
signal surface_selected(surface_id: String)
signal color_selected(farbe: String)
signal grid_toggled(on: bool)
signal wall_view_cycled
signal wall_tool_selected(mode: String, door_id: String)
signal zoom_stepped(delta: int)
signal camera_turn_pressed(delta_deg: float)
signal camera_reset_pressed
signal rotate_pressed
signal sell_pressed
signal close_pressed

const THUMB_DIR := "res://assets/textures/furniture_thumbs/%s.png"
const SIDEBAR_CATS: Array = [
	["moebel", &"sofa", "Möbel"],
	["neon_space", &"sparkle", "Neon Space"],
	["deko", &"picture", "Dekoration"],
	["pflanzen", &"leaf", "Pflanzen"],
	["licht", &"bulb", "Beleuchtung"],
	["wand", &"wall", "Wände & Türen"],
	["boden", &"floor", "Böden"],
	["sonstiges", &"box", "Sonstiges"],
]
const SUB_LABELS: Dictionary = {
	"": "Alle",
	"fav": "Favoriten",
	"oberflaechen": "Tapeten / Böden",
	"tueren": "Türen",
	"fenster": "Fenster",
	"sofa": "Sitzmöbel",
	"bett": "Betten",
	"tisch": "Tische",
	"regal": "Regale",
	"kommode": "Schränke",
	"buero": "Büro",
	"pc": "Gaming & PC",
	"lampe": "Lampen",
	"kueche": "Küche",
	"bad": "Bad",
	"pflanze": "Pflanzen",
	"kunst": "Bilder & Kunst",
	"deko": "Deko",
	"neon_space": "Neon Space",
	"architektur": "Architektur",
	"schrott": "Spilunke",
	"muelleimer": "Sonstiges",
}

var _catalog: Dictionary = {}
var _tab := "moebel"
var _sub := ""
var _query := ""
var _active_item := ""
var _wall_mode := ""
var _wall_door := ""
var _active_color := "standard"
var _grid_on := true
var _has_piece := false
var _favs: Dictionary = {}
var _wall_pct := 100
var _toast_time := 0.0

var _top: Dictionary = {}
var _wall_nav_lbl: Label
var _sidebar_col: VBoxContainer
var _cat_shell: Dictionary = {}
var _bottom: Dictionary = {}
var _color_strip: PanelContainer
var _color_row: HBoxContainer
var _toast_panel: PanelContainer
var _toast_lbl: Label


func _ready() -> void:
	name = "HomeEditorUi"
	theme = UiTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catalog = HomeRules.catalog()
	_build_top()
	_build_camera_pill()
	_sidebar_col = NeonGlassStyle.build_sidebar(self)
	_cat_shell = NeonGlassStyle.build_catalog_shell(self)
	(_cat_shell["search"] as LineEdit).text_changed.connect(_on_search)
	_build_color_pill()
	_bottom = NeonGlassStyle.build_bottom_chrome(
		self,
		"Baukosten",
		[["Klick", "Platzieren"], ["R", "Drehen"], ["Entf", "Entfernen"], ["Esc", "Zurück"]],
		[["A", "Platzieren"], ["X", "Drehen"], ["Y", "Entfernen"], ["B", "Zurück"]]
	)
	_build_toast()
	_rebuild_sidebar()
	_rebuild_tools()
	_select_tab("moebel")


func _process(delta: float) -> void:
	_show_clock()
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0 and _toast_panel != null:
			_toast_panel.visible = false


## Game time and date as in the HUD ([HudView]).
func _show_clock() -> void:
	if _top.is_empty():
		return
	var info := HudView.current_info(get_tree())
	if not info.get("shown", false):
		return
	(_top["time_lbl"] as Label).text = str(info["clock"])
	(_top["date_lbl"] as Label).text = str(info["date"])


func set_status(cash: int, room_name: String, count: int) -> void:
	if _top.is_empty():
		return
	(_top["sub_lbl"] as Label).text = room_name
	(_top["cash_lbl"] as Label).text = UiFormat.money(cash)
	(_top["delta_lbl"] as Label).text = "Wohnungs-Budget"
	(_top["stat_lbl"] as Label).text = str(count)
	(_top["stat_sub"] as Label).text = "Möbelstücke"


func set_wall_view_label(pct: int) -> void:
	_wall_pct = pct
	if _wall_nav_lbl != null:
		_wall_nav_lbl.text = "Wände %d%%" % pct


func set_selection(has_piece: bool, farbe: String = "standard", teil: String = "") -> void:
	_has_piece = has_piece
	_active_color = farbe
	if not teil.is_empty():
		_active_item = teil
	if _color_strip != null:
		_color_strip.visible = has_piece or (not _active_item.is_empty() and _wall_mode.is_empty())
	_refresh_colors()
	_rebuild_tools()


func show_toast(text: String, is_error: bool = false) -> void:
	if _toast_lbl == null or text.is_empty():
		return
	_toast_lbl.text = text
	_toast_lbl.add_theme_color_override(
		"font_color", NeonPalette.SIGNAL_RED if is_error else NeonPalette.NEON_GREEN
	)
	_toast_panel.visible = true
	_toast_time = 3.0


func _build_top() -> void:
	var nav_items: Array = [
		[&"home", "Einrichten", true, Callable()],
		[&"layers", "Wände 100%", false, wall_view_cycled.emit],
		[&"chevron_l", "Zurück", false, close_pressed.emit],
	]
	_top = NeonGlassStyle.build_top_bar(self, "Einrichtungsmodus", nav_items)
	var nav_row := _top["nav_row"] as HBoxContainer
	if nav_row.get_child_count() >= 2:
		var lbls := nav_row.get_child(1).find_children("*", "Label", true, false)
		if not lbls.is_empty():
			_wall_nav_lbl = lbls[0] as Label


func _build_camera_pill() -> void:
	NeonGlassStyle.build_camera_pill(
		self,
		[
			[
				&"rotate",
				"Kamera 90° drehen (Q / E)",
				false,
				func() -> void: camera_turn_pressed.emit(90.0)
			],
			[&"move", "Kamera zentrieren", false, camera_reset_pressed.emit],
			[&"zoom_in", "Reinzoomen (+ / Mausrad)", false, func() -> void: zoom_stepped.emit(-1)],
			[&"zoom_out", "Rauszoomen (− / Mausrad)", false, func() -> void: zoom_stepped.emit(1)],
		]
	)


func _build_color_pill() -> void:
	_color_strip = PanelContainer.new()
	_color_strip.visible = false
	_color_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_color_strip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_color_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_color_strip.offset_right = -10.0
	_color_strip.offset_bottom = -146.0
	_color_strip.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_VIOLET, 0.45), 8, 6.0, 3.0, 0.86, 0.2)
	)
	add_child(_color_strip)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	_color_strip.add_child(h)
	NeonGlassStyle.lbl(h, "Farbe", 6, NeonPalette.UI_TEXT, true).size_flags_vertical = (
		Control.SIZE_SHRINK_CENTER
	)
	_color_row = HBoxContainer.new()
	_color_row.add_theme_constant_override("separation", 3)
	h.add_child(_color_row)


func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.offset_top = 36.0
	_toast_panel.add_theme_stylebox_override(
		"panel", NeonGlassStyle.glass(Color(NeonPalette.NEON_CYAN, 0.5), 7, 8.0, 3.0, 0.9)
	)
	add_child(_toast_panel)
	_toast_lbl = NeonGlassStyle.lbl(_toast_panel, "", 6, NeonPalette.NEON_GREEN, true)


func _rebuild_sidebar() -> void:
	for c: Node in _sidebar_col.get_children():
		c.queue_free()
	for cat: Array in SIDEBAR_CATS:
		var cid := str(cat[0])
		_sidebar_col.add_child(
			NeonGlassStyle.sidebar_btn(
				cat[1] as StringName, str(cat[2]), _tab == cid, func() -> void: _select_tab(cid)
			)
		)


func _rebuild_tools() -> void:
	var row := _bottom["tool_row"] as HBoxContainer
	for c: Node in row.get_children():
		c.queue_free()
	var is_select := _wall_mode.is_empty() and _active_item.is_empty()
	var tools: Array = [
		[&"cursor", "Auswählen / Bewegen", is_select, func() -> void: _pick_tool("select")],
		[
			&"wall",
			"Hohe Wand ziehen (%s/m)" % UiFormat.money(25),
			_wall_mode == "voll",
			func() -> void: _pick_tool("voll")
		],
		[
			&"half_wall",
			"Halbhohe Wand ziehen (%s/m)" % UiFormat.money(15),
			_wall_mode == "halb",
			func() -> void: _pick_tool("halb")
		],
		[&"rotate", "Objekt drehen (R)", false, rotate_pressed.emit],
		[
			&"trash",
			"Wand abreißen / Ausgewähltes entfernen (Entf)",
			_wall_mode == "abriss",
			_on_trash_tool
		],
		[&"layers", "Raster an/aus (G)", _grid_on, _toggle_grid],
	]
	for t: Array in tools:
		row.add_child(
			NeonGlassStyle.icon_tool_btn(
				t[0] as StringName,
				str(t[1]),
				bool(t[2]),
				NeonPalette.UI_TEXT,
				t[3] as Callable,
				Vector2(24.0, 21.0),
				NeonPalette.NEON_VIOLET,
				true
			)
		)


func _on_trash_tool() -> void:
	if _has_piece:
		sell_pressed.emit()
	else:
		_pick_tool("abriss")


func _toggle_grid() -> void:
	_grid_on = not _grid_on
	grid_toggled.emit(_grid_on)
	_rebuild_tools()


func _pick_tool(tid: String) -> void:
	_active_item = ""
	_wall_door = ""
	item_selected.emit("")
	_color_strip.visible = false
	if tid == "select":
		_wall_mode = ""
		_set_cost(UiFormat.money(0))
		wall_tool_selected.emit("", "")
	else:
		_wall_mode = tid
		_set_cost(
			(
				"%s/m" % UiFormat.money(25)
				if tid == "voll"
				else ("%s/m" % UiFormat.money(15) if tid == "halb" else UiFormat.money(10))
			)
		)
		wall_tool_selected.emit(tid, "")
	_rebuild_tools()
	_render_cards()


func _select_tab(id: String) -> void:
	_tab = id
	_sub = ""
	_wall_mode = ""
	_wall_door = ""
	wall_tool_selected.emit("", "")
	_rebuild_sidebar()
	_rebuild_tools()
	_refresh_sub_tabs()
	_render_cards()


func _on_search(text: String) -> void:
	_query = text.strip_edges().to_lower()
	_render_cards()


static func _item_bucket(m: Dictionary) -> Array[String]:
	var mid := str(m.get("id", ""))
	var sg := str(m.get("untergruppe", ""))
	if mid.begins_with("tuer_"):
		return ["wand", "tueren"]
	if mid.begins_with("fenster_"):
		return ["wand", "fenster"]
	if sg == "pflanze":
		return ["pflanzen", "pflanze"]
	if sg == "lampe":
		return ["licht", "lampe"]
	return [str(m.get("kategorie", "")), sg]


func _refresh_sub_tabs() -> void:
	var row := _cat_shell["sub_row"] as HBoxContainer
	for c: Node in row.get_children():
		c.queue_free()
	var counts: Dictionary = {}
	var total := 0
	var fav_n := 0
	if _tab == "wand" or _tab == "boden":
		var surf_n := 0
		for surf: Variant in _catalog.get("oberflaechen", []):
			if str((surf as Dictionary).get("art", "")) == _tab:
				surf_n += 1
		if surf_n > 0:
			counts["oberflaechen"] = surf_n
			total += surf_n
	for item: Variant in _catalog.get("moebel", []):
		var m := item as Dictionary
		var b := _item_bucket(m)
		if b[0] != _tab:
			continue
		counts[b[1]] = int(counts.get(b[1], 0)) + 1
		total += 1
		if _favs.has(str(m.get("id", ""))):
			fav_n += 1
	row.add_child(
		NeonGlassStyle.sub_tab(
			&"grid_all", "Alle (%d)" % total, _sub == "", func() -> void: _pick_sub("")
		)
	)
	if fav_n > 0:
		row.add_child(
			NeonGlassStyle.sub_tab(
				&"heart_fill",
				"Favoriten (%d)" % fav_n,
				_sub == "fav",
				func() -> void: _pick_sub("fav")
			)
		)
	var keys: Array = counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(counts[a]) > int(counts[b]))
	for sg: String in keys:
		var lbl := (
			"Tapeten"
			if (sg == "oberflaechen" and _tab == "wand")
			else ("Böden" if sg == "oberflaechen" else str(SUB_LABELS.get(sg, sg.capitalize())))
		)
		row.add_child(
			NeonGlassStyle.sub_tab(
				_sub_icon(sg),
				"%s (%d)" % [lbl, int(counts[sg])],
				_sub == sg,
				func() -> void: _pick_sub(sg)
			)
		)


func _pick_sub(sg: String) -> void:
	_sub = sg
	_refresh_sub_tabs()
	_render_cards()


static func _sub_icon(sg: String) -> StringName:
	match sg:
		"tueren", "fenster":
			return &"door"
		"sofa", "bett", "tisch", "regal", "kommode":
			return &"sofa"
		"lampe":
			return &"bulb"
		"pflanze":
			return &"leaf"
		"kunst", "deko":
			return &"picture"
		"oberflaechen":
			return &"floor"
		_:
			return &"box"


func _render_cards() -> void:
	var row := _cat_shell["card_row"] as HBoxContainer
	for c: Node in row.get_children():
		c.queue_free()
	if (_tab == "wand" or _tab == "boden") and (_sub.is_empty() or _sub == "oberflaechen"):
		for surf: Variant in _catalog.get("oberflaechen", []):
			var s := surf as Dictionary
			if str(s.get("art", "")) != _tab:
				continue
			if not _matches_query(str(s["name"]), str(s["id"])):
				continue
			var sid := str(s["id"])
			var col: Color = (HomeFurnishing.SURFACES.get(sid, [NeonPalette.STONE, 0.8]) as Array)[0]
			var price := int(s["preis"])
			var ptxt := UiFormat.free_label() if price == 0 else UiFormat.money(price)
			row.add_child(
				NeonGlassStyle.item_card(
					str(s["name"]),
					ptxt,
					null,
					col,
					false,
					false,
					func() -> void: _pick_surface(sid, ptxt),
					Callable()
				)
			)
	if _sub == "oberflaechen":
		return
	for item: Variant in _catalog.get("moebel", []):
		var m := item as Dictionary
		var id := str(m["id"])
		var b := _item_bucket(m)
		if _query.is_empty() and b[0] != _tab:
			continue
		if _sub == "fav" and not _favs.has(id):
			continue
		if not _sub.is_empty() and _sub != "fav" and b[1] != _sub:
			continue
		if not _matches_query(str(m["name"]), id):
			continue
		var tex: Texture2D = (
			load(THUMB_DIR % id) as Texture2D if ResourceLoader.exists(THUMB_DIR % id) else null
		)
		var is_open := id.begins_with("tuer_") or id.begins_with("fenster_")
		var active := (
			(_wall_door == id) if is_open else (_active_item == id and _wall_mode.is_empty())
		)
		var ptxt := (
			(
				"%s/m" % UiFormat.money(45)
				if id.begins_with("tuer_")
				else "%s/m" % UiFormat.money(40)
			)
			if is_open
			else UiFormat.money(int(m["preis"]))
		)
		var pick := (
			(func() -> void:
				_pick_opening("tuer" if id.begins_with("tuer_") else "fenster", id, ptxt))
			if is_open
			else (func() -> void: _pick_item(id, ptxt))
		)
		row.add_child(
			NeonGlassStyle.item_card(
				str(m["name"]),
				ptxt,
				tex,
				null,
				active,
				_favs.has(id),
				pick,
				func() -> void: _toggle_fav(id)
			)
		)


func _matches_query(title: String, id: String) -> bool:
	if _query.is_empty():
		return true
	return title.to_lower().contains(_query) or id.to_lower().contains(_query)


func _toggle_fav(id: String) -> void:
	if _favs.has(id):
		_favs.erase(id)
	else:
		_favs[id] = true
	_refresh_sub_tabs()
	_render_cards()


func _pick_surface(sid: String, ptxt: String) -> void:
	_set_cost(ptxt)
	surface_selected.emit(sid)


func _pick_opening(mode: String, id: String, ptxt: String) -> void:
	_active_item = ""
	_wall_mode = mode
	_wall_door = id
	_color_strip.visible = false
	_set_cost(ptxt)
	wall_tool_selected.emit(mode, id)
	_rebuild_tools()
	_render_cards()


func _pick_item(id: String, ptxt: String) -> void:
	_wall_mode = ""
	_wall_door = ""
	wall_tool_selected.emit("", "")
	_active_item = id
	_color_strip.visible = true
	_set_cost(ptxt)
	_refresh_colors()
	_rebuild_tools()
	_render_cards()
	item_selected.emit(id)


func _set_cost(text: String) -> void:
	if _bottom.has("cost_lbl"):
		(_bottom["cost_lbl"] as Label).text = text


func _refresh_colors() -> void:
	if _color_row == null:
		return
	for c: Node in _color_row.get_children():
		c.queue_free()
	var zones := HomeFurnishing.color_zones(_active_item)
	if zones.is_empty():
		for raw: Variant in _catalog.get("farben", ["standard"]):
			var cname := str(raw)
			_add_swatch(
				cname,
				HomeFurnishing.TINTS.get(cname, NeonPalette.UI_TEXT_DIM) as Color,
				cname == _active_color,
				func() -> void: _pick_color(cname)
			)
		return
	var parts := _active_color.split("|")
	var cur_a := parts[0] if parts.size() >= 1 else ""
	var cur_n := parts[1] if parts.size() >= 2 else ""
	for hex: String in _zone_swatches(zones, "albedo"):
		_add_swatch(
			hex,
			Color.from_string(hex, NeonPalette.UI_TEXT),
			hex == cur_a,
			func() -> void: _pick_color("%s|%s" % [hex, cur_n])
		)
	var neo_list := _zone_swatches(zones, "emission")
	if not neo_list.is_empty():
		NeonGlassStyle.lbl(_color_row, "NEON", 6, NeonPalette.NEON_CYAN, true)
		for hex: String in neo_list:
			_add_swatch(
				hex,
				Color.from_string(hex, NeonPalette.NEON_CYAN),
				hex == cur_n,
				func() -> void: _pick_color("%s|%s" % [cur_a, hex])
			)


func _add_swatch(tip: String, col: Color, active: bool, cb: Callable) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(12.0, 12.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = NeonPalette.UI_TEXT if active else Color(NeonPalette.NEON_VIOLET, 0.45)
	sb.set_border_width_all(2 if active else 1)
	sb.set_corner_radius_all(6)
	sb.anti_aliasing = true
	sb.shadow_color = Color(col, 0.55) if active else Color(0.0, 0.0, 0.0, 0.0)
	sb.shadow_size = 3 if active else 0
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.pressed.connect(cb)
	_color_row.add_child(b)


func _pick_color(cname: String) -> void:
	_active_color = cname
	_refresh_colors()
	color_selected.emit(cname)


static func _zone_swatches(zones: Dictionary, typ: String) -> Array[String]:
	var out: Array[String] = []
	for z: Variant in zones.values():
		if z is Dictionary and str((z as Dictionary).get("typ", "")) == typ:
			for h: Variant in (z as Dictionary).get("auswahl", []):
				var s := str(h)
				if not out.has(s) and out.size() < 7:
					out.append(s)
	return out
