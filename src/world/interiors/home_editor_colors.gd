class_name HomeEditorColors
extends RefCounted
## Colour and neon swatches of a piece for the properties panel: the curated zones of
## `farbzonen.json` (body colour, then NEON), else the plain tints of the catalog.

const MAX_SWATCHES := 7
const SIDE := 11.0


## Swatch rows for [param teil] with [param farbe] chosen; [param pick] gets the new farbe.
static func build(teil: String, farbe: String, pick: Callable) -> Control:
	var col := VBoxContainer.new()
	col.name = "Farben"
	col.add_theme_constant_override("separation", 2)
	var zones := HomeFurnishing.color_zones(teil)
	if zones.is_empty():
		var row := _row(col, "Farbe")
		for raw: Variant in HomeRules.catalog().get("farben", ["standard"]):
			var cname := str(raw)
			var tint: Color = HomeFurnishing.TINTS.get(cname, NeonPalette.UI_TEXT_DIM)
			row.add_child(_swatch(cname, tint, cname == farbe, pick.bind(cname)))
		return col
	var parts := farbe.split("|")
	var cur_a := parts[0] if parts.size() >= 1 else ""
	var cur_n := parts[1] if parts.size() >= 2 else ""
	var body := _row(col, "Farbe")
	for hex: String in swatches(zones, "albedo"):
		var c := Color.from_string(hex, NeonPalette.UI_TEXT)
		body.add_child(_swatch(hex, c, hex == cur_a, pick.bind("%s|%s" % [hex, cur_n])))
	var neon := swatches(zones, "emission")
	if not neon.is_empty():
		var row := _row(col, "Neon")
		for hex: String in neon:
			var c := Color.from_string(hex, NeonPalette.NEON_CYAN)
			row.add_child(_swatch(hex, c, hex == cur_n, pick.bind("%s|%s" % [cur_a, hex])))
	return col


static func _row(parent: Control, title: String) -> HFlowContainer:
	BuildDockLayout.caption(parent, title)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 2)
	row.add_theme_constant_override("v_separation", 2)
	parent.add_child(row)
	return row


static func _swatch(tip: String, col: Color, active: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(SIDE, SIDE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = NeonPalette.MOON if active else Color(NeonPalette.NEON_VIOLET, 0.45)
	sb.set_border_width_all(2 if active else 1)
	sb.set_corner_radius_all(3)
	sb.anti_aliasing = true
	for state: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.border_color = NeonPalette.NEON_CYAN
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.pressed.connect(cb)
	return b


## Hex swatches of one zone type ("albedo" or "emission"), at most [constant MAX_SWATCHES].
static func swatches(zones: Dictionary, typ: String) -> Array[String]:
	var out: Array[String] = []
	for z: Variant in zones.values():
		if z is Dictionary and str((z as Dictionary).get("typ", "")) == typ:
			for h: Variant in (z as Dictionary).get("auswahl", []):
				var s := str(h)
				if not out.has(s) and out.size() < MAX_SWATCHES:
					out.append(s)
	return out
