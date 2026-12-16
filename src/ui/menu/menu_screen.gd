class_name MenuScreen
extends Control
## Shared frame for neon-style overlays: darkened background, narrow panel in the
## center, title in Plex Medium, button list below, hint line at the bottom. ESC/B closes.

signal closed

var panel: PanelContainer
var list: VBoxContainer
var _title: Label
var _hint: Label
var _scroll: ScrollContainer
var _max_height := 200.0


func _init(
	title_text: String = "", hint_text: String = "Esc zurück", pad_hint: String = "B zurück"
) -> void:
	theme = UiTheme.build()
	add_to_group(MouseCapture.OVERLAY_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(NeonPalette.NIGHT_SKY, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", NeonMenuStyle.panel(9.0))
	center.add_child(panel)
	NeonMenuStyle.glass_panel(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	panel.add_child(col)
	_title = Label.new()
	_title.text = title_text.to_upper()
	_title.theme_type_variation = UiTheme.MENU_TITLE
	col.add_child(_title)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(250.0, 0.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	col.add_child(_scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	_scroll.add_child(list)
	list.minimum_size_changed.connect(_fit)
	_hint = Label.new()
	_hint.add_theme_font_override("font", UiFonts.mono())
	_hint.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL)
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	col.add_child(_hint)
	InputHint.attach(_hint, hint_text, pad_hint)


func set_title(text: String) -> void:
	_title.text = text.to_upper()


## Width of the list area (screen width 640); the default fits long entries.
func set_list_width(pixels: float) -> void:
	_scroll.custom_minimum_size.x = pixels


## Maximum height of the list area (screen height 360); below that it grows with the content.
func limit_height(pixels: float) -> void:
	_max_height = pixels
	_fit()


func _fit() -> void:
	_scroll.custom_minimum_size.y = minf(list.get_combined_minimum_size().y, _max_height)


## Scrolls entry [param c] into the visible area.
func scroll_to(c: Control) -> void:
	_scroll.ensure_control_visible(c)


func add_button(label: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.theme_type_variation = UiTheme.MENU_ENTRY
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	list.add_child(b)
	NeonMenuStyle.glassify.call_deferred(b)
	return b


func add_card(
	title_text: String, sub_text: String, image: String, cb: Callable, sub2: String = ""
) -> CardButton:
	var c := CardButton.new()
	c.set_card(title_text, sub_text, image, sub2)
	c.pressed.connect(cb)
	list.add_child(c)
	return c


func clear_list() -> void:
	for c: Node in list.get_children():
		list.remove_child(c)
		c.queue_free()


## Focuses the first button (keyboard and gamepad).
func focus_first() -> void:
	for c: Node in list.get_children():
		if c is Button and not (c as Button).disabled:
			(c as Button).grab_focus()
			return


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
