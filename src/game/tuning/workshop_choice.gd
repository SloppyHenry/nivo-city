class_name WorkshopChoice
extends RefCounted
## The choices of a sub-category: a narrow strip of dots on the left (one per choice, the
## chosen one framed, arrows to step) and the chosen name with its price under the car.
## The plate sub-category shows its text field in the line under the car instead.

const STRIP := Rect2(88, 112, 26, 176)
const LINE := Rect2(170, 272, 300, 24)
const DOT := 2.5
const FRAME := 7.0


## Builds the strip and the line under [param ui]; parts go into [param v].
static func build(ui: WorkshopUi, v: Dictionary) -> void:
	var strip := WorkshopWidgets.panel(ui, STRIP)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	strip.add_child(col)
	WorkshopView._arrow(col, &"up", ui.step_choice.bind(-1))
	var dots := Control.new()
	dots.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dots.mouse_filter = Control.MOUSE_FILTER_STOP
	dots.draw.connect(_draw_dots.bind(dots))
	dots.gui_input.connect(_dot_click.bind(dots, ui))
	col.add_child(dots)
	WorkshopView._arrow(col, &"down", ui.step_choice.bind(1))
	v["leiste"] = strip
	ui.add_child(ui.mixer)
	ui.add_child(ui.vinyls)
	v["punkte"] = dots
	var line := WorkshopWidgets.panel(ui, LINE)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	line.add_child(row)
	v["zeile"] = line
	v["zeile_inhalt"] = row


## Fills strip and line from view state [param s]; both hide while no sub-category is open.
static func show(ui: WorkshopUi, v: Dictionary, s: Dictionary, open: bool) -> void:
	var strip := v["leiste"] as Control
	var line := v["zeile"] as Control
	var row := v["zeile_inhalt"] as HBoxContainer
	for c: Node in row.get_children():
		c.queue_free()
	ui.mixer.show_color(open and bool(s.get("frei", false)), str(s.get("wert", "")))
	strip.visible = open
	line.visible = open
	if not open:
		ui.vinyls.show_choice(false, 0, Color.WHITE)
		return
	var field := str(s["feld"])
	if WorkshopCatalog.SUBS[field][3] == "motiv":
		strip.visible = false
		_motif(ui, row, s, field)
		return
	ui.vinyls.show_choice(false, 0, Color.WHITE)
	if WorkshopCatalog.SUBS[field][3] == "text":
		strip.visible = false
		v["schild"] = WorkshopView._plate_edit(ui, row, str(s["plan"].get("kennzeichen", "")))
		(v["schild"] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		WorkshopWidgets.label(row, "kostenlos · max. 8", 6, WorkshopWidgets.DIM)
		return
	var owned: Variant = WorkshopCatalog.value(s["owned"], field)
	var list: Array[Dictionary] = s["wahl"]
	var at := int(s["gewaehlt"])
	var mine := -1
	for i: int in list.size():
		if owned == (s["wert"] if list[i].has("frei") else list[i]["wert"]):
			mine = i if mine < 0 else mine
	var dots := v["punkte"] as Control
	dots.set_meta(&"n", list.size())
	dots.set_meta(&"at", at)
	dots.set_meta(&"mine", mine)
	dots.set_meta(
		&"farben", list.map(func(c: Dictionary) -> String: return str(c.get("farbe", "")))
	)
	dots.queue_redraw()
	var choice := list[at]
	var value: Variant = s["wert"] if choice.has("frei") else choice["wert"]
	if choice.has("farbe") or choice.has("frei"):
		var sw := ColorRect.new()
		sw.color = Color(str(value))
		sw.custom_minimum_size = Vector2(12, 8)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)
	var name := WorkshopWidgets.label(row, str(choice["name"]), 10, WorkshopWidgets.TEXT, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_price(row, (s["build"] as WorkshopBuild).price(field, value), at == mine)


## The chosen vinyl of a layer: its group as pictures on the left, name and price in the line.
static func _motif(ui: WorkshopUi, row: BoxContainer, s: Dictionary, field: String) -> void:
	var build := s["build"] as WorkshopBuild
	var paint := str(s["plan"].get("lack", ""))
	var behind := Color(paint) if not paint.is_empty() else NeonPalette.ROOF_PROP
	ui.vinyls.show_choice(true, int(s["gewaehlt"]), behind)
	var id := str(s["wert"])
	var motif := VinylList.motif(id)
	var text := VinylList.named(motif) if not motif.is_empty() else "Kein Vinyl"
	var name := WorkshopWidgets.label(row, text, 10, WorkshopWidgets.TEXT, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if bool(motif.get("deckt", false)):
		WorkshopWidgets.label(row, "gut als unterste Lage", 6, WorkshopWidgets.DIM)
	_price(row, build.price(field, id), not id.is_empty() and not build.changed(field))


static func _price(row: BoxContainer, price: int, built_in: bool) -> void:
	var tag := (
		"eingebaut"
		if built_in
		else (WorkshopWidgets.money(price) if price > 0 else UiFormat.free_label())
	)
	var colour := WorkshopWidgets.GOOD if built_in else WorkshopWidgets.MONEY
	WorkshopWidgets.label(row, tag, 9, colour, true)


## Centre y of dot [param i] of [param n] in a strip of height [param h].
static func dot_y(i: int, n: int, h: float) -> float:
	return h * (float(i) + 0.5) / float(maxi(1, n))


static func _draw_dots(dots: Control) -> void:
	var n := int(dots.get_meta(&"n", 0))
	var at := int(dots.get_meta(&"at", -1))
	var mine := int(dots.get_meta(&"mine", -1))
	var x := dots.size.x * 0.5
	for i: int in n:
		var c := Vector2(x, dot_y(i, n, dots.size.y))
		var colour := WorkshopWidgets.GOOD if i == mine else WorkshopWidgets.TEXT
		var own := str((dots.get_meta(&"farben", []) as Array)[i])
		if own.is_empty():
			dots.draw_circle(c, DOT, Color(colour, 1.0 if i == at else 0.55))
		else:
			dots.draw_rect(Rect2(c - Vector2(5.0, DOT), Vector2(10.0, DOT * 2.0)), Color(own))
			if i == mine:
				dots.draw_circle(c, 1.5, colour)
		if i == at:
			var r := Rect2(c - Vector2(FRAME, FRAME), Vector2(FRAME, FRAME) * 2.0)
			dots.draw_rect(r, WorkshopWidgets.accent, false, 1.0)


static func _dot_click(event: InputEvent, dots: Control, ui: WorkshopUi) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var n := int(dots.get_meta(&"n", 0))
	if n > 0:
		ui.pick(clampi(int(mb.position.y / dots.size.y * float(n)), 0, n - 1))
