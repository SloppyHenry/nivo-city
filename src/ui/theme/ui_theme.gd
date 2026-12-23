class_name UiTheme
extends RefCounted
## Shared theme of all menus and the build mode: Plex font, neon edges,
## dark semi-transparent panels; focus pink, hover and selection filled cyan.
## Colors only from [NeonPalette].
##
## Sharpness: the UI is at window resolution (stretch "canvas_items"), only the
## 3D world is rendered at 640×360. Plex is therefore rerasterized when scaling and
## stays sharp; grayscale antialiasing and light hinting come from the import.

const BORDER := 1
## Edge width of buttons under the mouse, focused and selected.
const STRONG_BORDER := 2
const PANEL_ALPHA := 0.94
## Type variation for menu entries ("wayfinding"): no box, bar on the left, focus pink.
const MENU_ENTRY := &"MenuEntry"
## Type variation for headings in menus: Plex Medium in capitals, accent color.
const MENU_TITLE := &"MenuTitle"
## Width of the bar on the left of menu entries (normal, focused).
const BAR := 2
const BAR_STRONG := 4


## Finished theme for Label, Button, Panel, Slider, tabs, tooltip, input fields.
## [param compact]: smaller font and spacing (sub-tool row in build mode).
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
	_scrollbars(theme)
	_tabs(theme)
	_popups(theme)
	_menu_entries(theme)
	return theme


## Panel color plus a thin border; little padding.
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


## Only a neon edge (bottom), otherwise transparent – for bars.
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
		"panel",
		"TooltipPanel",
		NeonMenuStyle.box(
			Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.35), 0.95),
			Color(NeonPalette.NEON_VIOLET, 0.7),
			NeonMenuStyle.RADIUS_SMALL,
			3.0,
			5.0,
			3.0
		)
	)


static func _buttons(theme: Theme, pad: float) -> void:
	var normal := _padded(NeonMenuStyle.entry_idle(), pad)
	var hover := _padded(NeonMenuStyle.entry_hover(), pad)
	var focus := _padded(NeonMenuStyle.entry_active(), pad)
	var pressed := _padded(NeonMenuStyle.entry_active(), pad)
	var disabled := _padded(NeonMenuStyle.entry_disabled(), pad)
	for kind: String in ["Button", "CheckButton", "CheckBox", "OptionButton"]:
		theme.set_color("font_color", kind, NeonPalette.UI_TEXT)
		theme.set_color("font_hover_color", kind, NeonPalette.UI_TEXT)
		theme.set_color("font_focus_color", kind, NeonPalette.UI_TEXT)
		theme.set_color("font_pressed_color", kind, NeonPalette.MOON)
		theme.set_color("font_hover_pressed_color", kind, NeonPalette.MOON)
		theme.set_color("font_disabled_color", kind, NeonPalette.UI_TEXT_DIM)
		theme.set_stylebox("normal", kind, normal)
		theme.set_stylebox("hover", kind, hover)
		theme.set_stylebox("focus", kind, focus)
		theme.set_stylebox("pressed", kind, pressed)
		theme.set_stylebox("disabled", kind, disabled)
		theme.set_font_size("font_size", kind, theme.default_font_size)
		theme.set_constant("icon_max_width", kind, theme.default_font_size)


## Sets the inner spacing of a menu style box to the theme's padding.
static func _padded(b: StyleBoxFlat, pad: float) -> StyleBoxFlat:
	b.content_margin_left = pad + 3.0
	b.content_margin_right = pad + 3.0
	b.content_margin_top = pad - 1.0
	b.content_margin_bottom = pad - 1.0
	return b


## Like [method box], but with a wide edge.
static func _strong(bg: Color, edge: Color, pad: float) -> StyleBoxFlat:
	var b := box(bg, edge, pad)
	b.set_border_width_all(STRONG_BORDER)
	return b


## Sign panel: almost opaque, thin border, a strong accent edge on top.
static func sign_box(edge: Color, pad: float = 5.0) -> StyleBoxFlat:
	var b := box(Color(NeonPalette.NIGHT_SKY, PANEL_ALPHA), Color(edge, 0.55), pad)
	b.border_width_top = STRONG_BORDER
	b.border_color = edge
	b.content_margin_top = pad + 1.0
	return b


static func _panels(theme: Theme) -> void:
	var p := NeonMenuStyle.panel(7.0)
	theme.set_stylebox("panel", "Panel", p)
	theme.set_stylebox("panel", "PanelContainer", p)


static func _inputs(theme: Theme, pad: float) -> void:
	theme.set_stylebox("normal", "LineEdit", NeonMenuStyle.field(false, pad + 2.0, pad))
	theme.set_stylebox("focus", "LineEdit", NeonMenuStyle.field(true, pad + 2.0, pad))
	theme.set_color("font_color", "LineEdit", NeonPalette.UI_TEXT)
	theme.set_color("font_placeholder_color", "LineEdit", NeonPalette.UI_TEXT_DIM)
	theme.set_color("caret_color", "LineEdit", NeonMenuStyle.rim)
	theme.set_font("font", "LineEdit", UiFonts.sans())


static func _popups(theme: Theme) -> void:
	theme.set_stylebox("panel", "PopupMenu", NeonMenuStyle.panel(4.0))
	theme.set_stylebox(
		"hover",
		"PopupMenu",
		NeonMenuStyle.box(
			Color(NeonPalette.FOG.lerp(NeonPalette.NEON_VIOLET, 0.35), 0.92),
			Color(NeonMenuStyle.rim, 0.8),
			NeonMenuStyle.RADIUS_SMALL,
			0.0,
			5.0,
			2.0
		)
	)
	theme.set_color("font_color", "PopupMenu", NeonPalette.UI_TEXT)
	theme.set_color("font_hover_color", "PopupMenu", NeonPalette.MOON)
	theme.set_color("font_disabled_color", "PopupMenu", NeonPalette.UI_TEXT_DIM)


## Round bright knob of the sliders, like the one of the switches.
static func _knob() -> Texture2D:
	var shade := Gradient.new()
	shade.offsets = PackedFloat32Array([0.0, 0.88, 1.0])
	shade.colors = PackedColorArray(
		[NeonPalette.MOON, NeonPalette.MOON, Color(NeonPalette.MOON, 0.0)]
	)
	var knob := GradientTexture2D.new()
	knob.gradient = shade
	knob.fill = GradientTexture2D.FILL_RADIAL
	knob.fill_from = Vector2(0.5, 0.5)
	knob.fill_to = Vector2(1.0, 0.5)
	knob.width = 9
	knob.height = 9
	return knob


static func _slider(theme: Theme) -> void:
	var track := NeonMenuStyle.box(
		NeonPalette.FOG, Color(NeonPalette.NEON_VIOLET, 0.45), 2, 0.0, 3.0
	)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	theme.set_stylebox("slider", "HSlider", track)
	var fill := NeonMenuStyle.box(NeonMenuStyle.accent, NeonMenuStyle.rim, 2, 0.0, 3.0)
	fill.content_margin_top = 3.0
	fill.content_margin_bottom = 3.0
	theme.set_stylebox("grabber_area", "HSlider", fill)
	var hi := NeonMenuStyle.box(NeonMenuStyle.rim, NeonPalette.MOON, 2, 3.0, 3.0)
	hi.content_margin_top = 3.0
	hi.content_margin_bottom = 3.0
	theme.set_stylebox("grabber_area_highlight", "HSlider", hi)
	for state: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		theme.set_icon(state, "HSlider", _knob())
	theme.set_stylebox(
		"fill",
		"ProgressBar",
		NeonMenuStyle.box(NeonMenuStyle.accent, NeonMenuStyle.rim, 3, 4.0, 0.0, 0.0)
	)
	theme.set_stylebox(
		"background",
		"ProgressBar",
		NeonMenuStyle.box(
			Color(NeonPalette.FOG, 0.85), Color(NeonPalette.NEON_VIOLET, 0.45), 3, 0.0, 0.0, 0.0
		)
	)


## Slim slider for the narrow bars of the editor, in the colours of the big one.
static func thin_slider(slider: HSlider) -> void:
	var track := NeonMenuStyle.box(
		NeonMenuColors.navy, Color(NeonMenuColors.violet, 0.45), 2, 0.0, 0.0, 1.5
	)
	var fill := NeonMenuStyle.box(NeonMenuStyle.accent, NeonMenuStyle.rim, 2, 0.0, 0.0, 1.5)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)


## Thin violet scroll bar with a bright grabber, set apart from the content.
static func _scrollbars(theme: Theme) -> void:
	var track := NeonMenuStyle.box(
		Color(NeonPalette.FOG, 0.6), Color(NeonPalette.NEON_VIOLET, 0.25), 2, 0.0, 2.0, 0.0
	)
	theme.set_stylebox("scroll", "VScrollBar", track)
	var grab := NeonMenuStyle.box(
		Color(NeonPalette.NEON_VIOLET, 0.7), Color(NeonPalette.NEON_VIOLET, 0.9), 2, 0.0, 2.0, 0.0
	)
	theme.set_stylebox("grabber", "VScrollBar", grab)
	var hot := NeonMenuStyle.box(NeonMenuStyle.accent, NeonMenuStyle.rim, 2, 0.0, 2.0, 0.0)
	theme.set_stylebox("grabber_highlight", "VScrollBar", hot)
	theme.set_stylebox("grabber_pressed", "VScrollBar", hot)
	theme.set_constant("scrollbar_h_separation", "ScrollContainer", 8)
	theme.set_constant("scrollbar_v_separation", "ScrollContainer", 8)


static func _tabs(theme: Theme) -> void:
	var clear := Color(NeonPalette.NIGHT_SKY, 0.0)
	theme.set_stylebox(
		"panel",
		"TabContainer",
		NeonMenuStyle.box(clear, Color(NeonMenuColors.violet, 0.45), NeonMenuStyle.RADIUS, 0.0, 4.0)
	)
	theme.set_stylebox("tab_selected", "TabContainer", underline(NeonMenuStyle.rim))
	theme.set_stylebox("tab_unselected", "TabContainer", underline(NeonPalette.AMBIENT))
	theme.set_stylebox("tab_hovered", "TabContainer", underline(NeonPalette.UI_TEXT_DIM))
	theme.set_stylebox("tab_focus", "TabContainer", underline(NeonPalette.MOON))
	theme.set_color("font_selected_color", "TabContainer", NeonPalette.MOON)
	theme.set_color("font_unselected_color", "TabContainer", NeonPalette.UI_TEXT_DIM)
	theme.set_color("font_hovered_color", "TabContainer", NeonPalette.UI_TEXT)


## Menu entry: text on the left, no box edge, only a bar on the left edge.
## Focus = wide pink bar on a tinted panel, hover = cyan.
static func _menu_entries(theme: Theme) -> void:
	theme.set_type_variation(MENU_ENTRY, "Button")
	theme.set_stylebox("normal", MENU_ENTRY, _entry(NeonMenuStyle.entry_idle()))
	theme.set_stylebox("hover", MENU_ENTRY, _entry(NeonMenuStyle.entry_hover()))
	theme.set_stylebox("focus", MENU_ENTRY, _entry(NeonMenuStyle.entry_active()))
	theme.set_stylebox("pressed", MENU_ENTRY, _entry(NeonMenuStyle.entry_active()))
	theme.set_stylebox("disabled", MENU_ENTRY, _entry(NeonMenuStyle.entry_idle()))
	theme.set_color("font_color", MENU_ENTRY, NeonPalette.MOON)
	theme.set_color("font_hover_color", MENU_ENTRY, NeonPalette.UI_TEXT)
	theme.set_color("font_focus_color", MENU_ENTRY, NeonPalette.MOON)
	theme.set_color("font_pressed_color", MENU_ENTRY, NeonPalette.MOON)
	theme.set_color(
		"font_disabled_color", MENU_ENTRY, NeonPalette.UI_TEXT.lerp(NeonPalette.UI_TEXT_DIM, 0.15)
	)
	var medium := UiFonts.sans_medium()
	if medium != null:
		theme.set_font("font", MENU_ENTRY, medium)
	theme.set_font_size("font_size", MENU_ENTRY, NeonMenuStyle.SIZE_ENTRY + 1)
	theme.set_type_variation(MENU_TITLE, "Label")
	if medium != null:
		theme.set_font("font", MENU_TITLE, medium)
	theme.set_font_size("font_size", MENU_TITLE, UiFonts.SIZE + 1)
	theme.set_color("font_color", MENU_TITLE, NeonPalette.MOON)


## Menu entry box: rounded glass, text indented for the icon slot.
static func _entry(b: StyleBoxFlat) -> StyleBoxFlat:
	b.content_margin_left = 10.0
	b.content_margin_right = 10.0
	b.content_margin_top = 4.0
	b.content_margin_bottom = 4.0
	return b


## Panel with a colored bar on the left, otherwise without an edge.
static func _bar(bg: Color, edge: Color, width: int) -> StyleBoxFlat:
	var b := box(bg, edge, 4.0)
	b.set_border_width_all(0)
	b.border_width_left = width
	b.content_margin_left = 12.0
	b.content_margin_right = 12.0
	return b
