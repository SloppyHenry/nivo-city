class_name WorkshopView
extends RefCounted
## Layout of the workshop screen on the 640 × 360 grid: top bar with the carousel, the name
## pill, the choice list on the left, driving values on the right, money, open changes and
## buttons at the bottom. [method show] refreshes everything from [method WorkshopUi.view_state].

const TOP := Rect2(16, 8, 608, 74)
const PILL_Y := 88.0
const LEFT := Rect2(16, 112, 150, 192)
const RIGHT := Rect2(494, 112, 130, 120)
const MONEY := Rect2(16, 314, 110, 38)
const CART := Rect2(132, 314, 300, 38)
const STATS: Array = [
	["BESCHLEUNIGUNG", "beschleunigung"],
	["HÖCHSTGESCHW.", "hoechst"],
	["REICHWEITE", "reichweite"],
	["HANDLING", "lenkung"],
	["BREMSEN", "bremse"],
	["LADEN", "ladeleistung"],
]


## Builds all panels under [param ui]; returns the parts [method show] fills.
static func build(ui: WorkshopUi) -> Dictionary:
	var v := {}
	var top := WorkshopWidgets.panel(ui, TOP)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	top.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var brand := WorkshopWidgets.label(head, "NIVO CITY", 8, WorkshopWidgets.TEXT, true)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v["titel"] = WorkshopWidgets.label(head, "", 10, WorkshopWidgets.MONEY, true)
	v["spur"] = _track(col)
	var strip := HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 6)
	col.add_child(strip)
	_arrow(strip, &"left", ui.step_carousel.bind(-1))
	v["slots"] = HBoxContainer.new()
	(v["slots"] as HBoxContainer).add_theme_constant_override("separation", 4)
	strip.add_child(v["slots"])
	_arrow(strip, &"right", ui.step_carousel.bind(1))
	v["pille"] = WorkshopWidgets.panel(ui, Rect2(220, PILL_Y, 200, 18))
	v["name"] = WorkshopWidgets.label(v["pille"], "", 9, WorkshopWidgets.TEXT, true)
	(v["name"] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v["links"] = _column(WorkshopWidgets.panel(ui, LEFT))
	v["werte"] = _column(WorkshopWidgets.panel(ui, RIGHT))
	var money := _column(WorkshopWidgets.panel(ui, MONEY))
	WorkshopWidgets.label(money, "Konto", 6, WorkshopWidgets.DIM)
	v["geld"] = WorkshopWidgets.label(money, "", 12, WorkshopWidgets.MONEY, true)
	v["korb"] = _column(WorkshopWidgets.panel(ui, CART))
	var buttons := GridContainer.new()
	buttons.columns = 2
	buttons.position = Vector2(440, 314)
	buttons.size = Vector2(184, 38)
	buttons.add_theme_constant_override("h_separation", 4)
	buttons.add_theme_constant_override("v_separation", 3)
	ui.add_child(buttons)
	WorkshopWidgets.button(buttons, "ZURÜCK", false, ui.back).custom_minimum_size = Vector2(90, 16)
	WorkshopWidgets.button(buttons, "KAUFEN", true, ui.buy).custom_minimum_size = Vector2(90, 16)
	WorkshopWidgets.button(buttons, "VERLASSEN", false, func() -> void: ui.closed.emit())
	v["hinweis"] = WorkshopWidgets.label(ui, "", 6, WorkshopWidgets.DIM)
	(v["hinweis"] as Label).name = "Hinweis"
	(v["hinweis"] as Label).position = Vector2(170, 302)
	return v


## Refreshes carousel [param slots] (centred on [param at]) and all panels.
static func show(ui: WorkshopUi, v: Dictionary, slots: Array[Dictionary], at: int) -> void:
	var s := ui.view_state()
	(v["titel"] as Label).text = str(s["titel"])
	(v["name"] as Label).text = str(s["name"])
	var box := v["slots"] as HBoxContainer
	for c: Node in box.get_children():
		c.queue_free()
	var n := slots.size()
	var reach := mini(2, (n - 1) / 2)
	for d: int in range(-reach, mini(2, n - 1 - reach) + 1):
		var i := wrapi(at + d, 0, n)
		var slot := WorkshopWidgets.slot(
			slots[i], d == 0, absi(d) > 1, bool(slots[i].get("changed", false))
		)
		slot.gui_input.connect(_click.bind(ui.step_carousel.bind(d) if d != 0 else ui.enter))
		box.add_child(slot)
	(v["spur"] as Control).set_meta(&"t", float(at) / maxf(1.0, float(n - 1)))
	(v["spur"] as Control).queue_redraw()
	_left(ui, v, s)
	side(ui, v)


## Refreshes only the driving values and the money panels.
static func side(ui: WorkshopUi, v: Dictionary) -> void:
	var s := ui.view_state()
	_values(v, s)
	_money(ui, v, s)


static func typing(v: Dictionary) -> bool:
	var edit := v.get("schild") as LineEdit
	return edit != null and is_instance_valid(edit) and edit.has_focus()


static func _left(ui: WorkshopUi, v: Dictionary, s: Dictionary) -> void:
	var col := v["links"] as VBoxContainer
	for c: Node in col.get_children():
		c.queue_free()
	v.erase("schild")
	col.get_parent().visible = s["phase"] == WorkshopUi.Phase.UNTER
	(v["hinweis"] as Label).remove_theme_color_override("font_color")
	(v["hinweis"] as Label).add_theme_color_override("font_color", WorkshopWidgets.DIM)
	(v["hinweis"] as Label).text = (
		"◀ ▶ wählen · ▲ ▼ ausprobieren · Enter kaufen · Esc zurück"
		if col.get_parent().visible
		else "◀ ▶ wählen · Enter öffnen · Esc zurück"
	)
	if not col.get_parent().visible:
		return
	var field := str(s["feld"])
	WorkshopWidgets.label(col, WorkshopCatalog.SUBS[field][0], 6, WorkshopWidgets.DIM)
	if WorkshopCatalog.SUBS[field][3] == "text":
		v["schild"] = _plate_edit(ui, col, str(s["plan"].get("kennzeichen", "")))
		WorkshopWidgets.label(col, "Aufdruck kostenlos · max. 8 Zeichen", 6, WorkshopWidgets.DIM)
		return
	var owned: Dictionary = s["owned"]
	var list: Array[Dictionary] = s["wahl"]
	for i: int in list.size():
		var value: Variant = list[i]["wert"]
		var price := TuningRules.cost(owned, WorkshopCatalog.with(owned, field, value))
		var row := WorkshopWidgets.row(
			list[i], price, owned.get(field) == value, i == int(s["gewaehlt"])
		)
		row.gui_input.connect(_click.bind(ui.pick.bind(i)))
		col.add_child(row)


static func _values(v: Dictionary, s: Dictionary) -> void:
	var col := v["werte"] as VBoxContainer
	for c: Node in col.get_children():
		c.queue_free()
	WorkshopWidgets.label(col, "FAHRWERTE", 6, WorkshopWidgets.DIM)
	var old := _with_range(TuningRules.values(s["owned"]))
	var now := _with_range(TuningRules.values(s["plan"]))
	for st: Array in STATS:
		WorkshopWidgets.stat(col, st[0], float(old[st[1]]), float(now[st[1]]))


static func _money(ui: WorkshopUi, v: Dictionary, s: Dictionary) -> void:
	(v["geld"] as Label).text = "◎ " + WorkshopWidgets.money(int(s["cash"]))
	var col := v["korb"] as VBoxContainer
	for c: Node in col.get_children():
		c.queue_free()
	var list := ui.changes()
	var total := 0
	for c: Array in list:
		total += int(c[1])
	var head := HBoxContainer.new()
	col.add_child(head)
	WorkshopWidgets.label(head, "Änderungen", 6, WorkshopWidgets.DIM).size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)
	WorkshopWidgets.label(
		head,
		"◎ " + WorkshopWidgets.money(total),
		7,
		WorkshopWidgets.BAD if total > int(s["cash"]) else WorkshopWidgets.MONEY,
		true
	)
	if list.is_empty():
		WorkshopWidgets.label(col, "Noch nichts geändert", 6, WorkshopWidgets.DIM)
	for c: Array in list.slice(-2):
		var line := HBoxContainer.new()
		col.add_child(line)
		WorkshopWidgets.label(line, str(c[0]), 6, WorkshopWidgets.TEXT).size_flags_horizontal = (
			Control.SIZE_EXPAND_FILL
		)
		WorkshopWidgets.label(
			line,
			WorkshopWidgets.money(int(c[1])) if int(c[1]) > 0 else "kostenlos",
			6,
			WorkshopWidgets.MONEY
		)


## Range = battery / use, so a bigger battery and thriftier parts both count.
static func _with_range(values: Dictionary) -> Dictionary:
	var out := values.duplicate()
	out["reichweite"] = float(values["akku"]) / maxf(0.1, float(values["verbrauch"]))
	return out


static func _plate_edit(ui: WorkshopUi, col: VBoxContainer, text: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = text
	edit.max_length = WorkshopUi.PLATE_MAX
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_override("font", UiFonts.mono_medium())
	edit.add_theme_font_size_override("font_size", 12)
	edit.add_theme_color_override("font_color", NeonPalette.NIGHT_SKY)
	var bg := NeonGlassStyle.glass(NeonPalette.NIGHT_SKY, 3, 4, 2, 1.0)
	bg.bg_color = NeonPalette.CITY_GRADE_HIGH
	edit.add_theme_stylebox_override("normal", bg)
	edit.add_theme_stylebox_override("focus", bg)
	edit.text_changed.connect(
		func(t: String) -> void:
			var caret := edit.caret_column
			edit.text = t.to_upper()
			edit.caret_column = caret
			ui.set_plate(t)
	)
	edit.text_submitted.connect(func(_t: String) -> void: edit.release_focus())
	col.add_child(edit)
	return edit


static func _column(parent: Control) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	parent.add_child(col)
	return col


static func _track(parent: Control) -> Control:
	var track := Control.new()
	track.custom_minimum_size = Vector2(0, 5)
	parent.add_child(track)
	track.draw.connect(
		func() -> void:
			var w := track.size.x
			track.draw_rect(Rect2(0, 2, w, 1), Color(WorkshopWidgets.TEXT, 0.2))
			var x := float(track.get_meta(&"t", 0.0)) * (w - 5.0)
			track.draw_rect(Rect2(x, 0, 5, 5), WorkshopWidgets.TEXT)
	)
	return track


static func _arrow(parent: Control, glyph: StringName, pressed: Callable) -> void:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(22, 22)
	b.add_child(WorkshopIcon.new(glyph, 22.0))
	b.pressed.connect(pressed)
	parent.add_child(b)


static func _click(event: InputEvent, action: Callable) -> void:
	var m := event as InputEventMouseButton
	if m != null and m.pressed and m.button_index == MOUSE_BUTTON_LEFT:
		action.call()
