class_name World
extends Node
## Spielwelt: enthält die generierte Stadt, die Kamera und das HUD.
##
## Hier lassen sich Pixelgröße, Glow, Nebel, Helligkeit, Kontrast, Sättigung und
## Sichtfeld ausprobieren. Die Stadt baut der [CityGenerator] selbst.

const SETTINGS_MENU: PackedScene = preload("res://src/ui/settings_menu/settings_menu.tscn")
const HINT: String = "F1: Einstellungen · ESC: Menü"

@onready var _hint: Label = $Hud/HintLabel
@onready var _hud: CanvasLayer = $Hud

var _overlay: SettingsMenu = null


## Theme und Hint anlegen; die Stadt und die Kamera steuern sich selbst.
func _ready() -> void:
	_hint.theme = NeonThemeBuilder.build()
	_hint.text = HINT
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)


## F1 öffnet die Einstellungen als Overlay, ESC führt zurück ins Hauptmenü.
func _unhandled_input(event: InputEvent) -> void:
	if _overlay != null:
		return
	if event.is_action_pressed("open_settings"):
		get_viewport().set_input_as_handled()
		_open_settings()
		return
	if event.is_action_pressed("ui_cancel") and not SceneRouter.is_busy():
		get_viewport().set_input_as_handled()
		EventBus.returned_to_menu.emit()
		SceneRouter.go_to(SceneRouter.MAIN_MENU)


## Einstellungsmenü über die Welt legen; die Welt läuft weiter.
func _open_settings() -> void:
	_overlay = SETTINGS_MENU.instantiate() as SettingsMenu
	_hud.add_child(_overlay)
	_overlay.closed.connect(_on_settings_closed)


## Overlay wurde geschlossen.
func _on_settings_closed() -> void:
	_overlay = null
