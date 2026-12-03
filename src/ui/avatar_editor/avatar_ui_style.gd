class_name AvatarUiStyle
extends RefCounted
## Bausteine des Editors im Stil der Spielmenüs ([UiTheme], [NeonButton], [TitleFlicker]).

const SMALL := 8
const HEADER := 14


## Theme der Spielmenüs in der kompakten Größe.
static func theme() -> Theme:
	var t := UiTheme.build(true)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	return t


## Blinkender Neon-Titel wie im Hauptmenü.
static func title(text: String, size: int = HEADER) -> Label:
	var l := TitleFlicker.new()
	l.text = text
	l.add_theme_font_override("font", UiFonts.title())
	l.add_theme_font_size_override("font_size", size)
	return l


## Überschrift der Kategorie (ohne Flackern).
static func heading(text: String) -> Label:
	var l := caption(text)
	l.add_theme_font_override("font", UiFonts.title())
	l.add_theme_font_size_override("font_size", SMALL)
	return l


## Kleine Zwischenzeile in Akzentfarbe.
static func caption(text: String, color: Color = NeonPalette.UI_ACCENT) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_color_override("font_color", color)
	return l


## Neon-Knopf aus dem Hauptmenü.
static func button(text: String, toggle: bool = false) -> NeonButton:
	var b := NeonButton.new()
	b.text = text
	b.toggle_mode = toggle
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b


## Farbfeld: Fläche in der Farbe; gewählt pinker Rand, fokussiert heller Rand.
static func swatch(color: Color, selected: bool) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(14, 14)
	var edge: Color = NeonPalette.UI_FOCUS if selected else NeonPalette.SIGN_PANEL
	for state: String in ["normal", "hover", "pressed"]:
		var rim: Color = NeonPalette.UI_ACCENT if state == "hover" else edge
		var box := UiTheme.box(color, rim)
		box.set_content_margin_all(0)
		b.add_theme_stylebox_override(state, box)
	var focus := UiTheme.box(Color(color, 0.0), NeonPalette.UI_TEXT)
	focus.set_border_width_all(2)
	focus.set_content_margin_all(0)
	b.add_theme_stylebox_override("focus", focus)
	return b


## Hintergrund: animierte Skyline aus dem Hauptmenü.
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
