class_name PhonePairCard
extends PanelContainer
## Glass card beside the pause menu: the pairing QR code of [HandyHost] in a light frame,
## a short hint and a live line how many phones are connected. Hidden without a host.

## Pixels per QR module (640 × 360 canvas: about 120 px for the code).
const MODULE_PX := 2
const PULSE_SECONDS := 1.6

var _code: TextureRect
var _status: Label
var _dot: Panel
var _shown_link: String = ""
var _time: float = 0.0


func _init() -> void:
	name = "PhonePairCard"
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(9.0))
	process_mode = Node.PROCESS_MODE_ALWAYS
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	add_child(col)
	var brand := _label("NIVOS", NeonPalette.NEON_CYAN, UiFonts.mono_medium())
	col.add_child(brand)
	var title := Label.new()
	title.text = "HANDY KOPPELN"
	title.theme_type_variation = UiTheme.MENU_TITLE
	col.add_child(title)
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override("panel", _frame_style())
	col.add_child(frame)
	_code = TextureRect.new()
	_code.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_code.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	frame.add_child(_code)
	var hint := _label(
		"Mit NivOS oder der Handykamera\nscannen – ohne Konto.", NeonPalette.UI_TEXT_DIM
	)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	col.add_child(row)
	_dot = Panel.new()
	_dot.custom_minimum_size = Vector2(5, 5)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_dot)
	_status = _label("", NeonPalette.UI_TEXT)
	row.add_child(_status)


func _ready() -> void:
	NeonMenuStyle.glass_panel(self)
	_refresh(0.0)


func _process(delta: float) -> void:
	_refresh(delta)


func _refresh(delta: float) -> void:
	var host := HandyHost.active
	var link := "" if host == null else host.pairing_link()
	visible = not link.is_empty()
	if link.is_empty():
		return
	if link != _shown_link:
		_shown_link = link
		_code.texture = ImageTexture.create_from_image(AppTab.image(link, MODULE_PX, 0))
	var count := host.phone_count()
	var on := count > 0
	_status.text = (
		("%d Handy verbunden" % count if count == 1 else "%d Handys verbunden" % count)
		if on
		else "Wartet auf dein Handy …"
	)
	_time = fmod(_time + delta, PULSE_SECONDS)
	var color := NeonPalette.SIGNAL_GREEN if on else NeonPalette.NEON_CYAN
	# Waiting pulses softly, connected glows steady.
	var alpha := 1.0 if on else 0.45 + 0.55 * absf(sin(_time / PULSE_SECONDS * PI))
	var dot := StyleBoxFlat.new()
	dot.bg_color = Color(color, alpha)
	dot.set_corner_radius_all(3)
	dot.shadow_color = Color(color, 0.5 * alpha)
	dot.shadow_size = 3
	_dot.add_theme_stylebox_override("panel", dot)


## Light, rounded frame with a cyan glow: the code itself needs a light quiet zone.
static func _frame_style() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = NeonPalette.UI_TEXT
	b.set_corner_radius_all(6)
	b.set_content_margin_all(7)
	b.border_color = Color(NeonPalette.NEON_CYAN, 0.9)
	b.set_border_width_all(1)
	b.shadow_color = Color(NeonPalette.NEON_CYAN, 0.35)
	b.shadow_size = 6
	return b


func _label(text: String, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UiFonts.mono() if font == null else font)
	l.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL)
	l.add_theme_color_override("font_color", color)
	return l
