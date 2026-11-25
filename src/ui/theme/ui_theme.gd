class_name UiTheme
extends RefCounted
## Gemeinsames Theme aller Menüs und des Bau-Modus: Plex-Schrift, dünne Neonkanten
## statt voller Flächen, halbtransparente Hintergründe. Farben nur aus [NeonPalette].
##
## Schärfe: Die Oberfläche liegt in Fensterauflösung (Stretch „canvas_items“), nur die
## 3D-Welt wird in 640×360 gerendert. Plex wird deshalb beim Skalieren neu gerastert und
## bleibt scharf; Graustufen-Antialiasing und leichtes Hinting kommen aus dem Import.

const BORDER := 1
const PANEL_ALPHA := 0.78


## Fertiges Theme für Label, Button, Panel, Slider, Tabs, Tooltip, Eingabefelder.
## [param compact]: kleinere Schrift und Abstände (Unterwerkzeug-Zeile im Bau-Modus).
static func build(compact: bool = false) -> Theme:
	var theme := Theme.new()
	var font := UiFonts.sans()
	if font != null:
		theme.default_font = font
	var pad := 1.0 if compact else 4.0
	theme.default_font_size = UiFonts.SIZE_SMALL - 1 if compact else UiFonts.SIZE
	_labels(theme)
	_buttons(theme, pad)
	_panels(theme)
	_inputs(theme, pad)
	_slider(theme)
	_tabs(theme)
	return theme


## Flächenfarbe plus dünner Rand; wenig Innenabstand.
static func box(bg: Color, edge: Color, pad: float = 4.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = edge
	b.set_border_width_all(BORDER)
	b.set_corner_radius_all(0)
	b.content_margin_left = pad + 2.0
	b.content_margin_right = pad + 2.0
	b.content_margin_top = pad - 1.0
	b.content_margin_bottom = pad - 1.0
	return b


## Nur eine Neonkante (unten), sonst durchsichtig – für Leisten.
static func underline(edge: Color) -> StyleBoxFlat:
	var b := box(Color(NeonPalette.NIGHT_SKY, 0.0), edge, 4.0)
	b.set_border_width_all(0)
	b.border_width_bottom = BORDER
	return b


static func _labels(theme: Theme) -> void:
	theme.set_color("font_color", "Label", NeonPalette.UI_TEXT)
	theme.set_font_size("font_size", "Label", UiFonts.SIZE)
	theme.set_font("font", "TooltipLabel", UiFonts.sans())
	theme.set_font_size("font_size", "TooltipLabel", UiFonts.SIZE_SMALL)
	theme.set_stylebox(
		"panel", "TooltipPanel", box(Color(NeonPalette.NIGHT_SKY, 0.95), NeonPalette.UI_ACCENT, 3.0)
	)


static func _buttons(theme: Theme, pad: float) -> void:
	var clear := Color(NeonPalette.NIGHT_SKY, 0.0)
	var dim := Color(NeonPalette.NIGHT_SKY, 0.55)
	for kind: String in ["Button", "CheckButton", "CheckBox", "OptionButton"]:
		theme.set_color("font_color", kind, NeonPalette.UI_TEXT)
		theme.set_color("font_hover_color", kind, NeonPalette.UI_ACCENT)
		theme.set_color("font_focus_color", kind, NeonPalette.UI_ACCENT)
		theme.set_color("font_pressed_color", kind, NeonPalette.UI_ACCENT)
		theme.set_color("font_disabled_color", kind, NeonPalette.UI_TEXT_DIM)
		theme.set_stylebox("normal", kind, box(clear, Color(NeonPalette.AMBIENT, 0.9), pad))
		theme.set_stylebox("hover", kind, box(dim, NeonPalette.UI_ACCENT, pad))
		theme.set_stylebox("focus", kind, box(clear, NeonPalette.UI_FOCUS, pad))
		theme.set_stylebox(
			"pressed", kind, box(Color(NeonPalette.FOG, 0.8), NeonPalette.UI_ACCENT, pad)
		)
		theme.set_stylebox("disabled", kind, box(clear, Color(NeonPalette.AMBIENT, 0.5), pad))
		theme.set_font_size("font_size", kind, theme.default_font_size)
		theme.set_constant("icon_max_width", kind, theme.default_font_size)


static func _panels(theme: Theme) -> void:
	var p := box(Color(NeonPalette.NIGHT_SKY, PANEL_ALPHA), Color(NeonPalette.UI_ACCENT, 0.7), 5.0)
	theme.set_stylebox("panel", "Panel", p)
	theme.set_stylebox("panel", "PanelContainer", p)


static func _inputs(theme: Theme, pad: float) -> void:
	var field := box(Color(NeonPalette.NIGHT_SKY, 0.8), NeonPalette.AMBIENT, pad)
	theme.set_stylebox("normal", "LineEdit", field)
	theme.set_stylebox("focus", "LineEdit", box(field.bg_color, NeonPalette.UI_ACCENT, pad))
	theme.set_color("font_color", "LineEdit", NeonPalette.UI_TEXT)
	theme.set_color("caret_color", "LineEdit", NeonPalette.UI_ACCENT)
	theme.set_font("font", "LineEdit", UiFonts.mono())


static func _slider(theme: Theme) -> void:
	var track := box(NeonPalette.AMBIENT, NeonPalette.AMBIENT, 1.0)
	theme.set_stylebox("slider", "HSlider", track)
	var fill := box(NeonPalette.UI_ACCENT, NeonPalette.UI_ACCENT, 1.0)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox(
		"grabber_area_highlight", "HSlider", box(NeonPalette.UI_FOCUS, NeonPalette.UI_FOCUS, 1.0)
	)


static func _tabs(theme: Theme) -> void:
	var clear := Color(NeonPalette.NIGHT_SKY, 0.0)
	theme.set_stylebox("panel", "TabContainer", box(clear, NeonPalette.AMBIENT))
	theme.set_stylebox("tab_selected", "TabContainer", underline(NeonPalette.UI_ACCENT))
	theme.set_stylebox("tab_unselected", "TabContainer", underline(NeonPalette.AMBIENT))
	theme.set_stylebox("tab_hovered", "TabContainer", underline(NeonPalette.UI_TEXT_DIM))
	theme.set_stylebox("tab_focus", "TabContainer", underline(NeonPalette.UI_FOCUS))
	theme.set_color("font_selected_color", "TabContainer", NeonPalette.UI_ACCENT)
	theme.set_color("font_unselected_color", "TabContainer", NeonPalette.UI_TEXT_DIM)
	theme.set_color("font_hovered_color", "TabContainer", NeonPalette.UI_TEXT)
