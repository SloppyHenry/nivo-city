class_name CardButton
extends Button
## Knopf mit Vorschaubild und zwei Textzeilen (Kartenauswahl, Spielstände).

const THUMB := Vector2(56.0, 35.0)

var _thumb: TextureRect
var _title: Label
var _sub: Label


func _init() -> void:
	custom_minimum_size = Vector2(230.0, 42.0)
	focus_mode = Control.FOCUS_ALL
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 3.0
	row.offset_right = -3.0
	row.offset_top = 2.0
	row.offset_bottom = -2.0
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	_thumb = TextureRect.new()
	_thumb.custom_minimum_size = THUMB
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_thumb)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	_title = _label(col, UiFonts.sans_medium(), UiFonts.SIZE, NeonPalette.UI_TEXT)
	_sub = _label(col, UiFonts.mono(), UiFonts.SIZE_SMALL - 1, NeonPalette.UI_TEXT_DIM)


func _label(parent: Node, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


## Texte und Bild setzen; [param image_path] darf fehlen.
func set_card(title_text: String, sub_text: String, image_path: String = "") -> void:
	_title.text = title_text
	_sub.text = sub_text
	_thumb.texture = null
	if image_path.is_empty() or not FileAccess.file_exists(image_path):
		return
	var img := Image.load_from_file(image_path)
	if img != null and not img.is_empty() and img.get_width() <= 2048:
		_thumb.texture = ImageTexture.create_from_image(img)
