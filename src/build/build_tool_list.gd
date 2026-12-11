class_name BuildToolList
extends VBoxContainer
## Tool list of the build mode in the style of the main menu (entries with a bar on the
## left), with a help box below: what the chosen tool does and when it works,
## for houses with a preview image of the chosen model.

signal tool_pressed(id: StringName)
## The list was folded in or out; [width] is the space it takes now.
signal collapsed_changed(width: float)

const WIDTH := 140.0
## Below the minimap (top left).
const TOP := 112.0
const ENTRY_HEIGHT := 13.0

var buttons := {}
var collapsed := false

var _title := Label.new()
var _text := Label.new()
var _thumb := TextureRect.new()
var _help := PanelContainer.new()
var _fold := Button.new()


func _init(tools: Array) -> void:
	name = "Werkzeuge"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	offset_left = 6.0
	offset_top = TOP
	custom_minimum_size.x = WIDTH
	add_theme_constant_override("separation", 1)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fold.name = "Einklappen"
	_fold.text = "◀ Werkzeuge"
	_fold.tooltip_text = "Werkzeugliste ein-/ausklappen (H)"
	_fold.focus_mode = Control.FOCUS_NONE
	_fold.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_fold.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_fold.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL)
	_fold.pressed.connect(toggle_collapsed)
	add_child(_fold)
	var group := ButtonGroup.new()
	for t: Array in tools:
		var id: StringName = t[0]
		var b := Button.new()
		b.name = str(id)
		b.text = str(t[1])
		b.theme_type_variation = UiTheme.MENU_ENTRY
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = ENTRY_HEIGHT
		b.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL + 1)
		b.pressed.connect(func() -> void: tool_pressed.emit(id))
		add_child(b)
		buttons[id] = b
	_build_help()


## Entries like the main menu, but with less height (theme is only known in the tree).
func _ready() -> void:
	for b: Button in buttons.values():
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			var sb := b.get_theme_stylebox(state, UiTheme.MENU_ENTRY) as StyleBoxFlat
			if sb == null:
				continue
			var small := sb.duplicate() as StyleBoxFlat
			small.content_margin_top = 1.0
			small.content_margin_bottom = 1.0
			small.content_margin_left = 8.0
			b.add_theme_stylebox_override(state, small)


func _build_help() -> void:
	_help.name = "Hilfe"
	_help.add_theme_stylebox_override(
		"panel",
		UiTheme.box(Color(NeonPalette.NIGHT_SKY, 0.78), Color(NeonPalette.UI_ACCENT, 0.4), 4.0)
	)
	add_child(_help)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	_help.add_child(col)
	_title.theme_type_variation = UiTheme.MENU_TITLE
	_title.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL + 1)
	col.add_child(_title)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumb.custom_minimum_size = Vector2(0.0, 44.0)
	_thumb.visible = false
	col.add_child(_thumb)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = WIDTH - 8.0
	_text.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL - 1)
	_text.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_text.add_theme_constant_override("line_spacing", -2)
	col.add_child(_text)


## Folds the list in (only the small button stays) or out again.
func toggle_collapsed() -> void:
	collapsed = not collapsed
	for c: Node in get_children():
		if c != _fold and c is Control:
			(c as Control).visible = not collapsed
	if not collapsed:
		_help.visible = not _text.text.is_empty() and not collapsed
		_thumb.visible = _thumb.texture != null
	_fold.text = "▶" if collapsed else "◀ Werkzeuge"
	custom_minimum_size.x = 0.0 if collapsed else WIDTH
	size.x = 0.0
	collapsed_changed.emit(_fold.get_combined_minimum_size().x if collapsed else WIDTH)


## Shows title and help of a tool.
func show_help(id: StringName, title: String) -> void:
	_title.text = title.to_upper()
	_text.text = BuildHelp.text_of(id)
	_help.visible = not _text.text.is_empty()


## Preview image (house model); null hides it.
func show_thumb(tex: Texture2D) -> void:
	_thumb.texture = tex
	_thumb.visible = tex != null
