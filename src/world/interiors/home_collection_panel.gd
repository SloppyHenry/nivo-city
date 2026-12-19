class_name HomeCollectionPanel
extends PanelContainer
## Collecting in the furnishing editor: a pill "Sammlung" opens the daily offer (a rare piece
## and two more at 25 % off, bought into the storage), the collection progress per style
## and the trophies (reward pieces of the furnishing goals). The rules
## (`einrichtung_sammeln.rs`) decide; the data is `stand.sammlung`.

const WIDTH := 200.0

var pill: Button
var _col := VBoxContainer.new()
var _ctx: HomeEditorCtx


func attach(root: Control, row: HBoxContainer, before: int) -> void:
	pill = BuildDockLayout.pill(&"sparkle", "Sammlung", false, toggle)
	pill.name = "Sammlung"
	pill.tooltip_text = "Tagesangebot, Sammelfortschritt und Trophäen"
	row.add_child(pill)
	row.move_child(pill, before)
	name = "SammlungPanel"
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	NeonMenuStyle.glass_panel(self)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -WIDTH * 0.5 + 180.0
	offset_right = WIDTH * 0.5 + 180.0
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
	var data: Dictionary = ctx.state.get("sammlung", {})
	_label("Tagesangebot (−25 %)", NeonPalette.UI_TEXT_DIM)
	for o: Dictionary in data.get("tagesangebot", []):
		_offer(o)
	_label(
		"Sammlung %d / %d" % [int(data.get("besessen", 0)), int(data.get("gesamt", 0))],
		NeonPalette.UI_TEXT_DIM
	)
	for s: Dictionary in data.get("stile", []):
		_label(
			"%s %d / %d" % [str(s["stil"]).capitalize(), int(s["besessen"]), int(s["gesamt"])],
			NeonPalette.MOON
		)
	_label("Trophäen", NeonPalette.UI_TEXT_DIM)
	for t: Dictionary in data.get("trophaeen", []):
		var done := bool(t.get("erreicht", false))
		var mark := "✓ " if done else "· "
		_label(
			"%s%s → %s" % [mark, t["name"], t["stueck"]],
			NeonPalette.NEON_GREEN if done else NeonPalette.UI_TEXT_DIM
		)


func _offer(o: Dictionary) -> void:
	var rare := " ★" if bool(o.get("selten", false)) else ""
	_label("%s%s" % [o["name"], rare], NeonPalette.MOON)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	_col.add_child(row)
	var price := (
		"%s CR (statt %s)"
		% [NeonGlassStyle.format_num(int(o["preis"])), NeonGlassStyle.format_num(int(o["normal"]))]
	)
	row.add_child(BuildDockLayout.label(row, price, NeonMenuStyle.SIZE_SMALL, NeonPalette.MOON))
	var buy := BuildDockLayout.pill(
		&"",
		"Gekauft" if bool(o["gekauft"]) else "Kaufen",
		false,
		func() -> void: _ctx.send({"art": "tageskauf", "teil": o["teil"]})
	)
	buy.disabled = bool(o["gekauft"])
	row.add_child(buy)


func _label(text: String, col: Color) -> void:
	var l := BuildDockLayout.label(_col, text, NeonMenuStyle.SIZE_SMALL, col)
	l.custom_minimum_size.x = WIDTH - 10.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
