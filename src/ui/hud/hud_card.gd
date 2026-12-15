class_name HudCard
extends PanelContainer
## A small glass card in the HUD for keyboard-driven panels (inventory, orders, mini-games),
## in the look of the chosen HUD style. The panels write all their text into [member label];
## its first line ("INVENTAR  [I]") is shown as a title with a key chip. Hidden until opened.

const MARGIN := 10.0
const PAD := Vector2(9, 6)
## Below the profile card in the top left, below the mission card in the top right.
const TOP := 56.0
const TOP_RIGHT := 142.0

var label := Label.new()
## Pad layout ([PadHud]): the button that opens the card (Xbox names), key tokens of the text
## and their pad buttons ({"[Enter]": "A"}), and whether list numbers 1–4 are D-pad arrows.
var pad_key := ""
var pad_keys := {}
var pad_digits := false
var _pad := false
var _title := Label.new()
var _key := Label.new()
var _body := Label.new()
var _shown := ""
## [member PadBinds.revision] shown last.
var _binds := -1


## [param right]: in the top right corner instead of the top left.
func _init(card_name: String, width: float, _top: float, right := false) -> void:
	name = card_name
	theme = UiTheme.build()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_preset(Control.PRESET_TOP_RIGHT if right else Control.PRESET_TOP_LEFT)
	if right:
		grow_horizontal = Control.GROW_DIRECTION_BEGIN
		offset_left = -MARGIN - width
		offset_right = -MARGIN
	else:
		offset_left = MARGIN
		offset_right = MARGIN + width
	offset_top = TOP_RIGHT if right else TOP
	# The panels fill this label; it is not drawn, [method _sync] splits it up.
	label.visible = false
	add_child(label)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	_style_label(_title, UiFonts.sans_medium(), HudParts.SIZE + 1, NeonPalette.UI_TEXT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_style_label(_key, UiFonts.mono_medium(), HudParts.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	head.add_child(_key)
	box.add_child(head)
	box.add_child(HudParts.bar(Color(NeonPalette.NEON_VIOLET, 0.5), 1.0))
	_style_label(_body, UiFonts.mono(), HudParts.SIZE, NeonPalette.UI_TEXT)
	box.add_child(_body)
	add_child(box)


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	_restyle()


func _process(_delta: float) -> void:
	if (
		visible
		and (label.text != _shown or PadMode.active() != _pad or _binds != PadBinds.revision)
	):
		_sync()


## Title, key and body of [param text]: "INVENTAR  [I]\n…" -> ["Inventar", "I", "…"].
static func split(text: String) -> Array:
	var lines := text.split("\n")
	var head := lines[0].strip_edges()
	var key := ""
	var at := head.rfind("[")
	if head.ends_with("]") and at > 0:
		key = head.substr(at + 1, head.length() - at - 2)
		head = head.left(at).strip_edges()
	var title := head.to_lower()
	if not title.is_empty():
		title = title.left(1).to_upper() + title.substr(1)
	return [title, key, "\n".join(lines.slice(1))]


func _sync() -> void:
	_shown = label.text
	_pad = PadMode.active()
	_binds = PadBinds.revision
	var parts := split(_shown)
	_title.text = parts[0]
	_key.text = parts[1]
	_body.text = parts[2]
	if _pad and not pad_key.is_empty():
		_key.text = PadMode.text(pad_key)
		_body.text = PadGlyphs.card_text(_body.text, PadMode.family(), pad_keys, pad_digits)
	_key.visible = not _key.text.is_empty()


func _restyle() -> void:
	var style: int = Settings.data.display.hud_style
	# Cards always need a background, also in the frameless style.
	if style == SettingsOptions.HudStyle.SCHLICHT:
		style = SettingsOptions.HudStyle.GEDAEMPFT
	var look := HudLook.of(style)
	add_theme_stylebox_override("panel", HudParts.glass_box(look, look.profile, 6, PAD))
	HudSheen.attach(self, look.profile, 6, look.glow > 0)


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		_restyle()


static func _style_label(out: Label, font: Font, size: int, color: Color) -> void:
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		out.add_theme_font_override("font", font)
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)


## true if [param event] is a fresh press of [param keycode].
static func pressed(event: InputEvent, keycode: Key) -> bool:
	var key := event as InputEventKey
	return key != null and key.pressed and not key.echo and key.physical_keycode == keycode


## The digit 1–9 of a fresh key press, 0 for anything else.
static func digit(event: InputEvent) -> int:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return 0
	var n := int(key.physical_keycode) - int(KEY_0)
	return n if n >= 1 and n <= 9 else 0
