class_name MenuScreen
extends Control
## Shared frame for neon-style overlays: darkened background, narrow panel in the
## center, title in Plex Medium, button list below, hint line at the bottom. ESC/B closes.

signal closed

## Margin kept free above and below the panel.
const WINDOW_MARGIN := 12.0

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
	dim.color = Color(NeonPalette.NIGHT_SKY, 0.60)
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
	resized.connect(_fit)
	_hint = Label.new()
	_hint.visible = false
	col.add_child(_hint)
	InputHint.attach(_hint, hint_text, pad_hint)
	var bar := HintBar.new(6, 8)
	bar.set_hints(_hint_pairs(hint_text), _hint_pairs(pad_hint))
	col.add_child(bar)


func set_title(text: String) -> void:
	_title.text = text.to_upper()


## Width of the list area (screen width 640); the default fits long entries.
func set_list_width(pixels: float) -> void:
	_scroll.custom_minimum_size.x = pixels


## Maximum height of the list area (screen height 360); below that it grows with the content.
## The list never gets taller than the window allows, so it scrolls in a flat window.
func limit_height(pixels: float) -> void:
	_max_height = pixels
	_fit()


## Height of the list area: the content, but at most [param max_height] and at most what is
## left of [param window] after [param chrome] (title, hints, padding) and the margins.
static func list_height(content: float, max_height: float, window: float, chrome: float) -> float:
	var room := maxf(window - chrome - 2.0 * WINDOW_MARGIN, 40.0)
	return minf(content, minf(max_height, room))


func _fit() -> void:
	var chrome := panel.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var window := size.y if size.y > 0.0 else 360.0
	_scroll.custom_minimum_size.y = list_height(
		list.get_combined_minimum_size().y, _max_height, window, chrome
	)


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
	NeonMenuStyle.glassify.call_deferred(c)
	return c


## Splits menu hint strings like "Esc zurück · Enter wählen" into `[key, verb]` pairs.
static func _hint_pairs(text: String) -> Array:
	var out: Array = []
	for part: String in text.split("·", false):
		var s := part.strip_edges()
		if s.is_empty():
			continue
		var colon := s.find(": ")
		if colon > 0 and colon <= 14:
			out.append([s.substr(0, colon), s.substr(colon + 2)])
			continue
		var sp := s.find(" ")
		if sp > 0 and sp <= 12:
			out.append([s.substr(0, sp), s.substr(sp + 1)])
		else:
			out.append(["", s])
	return out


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
