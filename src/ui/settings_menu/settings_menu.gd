class_name SettingsMenu
extends Control
## Halbtransparentes Einstellungs-Overlay mit vier Reitern; speichert beim Schließen.
##
## Der Reiterwechsel erfolgt über `ui_tab_previous`/`ui_tab_next`; der Fokus
## wandert danach auf das erste Steuerelement des aktuellen Reiters.

signal closed

@onready var _dim: ColorRect = %Dim
@onready var _tabs: TabContainer = %Tabs
@onready var _display_tab: DisplayTab = %DisplayTab
@onready var _graphics_tab: GraphicsTab = %GraphicsTab
@onready var _audio_tab: AudioTab = %AudioTab
@onready var _controls_tab: ControlsTab = %ControlsTab
@onready var _defaults: NeonButton = %DefaultsButton
@onready var _back: NeonButton = %BackButton


## Theme anlegen, Dimmung setzen, Signale verbinden, Fokus holen.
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


## Reiter umschalten und Esc: erst der Dialog, sonst das Overlay schließen.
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


## Reiter in Richtung wechseln; er läuft am Rand um.
func _switch_tab(direction: int) -> void:
	var count: int = _tabs.get_tab_count()
	_tabs.current_tab = posmod(_tabs.current_tab + direction, count)


## Nach dem Reiterwechsel den Fokus auf die erste Zeile setzen.
func _on_tab_changed(_index: int) -> void:
	_focus_current_tab()


## Fokus auf das erste Steuerelement des aktuellen Reiters, sonst auf „Zurück“.
func _focus_current_tab() -> void:
	var target: Control = _current_first_focus()
	if target != null:
		target.grab_focus()
	else:
		_back.grab_focus()


## Erstes Steuerelement des aktuellen Reiters; leer, wenn der Reiter keins hat.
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


## Nur die Sektion des aktuellen Reiters auf Standardwerte setzen.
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


## Speichern, das „closed“-Signal melden und das Overlay entfernen.
func close() -> void:
	Settings.save()
	closed.emit()
	queue_free()
