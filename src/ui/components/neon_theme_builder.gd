class_name NeonThemeBuilder
extends RefCounted
## Baut das zentrale Neon-Theme für UI-Knoten auf.
##
## Reine Hilfsklasse (statisch): Farben stammen ausschließlich aus [NeonPalette],
## damit hier kein Farbliteral vorkommt. Ecken sind hart (Radius 0), Rand 2 px.

const FONT_PATH: String = "res://assets/fonts/Silkscreen-Regular.ttf"
const FONT_SIZE: int = 16
const BORDER: int = 2


## Ergibt ein fertiges Theme mit Schrift, Label, Button, Panel, Slider, CheckButton.
static func build() -> Theme:
	return UiTheme.build()


## Altes Pixel-Theme (nur noch für Vergleiche und Tests).
static func build_legacy() -> Theme:
	var theme := Theme.new()
	if ResourceLoader.exists(FONT_PATH):
		theme.default_font = load(FONT_PATH) as Font
	theme.default_font_size = FONT_SIZE
	_add_label(theme)
	_add_button(theme)
	_add_panel(theme)
	_add_slider(theme)
	_add_check_button(theme)
	_add_tabs(theme)
	return theme


## Flache Fläche mit Rand und festen Content-Marginals.
static func make_box(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(BORDER)
	box.set_corner_radius_all(0)
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 4.0
	box.content_margin_bottom = 4.0
	return box


## Label in Grundtextfarbe.
static func _add_label(theme: Theme) -> void:
	theme.set_color("font_color", "Label", NeonPalette.UI_TEXT)


## Button: Hover und Fokus in Fokusfarbe, Druck in Akzentfarbe.
static func _add_button(theme: Theme) -> void:
	theme.set_color("font_color", "Button", NeonPalette.UI_TEXT)
	theme.set_color("font_hover_color", "Button", NeonPalette.UI_FOCUS)
	theme.set_color("font_focus_color", "Button", NeonPalette.UI_FOCUS)
	theme.set_color("font_pressed_color", "Button", NeonPalette.UI_ACCENT)
	theme.set_color("font_disabled_color", "Button", NeonPalette.UI_TEXT_DIM)
	var transparent := Color(NeonPalette.NIGHT_SKY, 0.0)
	theme.set_stylebox("normal", "Button", make_box(transparent, NeonPalette.UI_ACCENT))
	theme.set_stylebox(
		"hover", "Button", make_box(Color(NeonPalette.NIGHT_SKY, 0.85), NeonPalette.UI_FOCUS)
	)
	# Fokus wird über den normal-Stil gezeichnet, deshalb bleibt er transparent.
	theme.set_stylebox("focus", "Button", make_box(transparent, NeonPalette.UI_FOCUS))
	theme.set_stylebox(
		"pressed", "Button", make_box(Color(NeonPalette.FOG, 0.9), NeonPalette.UI_FOCUS)
	)
	theme.set_stylebox("disabled", "Button", make_box(transparent, NeonPalette.UI_TEXT_DIM))


## Panel und PanelContainer in Nachtblau mit Akzentrand.
static func _add_panel(theme: Theme) -> void:
	var panel := make_box(Color(NeonPalette.NIGHT_SKY, 0.92), NeonPalette.UI_ACCENT)
	theme.set_stylebox("panel", "Panel", panel)
	theme.set_stylebox("panel", "PanelContainer", panel)


## Slider: dünne Spur, Füllbereich in Akzent- bzw. Fokusfarbe.
static func _add_slider(theme: Theme) -> void:
	var slider := make_box(NeonPalette.AMBIENT, NeonPalette.AMBIENT)
	slider.content_margin_top = 2.0
	slider.content_margin_bottom = 2.0
	theme.set_stylebox("slider", "HSlider", slider)
	theme.set_stylebox(
		"grabber_area", "HSlider", make_box(NeonPalette.UI_ACCENT, NeonPalette.UI_ACCENT)
	)
	theme.set_stylebox(
		"grabber_area_highlight", "HSlider", make_box(NeonPalette.UI_FOCUS, NeonPalette.UI_FOCUS)
	)


## CheckButton wie der Button, nur ohne Druck- und Deaktivierungs-Farben.
static func _add_check_button(theme: Theme) -> void:
	theme.set_color("font_color", "CheckButton", NeonPalette.UI_TEXT)
	theme.set_color("font_hover_color", "CheckButton", NeonPalette.UI_FOCUS)
	theme.set_color("font_focus_color", "CheckButton", NeonPalette.UI_FOCUS)
	var transparent := Color(NeonPalette.NIGHT_SKY, 0.0)
	theme.set_stylebox("normal", "CheckButton", make_box(transparent, NeonPalette.UI_ACCENT))
	theme.set_stylebox(
		"hover", "CheckButton", make_box(Color(NeonPalette.NIGHT_SKY, 0.85), NeonPalette.UI_FOCUS)
	)
	theme.set_stylebox("focus", "CheckButton", make_box(transparent, NeonPalette.UI_FOCUS))


## TabContainer: dunkles Panel, aktiver Reiter mit Fokusrand, inaktive gedimmt.
static func _add_tabs(theme: Theme) -> void:
	var transparent := Color(NeonPalette.NIGHT_SKY, 0.0)
	theme.set_stylebox("panel", "TabContainer", make_box(transparent, NeonPalette.AMBIENT))
	theme.set_stylebox(
		"tab_selected", "TabContainer", make_box(NeonPalette.FOG, NeonPalette.UI_FOCUS)
	)
	theme.set_stylebox("tab_unselected", "TabContainer", make_box(transparent, NeonPalette.AMBIENT))
	theme.set_stylebox("tab_hovered", "TabContainer", make_box(transparent, NeonPalette.UI_ACCENT))
	theme.set_stylebox("tab_focus", "TabContainer", make_box(transparent, NeonPalette.UI_FOCUS))
	theme.set_color("font_selected_color", "TabContainer", NeonPalette.UI_FOCUS)
	theme.set_color("font_unselected_color", "TabContainer", NeonPalette.UI_TEXT_DIM)
	theme.set_color("font_hovered_color", "TabContainer", NeonPalette.UI_TEXT)
