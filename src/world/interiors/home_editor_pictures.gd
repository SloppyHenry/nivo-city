class_name HomeEditorPictures
extends RefCounted
## Picture choice of a frame for the properties panel: the picture large, arrows to leaf
## through all motifs that fit, and a sheet of small ones to pick from directly.

const LARGE := Vector2(96.0, 60.0)
const SMALL_HEIGHT := 14.0
const PER_ROW := 6


## The choice for frame [param teil] showing [param motiv]; [param pick] gets the new motif.
## Null for a piece without a picture.
static func build(teil: String, motiv: String, pick: Callable) -> Control:
	var list := HomePictures.choices(teil)
	if list.is_empty():
		return null
	var at := 0
	for i: int in list.size():
		if list[i]["id"] == motiv:
			at = i
	var col := VBoxContainer.new()
	col.name = "Bilder"
	col.add_theme_constant_override("separation", 2)
	BuildDockLayout.caption(col, "Bild %d von %d" % [at + 1, list.size()])
	col.add_child(_leaf_row(list, at, pick))
	var title := BuildDockLayout.label(
		col, str(list[at]["name"]), NeonMenuStyle.SIZE_SMALL, NeonPalette.MOON
	)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sheet := GridContainer.new()
	sheet.name = "Auswahl"
	sheet.columns = PER_ROW
	sheet.add_theme_constant_override("h_separation", 2)
	sheet.add_theme_constant_override("v_separation", 2)
	col.add_child(sheet)
	for i: int in list.size():
		sheet.add_child(_small(list[i], i == at, pick))
	return col


static func _leaf_row(list: Array[Dictionary], at: int, pick: Callable) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var back := BuildDockLayout.chip("‹", false, pick.bind(_at(list, at - 1)))
	back.name = "Zurueck"
	back.tooltip_text = "Vorheriges Bild"
	row.add_child(back)
	var large := _image(str(list[at]["id"]), LARGE)
	large.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(large)
	var next := BuildDockLayout.chip("›", false, pick.bind(_at(list, at + 1)))
	next.name = "Weiter"
	next.tooltip_text = "Nächstes Bild"
	row.add_child(next)
	return row


static func _at(list: Array[Dictionary], i: int) -> String:
	return str(list[posmod(i, list.size())]["id"])


static func _image(id: String, side: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = HomePictures.texture(id)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = side
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _small(m: Dictionary, active: bool, pick: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.tooltip_text = str(m["name"])
	b.custom_minimum_size = Vector2(SMALL_HEIGHT * 4.0 / 3.0, SMALL_HEIGHT)
	var edge := NeonPalette.MOON if active else Color(NeonMenuColors.violet, 0.4)
	var plain := NeonMenuStyle.box(NeonMenuColors.navy, edge, 2, 0.0, 0.0, 0.0, 1)
	for state: String in ["normal", "pressed"]:
		b.add_theme_stylebox_override(state, plain)
	for state: String in ["hover", "focus"]:
		var lit := plain.duplicate() as StyleBoxFlat
		lit.border_color = NeonMenuStyle.rim
		b.add_theme_stylebox_override(state, lit)
	var pic := _image(str(m["id"]), Vector2.ZERO)
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 1)
	b.add_child(pic)
	b.pressed.connect(pick.bind(str(m["id"])))
	return b
