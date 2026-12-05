class_name UiTheme
extends RefCounted
## Gemeinsames Theme aller Menüs und des Bau-Modus: Plex-Schrift, Neonkanten,
## dunkle halbtransparente Flächen; Fokus pink, Hover und Auswahl cyan gefüllt.
## Farben nur aus [NeonPalette].
##
## Schärfe: Die Oberfläche liegt in Fensterauflösung (Stretch „canvas_items“), nur die
## 3D-Welt wird in 640×360 gerendert. Plex wird deshalb beim Skalieren neu gerastert und
## bleibt scharf; Graustufen-Antialiasing und leichtes Hinting kommen aus dem Import.

const BORDER := 1
## Kantenbreite von Knöpfen unter Maus, Fokus und gewählt.
const STRONG_BORDER := 2
const PANEL_ALPHA := 0.94
## Typ-Variante für Menüeinträge („Leitsystem“): ohne Kasten, Leiste links, Fokus pink.
const MENU_ENTRY := &"MenuEntry"
## Typ-Variante für Überschriften in Menüs: Plex Medium in Großbuchstaben, Akzentfarbe.
const MENU_TITLE := &"MenuTitle"
## Breite der Leiste links an Menüeinträgen (normal, mit Fokus).
const BAR := 2
const BAR_STRONG := 4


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
	_menu_entries(theme)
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
	var normal := box(Color(NeonPalette.FOG, 0.92), Color(NeonPalette.UI_ACCENT, 0.75), pad)
	var hover := _strong(NeonPalette.AMBIENT, NeonPalette.UI_ACCENT, pad)
	var focus := _strong(Color(NeonPalette.UI_FOCUS, 0.3), NeonPalette.UI_FOCUS, pad)
	var pressed := _strong(Color(NeonPalette.UI_ACCENT, 0.3), NeonPalette.UI_ACCENT, pad)
	var disabled := box(Color(NeonPalette.NIGHT_SKY, 0.8), NeonPalette.AMBIENT, pad)
	for kind: String in ["Button", "CheckButton", "CheckBox", "OptionButton"]:
		theme.set_color("font_color", kind, NeonPalette.UI_TEXT)
		theme.set_color("font_hover_color", kind, NeonPalette.UI_TEXT)
		theme.set_color("font_focus_color", kind, NeonPalette.UI_TEXT)
		theme.set_color("font_pressed_color", kind, NeonPalette.UI_ACCENT)
		theme.set_color("font_hover_pressed_color", kind, NeonPalette.UI_ACCENT)
		theme.set_color("font_disabled_color", kind, NeonPalette.UI_TEXT_DIM)
		theme.set_stylebox("normal", kind, normal)
		theme.set_stylebox("hover", kind, hover)
		theme.set_stylebox("focus", kind, focus)
		theme.set_stylebox("pressed", kind, pressed)
		theme.set_stylebox("disabled", kind, disabled)
		theme.set_font_size("font_size", kind, theme.default_font_size)
		theme.set_constant("icon_max_width", kind, theme.default_font_size)


## Wie [method box], aber mit breiter Kante.
static func _strong(bg: Color, edge: Color, pad: float) -> StyleBoxFlat:
	var b := box(bg, edge, pad)
	b.set_border_width_all(STRONG_BORDER)
	return b


## Schild-Fläche: fast deckend, dünner Rand, oben eine kräftige Akzentkante.
static func sign_box(edge: Color, pad: float = 5.0) -> StyleBoxFlat:
	var b := box(Color(NeonPalette.NIGHT_SKY, PANEL_ALPHA), Color(edge, 0.55), pad)
	b.border_width_top = STRONG_BORDER
	b.border_color = edge
	b.content_margin_top = pad + 1.0
	return b


static func _panels(theme: Theme) -> void:
	var p := sign_box(NeonPalette.UI_ACCENT)
	theme.set_stylebox("panel", "Panel", p)
	theme.set_stylebox("panel", "PanelContainer", p)


static func _inputs(theme: Theme, pad: float) -> void:
	var field := box(Color(NeonPalette.FOG, 0.92), Color(NeonPalette.UI_ACCENT, 0.75), pad)
	theme.set_stylebox("normal", "LineEdit", field)
	var focus := _strong(Color(NeonPalette.NIGHT_SKY, 0.0), NeonPalette.UI_FOCUS, pad)
	theme.set_stylebox("focus", "LineEdit", focus)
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


## Menüeintrag: Text links, keine Kastenkante, nur eine Leiste am linken Rand.
## Fokus = pinke breite Leiste auf getönter Fläche, Hover = cyan.
static func _menu_entries(theme: Theme) -> void:
	theme.set_type_variation(MENU_ENTRY, "Button")
	theme.set_stylebox(
		"normal",
		MENU_ENTRY,
		_bar(Color(NeonPalette.NIGHT_SKY, 0.55), Color(NeonPalette.UI_TEXT_DIM, 0.5), BAR)
	)
	theme.set_stylebox(
		"hover", MENU_ENTRY, _bar(Color(NeonPalette.FOG, 0.9), NeonPalette.UI_ACCENT, BAR_STRONG)
	)
	theme.set_stylebox(
		"focus",
		MENU_ENTRY,
		_bar(Color(NeonPalette.UI_FOCUS, 0.22), NeonPalette.UI_FOCUS, BAR_STRONG)
	)
	theme.set_stylebox(
		"pressed",
		MENU_ENTRY,
		_bar(Color(NeonPalette.UI_FOCUS, 0.35), NeonPalette.UI_FOCUS, BAR_STRONG)
	)
	theme.set_stylebox(
		"disabled", MENU_ENTRY, _bar(Color(NeonPalette.NIGHT_SKY, 0.4), NeonPalette.AMBIENT, BAR)
	)
	theme.set_color("font_color", MENU_ENTRY, NeonPalette.UI_TEXT)
	theme.set_color("font_hover_color", MENU_ENTRY, NeonPalette.UI_TEXT)
	theme.set_color("font_focus_color", MENU_ENTRY, NeonPalette.MOON)
	theme.set_color("font_pressed_color", MENU_ENTRY, NeonPalette.UI_FOCUS)
	theme.set_color("font_disabled_color", MENU_ENTRY, NeonPalette.UI_TEXT_DIM)
	var medium := UiFonts.sans_medium()
	if medium != null:
		theme.set_font("font", MENU_ENTRY, medium)
	theme.set_font_size("font_size", MENU_ENTRY, UiFonts.SIZE + 1)
	theme.set_type_variation(MENU_TITLE, "Label")
	if medium != null:
		theme.set_font("font", MENU_TITLE, medium)
	theme.set_font_size("font_size", MENU_TITLE, UiFonts.SIZE + 1)
	theme.set_color("font_color", MENU_TITLE, NeonPalette.UI_ACCENT)


## Fläche mit farbiger Leiste links, sonst ohne Kante.
static func _bar(bg: Color, edge: Color, width: int) -> StyleBoxFlat:
	var b := box(bg, edge, 4.0)
	b.set_border_width_all(0)
	b.border_width_left = width
	b.content_margin_left = 12.0
	b.content_margin_right = 12.0
	return b
