@tool
class_name SettingsMenu
extends Control
## Settings dialog in the violet glass look: header with "×", pill tabs, info box and
## comparison pictures ([SettingsCompare]) on the left, rows on the right, footer with reset,
## cancel and apply. Changes apply live; cancel restores the state at opening.
##
## Tabs switch via `ui_tab_previous`/`ui_tab_next`; the focus then
## moves to the first control of the current tab.

signal closed

const INFO_DEFAULT := "Mit ← → oder einem Klick auf ‹ › ändern."
const TAB_INFO: PackedStringArray = [
	"Bestimmt die allgemeine Grafikqualität des Spiels.",
	"Fenster, Auflösung, Bildrate und Bildanpassung.",
	"Lautstärken von Musik, Effekten und Stadt.",
	"Maus, Controller und Steam Deck: Kamera, Gyro, Vibration, Belegung.",
	"Verbindet die Begleit-App auf dem Handy.",
	"Version des Spiels, Mitwirkende und Lizenzen.",
]

var _pills: Array[Button] = []
var _info_title: Label
var _info_text: Label
var _compare: SettingsCompare
var _snapshot: ConfigFile
var _shown_row: Control = null
var _docked := false

@onready var _dim: ColorRect = %Dim
@onready var _panel: PanelContainer = %Panel
@onready var _layout: VBoxContainer = %Layout
@onready var _body: HBoxContainer = %Body
@onready var _tabs: TabContainer = %Tabs
@onready var _display_tab: DisplayTab = %DisplayTab
@onready var _about_tab: AboutTab = %AboutTab


## Builds the frame, connects signals, grabs the focus.
func _ready() -> void:
	theme = UiTheme.build()
	if Engine.is_editor_hint():
		_dim.color = Color(NeonPalette.NIGHT_SKY, 0.35)
		_panel.add_theme_stylebox_override("panel", NeonMenuStyle.panel(9.0))
		NeonMenuStyle.glass_panel(_panel)
		return
	add_to_group(MouseCapture.OVERLAY_GROUP)
	_snapshot = Settings.data.to_config()
	_dim.color = Color(NeonPalette.NIGHT_SKY, 0.35)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", NeonMenuStyle.panel(9.0))
	NeonMenuStyle.glass_panel(_panel)
	_build_frame()
	_tabs.tab_changed.connect(_on_tab_changed)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	_about_tab.licenses_wanted.connect(_open_licenses)
	SettingsChrome.mark_tabs(_pills, _tabs.current_tab)
	Settings.changed.connect(func(_section: StringName) -> void: _show_compare())
	_show_info(null)
	_focus_current_tab.call_deferred()


## Header, tab row, side column and footer around the TabContainer.
func _build_frame() -> void:
	var x_button := SettingsChrome.header(_layout, "Einstellungen")
	x_button.pressed.connect(close)
	var names := PackedStringArray()
	for i: int in _tabs.get_tab_count():
		names.append(_tabs.get_tab_title(i))
	_pills = SettingsChrome.tab_row(_layout, names, _select_tab)
	# Header and tabs above the body, side column left of the tabs.
	for i: int in 4:
		_layout.move_child(_layout.get_child(_layout.get_child_count() - 1), 0)
	var info := SettingsChrome.side_column(_body)
	_body.move_child(_body.get_child(_body.get_child_count() - 1), 0)
	_info_title = info["title"] as Label
	_info_text = info["text"] as Label
	_compare = info["compare"] as SettingsCompare
	var foot := SettingsChrome.footer(_layout)
	(foot["reset"] as Button).pressed.connect(_on_defaults_pressed)
	(foot["cancel"] as Button).pressed.connect(cancel)
	(foot["apply"] as Button).pressed.connect(close)


## "Mitwirkende & Lizenzen" in place of the settings until it closes.
func _open_licenses() -> void:
	var screen := LicensesScreen.new()
	add_child(screen)
	if _docked:
		screen.dock_beside_menu()
	_panel.hide()
	screen.closed.connect(
		func() -> void:
			_panel.show()
			_focus_current_tab()
	)


## Next to the main menu buttons instead of centered (main menu only).
func dock_beside_menu() -> void:
	_docked = true
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 150.0
	_panel.offset_top = 28.0
	_panel.offset_right = -20.0
	_panel.offset_bottom = -24.0
	_dim.color = Color(NeonPalette.NIGHT_SKY, 0.0)


## Switch tabs and Esc: the dialog first, otherwise close the overlay.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_tab_previous"):
		_switch_tab(-1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_tab_next"):
		_switch_tab(1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _display_tab.is_dialog_open():
			_display_tab.cancel_dialog()
		else:
			close()


## Hovering a row shows its description in the info box.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hovered := get_viewport().gui_get_hovered_control()
		var row := _row_of(hovered)
		if row != null and row != _shown_row:
			_show_info(row)


## Switches the tab in a direction; it wraps around at the edge.
func _switch_tab(direction: int) -> void:
	_tabs.current_tab = posmod(_tabs.current_tab + direction, _tabs.get_tab_count())


func _select_tab(index: int) -> void:
	_tabs.current_tab = index


## Lights up the pill, resets the info box, focuses the first row.
func _on_tab_changed(_index: int) -> void:
	SettingsChrome.mark_tabs(_pills, _tabs.current_tab)
	_show_info(null)
	_focus_current_tab()


func _current_tab() -> Node:
	var page := _tabs.get_current_tab_control()
	return page.get_child(0) if page != null and page.get_child_count() > 0 else null


## Focus on the first control of the current tab.
func _focus_current_tab() -> void:
	var tab := _current_tab()
	if tab != null and tab.has_method("first_focus"):
		var target := tab.call("first_focus") as Control
		if target != null:
			target.grab_focus()


func _on_focus_changed(c: Control) -> void:
	var row := _row_of(c)
	if row != null:
		_show_info(row)


## Settings row (direct child of a tab) that contains [param c]; null if none.
func _row_of(c: Control) -> Control:
	var tab := _current_tab()
	var n: Node = c
	while n != null and n != self:
		if n.get_parent() == tab:
			return n as Control
		n = n.get_parent()
	return null


## Pictures for the shown row: rows with a picture carry their option as meta `option`.
func _show_compare() -> void:
	var option: StringName = &""
	if is_instance_valid(_shown_row):
		option = _shown_row.get_meta(&"option", &"")
	var tab := _current_tab()
	var value: Variant = null
	if tab != null and tab.has_method("section_name"):
		value = (Settings.data.get(tab.call("section_name")) as Object).get(option)
	_compare.show_option(option if value != null else &"", value)


## Title and text of the info box from the row's label and tooltip.
func _show_info(row: Control) -> void:
	_shown_row = row
	_show_compare()
	var label := row.get_node_or_null("%Label") as Label if row != null else null
	if label == null:
		_info_title.text = _tabs.get_tab_title(_tabs.current_tab)
		_info_text.text = TAB_INFO[_tabs.current_tab] if _tabs.current_tab < TAB_INFO.size() else ""
		return
	_info_title.text = label.text
	_info_text.text = row.tooltip_text if not row.tooltip_text.is_empty() else INFO_DEFAULT


## Resets only the current tab's section to defaults.
func _on_defaults_pressed() -> void:
	var tab := _current_tab()
	if tab == null or not tab.has_method("section_name"):
		return
	var section: StringName = tab.call("section_name")
	var part: Variant = Settings.data.get(section)
	if part is Object and (part as Object).has_method("reset"):
		(part as Object).call("reset")
		Settings.commit(section)
		tab.call("refresh")


## Restores every section as it was when the dialog opened, then closes.
func cancel() -> void:
	Settings.data = SettingsData.from_config(_snapshot)
	for section: StringName in [&"display", &"audio", &"graphics", &"controls"]:
		Settings.commit(section)
	close()


## Saves, emits the "closed" signal and removes the overlay.
func close() -> void:
	Settings.save()
	closed.emit()
	queue_free()
