class_name MainMenu
extends Control
## Hauptmenü der Stadt: Titel, untertitelte Hinweise, vier Knöpfe, Skyline-Hintergrund.
##
## Der Hintergrund ist ein eigener Node [member _background] und über
## [method _setup_background] austauschbar; die Menülogik greift sonst nicht darauf zu.

const SETTINGS_MENU: String = "res://src/ui/settings_menu/settings_menu.tscn"

@onready var _start: NeonButton = %StartButton
@onready var _editor: NeonButton = %EditorButton
@onready var _greenery: NeonButton = %GreeneryButton
@onready var _settings: NeonButton = %SettingsButton
@onready var _quit: NeonButton = %QuitButton
@onready var _background: ColorRect = %Background
@onready var _subtitle: Label = %Subtitle
@onready var _hint: Label = %Hint
@onready var _version: Label = %Version


## Theme anlegen, Hintergrund füllen, Beschriftungen, Fokus-Nachbarn, Signale.
func _ready() -> void:
	theme = NeonThemeBuilder.build()
	_setup_background()
	_setup_labels()
	_setup_focus()
	_start.pressed.connect(_on_start_pressed)
	_editor.pressed.connect(_on_editor_pressed)
	_greenery.pressed.connect(_on_greenery_pressed)
	_settings.pressed.connect(_on_settings_pressed)
	_quit.pressed.connect(_on_quit_pressed)
	_start.grab_focus()


## Shader-Parameter des Hintergrunds aus der Palette füllen.
func _setup_background() -> void:
	var mat: ShaderMaterial = _background.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("sky_top", NeonPalette.NIGHT_SKY)
	mat.set_shader_parameter("sky_bottom", NeonPalette.NEON_VIOLET.darkened(0.7))
	mat.set_shader_parameter("star_color", NeonPalette.MOON)
	mat.set_shader_parameter("skyline_far", NeonPalette.FOG)
	mat.set_shader_parameter("skyline_near", NeonPalette.NIGHT_SKY)
	mat.set_shader_parameter("window_warm", NeonPalette.WINDOW_WARM)
	mat.set_shader_parameter("window_cool", NeonPalette.WINDOW_COOL)


## Hinweise und Versionsnummer aus ProjectSettings beschriften.
func _setup_labels() -> void:
	_subtitle.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_version.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_version.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## ↑/↓ laufen um: Start steht über Beenden, Beenden unter Start.
func _setup_focus() -> void:
	_start.focus_neighbor_top = _start.get_path_to(_quit)
	_quit.focus_neighbor_bottom = _quit.get_path_to(_start)
	_start.focus_neighbor_bottom = _start.get_path_to(_editor)
	_editor.focus_neighbor_top = _editor.get_path_to(_start)
	_editor.focus_neighbor_bottom = _editor.get_path_to(_greenery)
	_greenery.focus_neighbor_top = _greenery.get_path_to(_editor)
	_greenery.focus_neighbor_bottom = _greenery.get_path_to(_settings)
	_settings.focus_neighbor_bottom = _settings.get_path_to(_quit)
	_settings.focus_neighbor_top = _settings.get_path_to(_greenery)
	_quit.focus_neighbor_top = _quit.get_path_to(_settings)


## Alle Knöpfe sperren oder freigeben (während Übergang oder Overlay).
func _set_buttons_disabled(value: bool) -> void:
	_start.disabled = value
	_editor.disabled = value
	_greenery.disabled = value
	_settings.disabled = value
	_quit.disabled = value


## Start: Welt laden (Doppelklick sperrt der SceneRouter und die Knopfsperre).
func _on_start_pressed() -> void:
	if SceneRouter.is_busy():
		return
	_set_buttons_disabled(true)
	EventBus.game_started.emit()
	SceneRouter.go_to(SceneRouter.WORLD)


## Gebäude-Editor öffnen (Gebäude von Hand auf die Stadtkarte setzen).
func _on_editor_pressed() -> void:
	if SceneRouter.is_busy():
		return
	_set_buttons_disabled(true)
	SceneRouter.go_to(SceneRouter.BUILDING_EDITOR)


## Einstellungsmenü als Overlay über das Hauptmenü legen.
func _on_settings_pressed() -> void:
	if not ResourceLoader.exists(SETTINGS_MENU):
		return
	var scene: PackedScene = load(SETTINGS_MENU) as PackedScene
	var menu: Node = scene.instantiate()
	add_child(menu)
	_set_buttons_disabled(true)
	if menu.has_signal("closed"):
		menu.connect("closed", _on_settings_closed)


## Overlay wieder weg: Knöpfe freigeben und den Einstellungen-Knopf fokussieren.
func _on_settings_closed() -> void:
	_set_buttons_disabled(false)
	_settings.grab_focus()


## Beenden: kurz ausblenden, dann sauber schließen.
func _on_quit_pressed() -> void:
	_set_buttons_disabled(true)
	await SceneRouter.fade_out()
	SceneRouter.quit_clean()


## Bepflanzungs-Editor öffnen (Bäume, Pflanzen, Möbel setzen und generieren).
func _on_greenery_pressed() -> void:
	if SceneRouter.is_busy():
		return
	_set_buttons_disabled(true)
	SceneRouter.go_to(SceneRouter.GREENERY_EDITOR)
