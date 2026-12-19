class_name AvatarUiStyle
extends RefCounted
## Editor building blocks in the style of the game menus ([UiTheme], [NeonButton], [TitleFlicker]).

const SMALL := 8
const HEADER := 14


## Theme of the game menus in the compact size.
static func theme() -> Theme:
	var t := UiTheme.build(true)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	return t


## Section title in Plex Sans Medium (unified with menus & settings).
static func title(text: String, size: int = 11) -> Label:
	var l := Label.new()
	l.text = text
	var f := UiFonts.sans_medium()
	if f != null:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", NeonPalette.MOON)
	return l


## Category heading in Plex Sans Medium.
static func heading(text: String) -> Label:
	var l := caption(text, NeonMenuStyle.heading_color)
	var f := UiFonts.sans_medium()
	if f != null:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", SMALL)
	return l


## Kleine Zwischenzeile in Akzentfarbe.
static func caption(text: String, color: Color = NeonPalette.UI_ACCENT) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_color_override("font_color", color)
	return l


## Neon button from the main menu.
static func button(text: String, toggle: bool = false) -> NeonButton:
	var b := NeonButton.new()
	b.text = text
	b.toggle_mode = toggle
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b


## Color swatch: rounded chip; bright rim when selected or hovered.
static func swatch(color: Color, selected: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(14, 14)
	var edge: Color = NeonPalette.MOON if selected else Color(NeonPalette.NEON_VIOLET, 0.45)
	for state: String in ["normal", "hover", "pressed"]:
		var rim: Color = NeonPalette.NEON_CYAN if state == "hover" else edge
		var box := NeonMenuStyle.box(
			color, rim, 6, 3.0 if selected else 0.0, 0.0, 0.0, 2 if selected else 1
		)
		b.add_theme_stylebox_override(state, box)
	var focus := NeonMenuStyle.box(Color(color, 0.0), NeonPalette.UI_TEXT, 6, 3.0, 0.0, 0.0, 2)
	b.add_theme_stylebox_override("focus", focus)
	return b


## Background: animated skyline from the main menu.
static func backdrop() -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/menu_background.gdshader")
	mat.set_shader_parameter("sky_top", NeonPalette.NIGHT_SKY)
	mat.set_shader_parameter("sky_bottom", NeonPalette.NEON_VIOLET.darkened(0.7))
	mat.set_shader_parameter("star_color", NeonPalette.MOON)
	mat.set_shader_parameter("skyline_far", NeonPalette.FOG)
	mat.set_shader_parameter("skyline_near", NeonPalette.NIGHT_SKY)
	mat.set_shader_parameter("window_warm", NeonPalette.WINDOW_WARM)
	mat.set_shader_parameter("window_cool", NeonPalette.WINDOW_COOL)
	r.material = mat
	return r
