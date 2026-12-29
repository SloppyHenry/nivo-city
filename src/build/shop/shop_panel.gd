class_name ShopPanel
extends PanelContainer
## Window of a shop on the right of the map editor: picture of the house and three lines with
## its business and signs. A line opens its page with the details; "‹" leads back.

## "Edit the house itself" for the shop on the map (model key).
signal house_wanted(key: String)

## Pages; the two signs use [constant ShopMotifs.FRONT] and [constant ShopMotifs.SIDE].
const HOME := ""
const BUSINESS := "geschaeft"
const W := 188.0
const PAD := 5.0
const PICTURE_H := 110.0
const LIST_H := 96.0
## The same above the house bar, which takes the lower part of the screen.
const PICTURE_LOW := 84.0
const LIST_LOW := 78.0
## Tiles beside the name of the row, and in the list of all pictures.
const FEW := 4
const PER_ROW := 5
const TITLES: Dictionary[String, String] = {
	BUSINESS: "Geschäft", ShopMotifs.FRONT: "Reklame vorne", ShopMotifs.SIDE: "Reklame seitlich"
}

var edit := ShopEdit.new()
var _page := HOME
var _all := false
var _preview: ShopPreview
var _head := HBoxContainer.new()
var _body := VBoxContainer.new()


func _init() -> void:
	name = "Ladenfenster"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(PAD))
	NeonMenuStyle.glass_panel(self)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_right = -BuildDockLayout.MARGIN
	offset_left = -BuildDockLayout.MARGIN - W
	offset_top = BuildDockLayout.SIDE_TOP
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	edit.changed.connect(_render)


func open_house(actions: HouseActions, house: GlbPlacement) -> void:
	edit.open_house(actions, house)
	_open()


## Set-up of model [param key] before it is placed; [param before] = the changes so far.
func open_model(key: String, before: Dictionary) -> void:
	edit.open_model(key, before)
	_open()


## Goes back to the overview or closes the window; true if it was open (Esc is used up then).
func close() -> bool:
	if not visible:
		return false
	if _page != HOME:
		_go(HOME)
		return true
	shut()
	return true


func shut() -> void:
	visible = false
	edit.house = null


## Shows the house after undo or redo; closes the window if it is gone.
func refresh() -> void:
	if not visible or edit.house == null:
		return
	if edit.reread():
		_render()
	else:
		shut()


func _open() -> void:
	_page = HOME
	_all = false
	if _preview == null:
		_build()
	visible = true
	var high := PICTURE_LOW if edit.house == null else PICTURE_H
	_preview.set_size_px(Vector2(W - 2.0 * PAD, high))
	_render()


func _build() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	_head.add_theme_constant_override("separation", 5)
	_head.custom_minimum_size.y = ShopUi.H
	col.add_child(_head)
	_preview = ShopPreview.new()
	col.add_child(_preview)
	ShopUi.divider(col)
	_body.add_theme_constant_override("separation", 4)
	col.add_child(_body)


func _go(page: String) -> void:
	_page = page
	_all = false
	_render()


func _render() -> void:
	for c: Node in _head.get_children() + _body.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	_preview.show_shop(edit, _page if ShopMotifs.PREFIX.has(_page) else "")
	match _page:
		HOME:
			_title()
			_overview()
		BUSINESS:
			_title_back()
			_businesses()
		_:
			_title_back()
			_sign_fields()
	reset_size()


func _title() -> void:
	var title := BuildingCatalog.label_of(edit.key)
	_name(title).clip_text = true
	var mark := PanelContainer.new()
	var sb := ShopUi.flat(0.12, 3)
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	mark.add_theme_stylebox_override("panel", sb)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head.add_child(mark)
	BuildDockLayout.label(mark, "Wohnhaus" if edit.is_home() else "Laden", 5, NeonPalette.UI_TEXT)
	var x := BuildDockLayout.flat_icon(&"close", "Schließen (Esc)", Vector2(11.0, 11.0))
	x.name = "Schliessen"
	x.pressed.connect(shut)
	_head.add_child(x)


func _title_back() -> void:
	var back := BuildDockLayout.flat_icon(&"chevron_l", "Zurück (Esc)", Vector2(11.0, 11.0))
	back.name = "Zurueck"
	back.pressed.connect(_go.bind(HOME))
	_head.add_child(back)
	_name(TITLES[_page])
	if _page != BUSINESS:
		var on := not edit.sign_of(_page).is_empty()
		_head.add_child(ShopUi.knob(on, _switch_sign))


func _name(text: String) -> Label:
	var l := BuildDockLayout.label(_head, text, 8, NeonPalette.MOON, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _switch_sign(on: bool) -> void:
	edit.set_sign(_page, "an", on)


func _overview() -> void:
	if HouseKind.has_home(edit.key):
		var on := ShopEdit.KINDS.find(str(edit.changes.get(ShopEdit.KIND, "")))
		var take := func(i: int) -> void: edit.set_kind(ShopEdit.KINDS[i])
		var row := ShopUi.segments(ShopEdit.KIND_NAMES, on, (W - 2.0 * PAD) / 3.0, take)
		row.name = ShopEdit.KIND
		_body.add_child(row)
	if not edit.is_home():
		_shop_lines()
	if edit.house != null:
		var row := ShopUi.line(_body, "")
		ShopUi.link(row, "Haus ändern", func() -> void: house_wanted.emit(edit.key))


func _shop_lines() -> void:
	var shop := edit.shop()
	var what := HouseKind.business_name(str(shop.get("geschaeft", "")))
	if bool(shop.get("wohnungen", false)):
		what += " mit Wohnungen"
	ShopUi.entry(_body, "Geschäft", null, what, _go.bind(BUSINESS)).name = BUSINESS
	for side: String in [ShopMotifs.FRONT, ShopMotifs.SIDE]:
		var s := edit.sign_of(side)
		var text := str(s.get("de", ""))
		if text.is_empty():
			text = "aus" if s.is_empty() else "nur Motiv"
		var motif := str(s.get("motiv", ""))
		var wide := 30.0 if side == ShopMotifs.FRONT else 5.0
		var pic := null if motif.is_empty() else ShopMotifs.view(motif, Vector2(wide, 13.0))
		var title := TITLES[side].get_slice(" ", 1).capitalize()
		ShopUi.entry(_body, title, pic, text, _go.bind(side)).name = side


func _businesses() -> void:
	var shop := edit.shop()
	if bool(shop.get("wohnungen_moeglich", false)):
		var row := ShopUi.line(_body, "Wohnungen")
		ShopUi.text(row, "über dem Laden", NeonPalette.UI_TEXT)
		BuildDockLayout.spacer(row)
		row.add_child(ShopUi.knob(bool(shop["wohnungen"]), edit.set_flats))
	var grid := _list(2)
	var ids: Array = HouseKind.businesses().keys()
	ids.sort_custom(
		func(a: String, b: String) -> bool:
			return HouseKind.business_name(a).naturalnocasecmp_to(HouseKind.business_name(b)) < 0
	)
	for id: String in ids:
		var on: bool = id == shop.get("geschaeft", "")
		var b := ShopUi.button(HouseKind.business_name(id), on, edit.set_business.bind(id))
		b.name = id
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)


func _list(columns: int) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "Liste"
	scroll.custom_minimum_size.y = LIST_LOW if edit.house == null else LIST_H
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	return grid


func _sign_fields() -> void:
	var s := edit.sign_of(_page)
	if s.is_empty():
		ShopUi.text(ShopUi.line(_body, ""), "Schild ist aus", NeonPalette.UI_TEXT_DIM)
		return
	var shown := str(s["motiv"])
	if _all:
		ShopMotifs.tiles(_list(PER_ROW), ShopMotifs.all(_page), shown, _take_motif)
	else:
		var row := ShopUi.line(_body, "Motiv")
		row.add_theme_constant_override("separation", 4)
		(row.get_child(0) as Control).custom_minimum_size.x = ShopUi.KEYS - 4.0
		var few := ShopMotifs.near(_page, shown, str(edit.shop()["geschaeft"]), FEW)
		ShopMotifs.tiles(row, few, shown, _take_motif)
		_text_field(str(s["de"]), shown)
		var on := ShopEdit.COLORS.find(str(s["farbe"]))
		var take := func(i: int) -> void: edit.set_sign(_page, "farbe", ShopEdit.COLORS[i])
		ShopUi.dots(ShopUi.line(_body, "Farbe"), on, take)
	_foot(shown)


func _foot(shown: String) -> void:
	var row := HBoxContainer.new()
	_body.add_child(row)
	var show_all := func() -> void:
		_all = not _all
		_render()
	ShopUi.link(row, "Weniger Motive" if _all else "Alle Motive", show_all)
	if not shown.is_empty():
		ShopUi.link(row, "Ohne Motiv", _take_motif.bind(""))
	BuildDockLayout.spacer(row)
	if edit.is_changed(_page):
		ShopUi.link(row, "Standard", edit.reset.bind(_page))


func _take_motif(motif: String) -> void:
	_all = false
	edit.set_sign(_page, "motiv", motif)


func _text_field(text: String, motif: String) -> void:
	var limits := HouseKind.limits()
	var field := LineEdit.new()
	field.name = "Text"
	field.max_length = limits.x if _page == ShopMotifs.FRONT else limits.y
	field.text = text
	field.placeholder_text = "Eigener Text" if motif.is_empty() else "nur Motiv"
	field.custom_minimum_size = Vector2(ShopUi.FIELD, ShopUi.H)
	field.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
	field.add_theme_stylebox_override("normal", ShopUi.flat())
	field.add_theme_stylebox_override("focus", ShopUi.flat(0.18))
	var page := _page
	var take := func() -> void:
		var wanted := ShopEdit.clean(field.text)
		if wanted != text:
			edit.set_sign(page, "text", null if wanted.is_empty() else wanted)
	field.text_submitted.connect(take.unbind(1), CONNECT_DEFERRED)
	field.focus_exited.connect(take, CONNECT_DEFERRED)
	ShopUi.line(_body, "Text").add_child(field)
