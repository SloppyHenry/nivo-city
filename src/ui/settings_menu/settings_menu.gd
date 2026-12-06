class_name SettingsMenu
extends Control
## Semi-transparent settings overlay with four tabs; saves on close.
##
## Tabs switch via `ui_tab_previous`/`ui_tab_next`; the focus then
## moves to the first control of the current tab.

signal closed

@onready var _dim: ColorRect = %Dim
@onready var _tabs: TabContainer = %Tabs
@onready var _display_tab: DisplayTab = %DisplayTab
@onready var _graphics_tab: GraphicsTab = %GraphicsTab
@onready var _audio_tab: AudioTab = %AudioTab
@onready var _controls_tab: ControlsTab = %ControlsTab
@onready var _defaults: NeonButton = %DefaultsButton
@onready var _back: NeonButton = %BackButton


## Creates the theme, sets the dimming, connects signals, grabs the focus.
func _ready() -> void:
	theme = NeonThemeBuilder.build()
	add_to_group(MouseCapture.OVERLAY_GROUP)
	_dim.color = Color(NeonPalette.NIGHT_SKY, 0.7)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_defaults.pressed.connect(_on_defaults_pressed)
	_back.pressed.connect(close)
	_defaults.focus_neighbor_right = _defaults.get_path_to(_back)
	_back.focus_neighbor_left = _back.get_path_to(_defaults)
	_tabs.tab_changed.connect(_on_tab_changed)
	_focus_current_tab.call_deferred()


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


## Switches the tab in a direction; it wraps around at the edge.
func _switch_tab(direction: int) -> void:
	var count: int = _tabs.get_tab_count()
	_tabs.current_tab = posmod(_tabs.current_tab + direction, count)


## Sets the focus on the first row after a tab switch.
func _on_tab_changed(_index: int) -> void:
	_focus_current_tab()


## Focus on the first control of the current tab, otherwise on "Back".
func _focus_current_tab() -> void:
	var target: Control = _current_first_focus()
	if target != null:
		target.grab_focus()
	else:
		_back.grab_focus()


## First control of the current tab; empty if the tab has none.
func _current_first_focus() -> Control:
	match _tabs.current_tab:
		0:
			return _display_tab.first_focus()
		1:
			return _graphics_tab.first_focus()
		2:
			return _audio_tab.first_focus()
		3:
			return _controls_tab.first_focus()
		_:
			return null


## Resets only the current tab's section to defaults.
func _on_defaults_pressed() -> void:
	match _tabs.current_tab:
		0:
			Settings.data.display.reset()
			Settings.commit(&"display")
			_display_tab.refresh()
		1:
			Settings.data.graphics.reset()
			Settings.commit(&"graphics")
			_graphics_tab.refresh()
		2:
			Settings.data.audio.reset()
			Settings.commit(&"audio")
			_audio_tab.refresh()
		3:
			Settings.data.controls.reset()
			Settings.commit(&"controls")
			_controls_tab.refresh()


## Saves, emits the "closed" signal and removes the overlay.
func close() -> void:
	Settings.save()
	closed.emit()
	queue_free()
