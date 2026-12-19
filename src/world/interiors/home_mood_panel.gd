class_name HomeMoodPanel
extends PanelContainer
## Mood in the furnishing editor: a pill "Stimmung" in the top bar opens a panel with the light
## scenes (built-in, own, save), colour and brightness of every lamp, and the text and colour
## of every neon sign. The server's rules (`einrichtung_licht.rs`) check everything.

const WIDTH := 190.0
const STEP := 20
const BUILT_IN := ["abend", "party", "aus"]

var pill: Button
var _col := VBoxContainer.new()
var _ctx: HomeEditorCtx


func attach(root: Control, row: HBoxContainer, before: int) -> void:
	pill = BuildDockLayout.pill(&"bulb", "Stimmung", false, toggle)
	pill.name = "Stimmung"
	pill.tooltip_text = "Lichtszenen, Lampenfarbe und Helligkeit, Neonschilder"
	row.add_child(pill)
	row.move_child(pill, before)
	name = "StimmungPanel"
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	NeonMenuStyle.glass_panel(self)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -WIDTH * 0.5 + 120.0
	offset_right = WIDTH * 0.5 + 120.0
	offset_top = BuildDockLayout.SIDE_TOP
	visible = false
	_col.add_theme_constant_override("separation", 2)
	add_child(_col)
	root.add_child(self)


func toggle() -> void:
	visible = not visible
	NeonMenuStyle.set_lit(pill, visible)
	if visible and _ctx != null:
		show_for(_ctx)


## Rebuilds the panel from the editor's state.
func show_for(ctx: HomeEditorCtx) -> void:
	_ctx = ctx
	if not visible:
		return
	for c: Node in _col.get_children():
		c.queue_free()
	_scenes(ctx.state)
	var usage := HomeUseDesk.usage()
	for p: Dictionary in ctx.state.get("moebel", []):
		var teil := str(p.get("teil", ""))
		var uid := str(p.get("uid", ""))
		if str(usage.get(teil, "")) == "lampe":
			_lamp(ctx, uid, teil)
		elif teil.contains("neonschild"):
			_sign(ctx, uid, teil)


func _scenes(state: Dictionary) -> void:
	_label("Lichtszenen", NeonPalette.UI_TEXT_DIM)
	var row := _row()
	var names: Array = BUILT_IN.duplicate()
	names.append_array((state.get("szenen", {}) as Dictionary).keys())
	for n: String in names:
		var cap := n.capitalize()
		var lit := str(state.get("szene", "")) == n
		var b := BuildDockLayout.pill(&"", cap, lit, func() -> void: _ctx.send(_scene(n)))
		row.add_child(b)
		if row.get_child_count() >= 3:
			row = _row()
	var own := (state.get("szenen", {}) as Dictionary).size()
	_button(
		"Als „Szene %d“ speichern" % (own + 1),
		{"art": "szene_speichern", "name": "Szene %d" % (own + 1)}
	)


static func _scene(n: String) -> Dictionary:
	return {"art": "szene", "name": n}


func _lamp(ctx: HomeEditorCtx, uid: String, teil: String) -> void:
	_label(str(ctx.def_of(teil).get("name", teil)), NeonPalette.MOON)
	var mood := HomeMood.light_of(ctx.state, uid)
	var row := _row()
	var color := str(mood["farbe"])
	var hell := int(mood["hell"])
	var setter := func(f: String, h: int) -> void:
		ctx.send({"art": "licht", "uid": uid, "farbe": f, "hell": clampi(h, 10, 100)})
	var b := BuildDockLayout.pill(
		&"",
		color.capitalize(),
		false,
		func() -> void: setter.call(HomeMood.next_color(color), hell)
	)
	b.add_theme_color_override("font_color", HomeMood.color_of(color))
	row.add_child(b)
	row.add_child(
		BuildDockLayout.pill(&"", "−", false, func() -> void: setter.call(color, hell - STEP))
	)
	row.add_child(BuildDockLayout.pill(&"", "%d" % hell, false, func() -> void: pass))
	row.add_child(
		BuildDockLayout.pill(&"", "+", false, func() -> void: setter.call(color, hell + STEP))
	)


func _sign(ctx: HomeEditorCtx, uid: String, teil: String) -> void:
	_label(str(ctx.def_of(teil).get("name", teil)), NeonPalette.MOON)
	var entry: Dictionary = (ctx.state.get("schilder", {}) as Dictionary).get(uid, {})
	var edit := LineEdit.new()
	edit.max_length = 16
	edit.placeholder_text = "Text (bis 16 Zeichen)"
	edit.text = str(entry.get("text", ""))
	edit.custom_minimum_size.x = WIDTH - 10.0
	_col.add_child(edit)
	var color := str(entry.get("farbe", "pink"))
	var row := _row()
	var send := func(f: String) -> void:
		ctx.send({"art": "schild", "uid": uid, "text": edit.text, "farbe": f})
	var b := BuildDockLayout.pill(
		&"", color.capitalize(), false, func() -> void: send.call(HomeMood.next_color(color))
	)
	b.add_theme_color_override("font_color", HomeMood.color_of(color))
	row.add_child(b)
	row.add_child(BuildDockLayout.pill(&"", "Setzen", false, func() -> void: send.call(color)))


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	_col.add_child(row)
	return row


func _button(text: String, action: Dictionary) -> void:
	_col.add_child(BuildDockLayout.pill(&"", text, false, func() -> void: _ctx.send(action)))


func _label(text: String, col: Color) -> void:
	var l := BuildDockLayout.label(_col, text, NeonMenuStyle.SIZE_SMALL, col)
	l.custom_minimum_size.x = WIDTH - 10.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
