class_name LicenseTextView
extends VBoxContainer
## Full license text over the whole body of the credits page; wheel, arrow keys, stick and
## D-pad scroll it.

## Pixels per second while a direction is held.
const SPEED := 260.0

var _title: Label
var _body: RichTextLabel


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ENTRY)
	_title.add_theme_color_override("font_color", NeonMenuStyle.heading_color)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_title)
	_body = RichTextLabel.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.focus_mode = Control.FOCUS_ALL
	_body.selection_enabled = true
	_body.add_theme_font_size_override("normal_font_size", NeonMenuStyle.SIZE_ROW)
	_body.add_theme_color_override("default_color", NeonPalette.UI_TEXT)
	_body.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_child(_body)


func show_text(title: String, text: String) -> void:
	_title.text = title
	_body.text = text
	_body.scroll_to_line(0)
	_body.grab_focus()


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_body.get_v_scroll_bar().value += Input.get_axis("ui_up", "ui_down") * SPEED * delta
