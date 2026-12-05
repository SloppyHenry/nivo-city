class_name MainMenu
extends Control
## Hauptmenü der Stadt: Titel, untertitelte Hinweise, sechs Knöpfe, Skyline-Hintergrund.
##
## Der Hintergrund ist ein eigener Node [member _background] und über
## [method _setup_background] austauschbar; die Menülogik greift sonst nicht darauf zu.

const SETTINGS_MENU: String = "res://src/ui/settings_menu/settings_menu.tscn"
## Rand der Fläche um die Knöpfe.
const BACKING_PAD := 8.0

@onready var _start: NeonButton = %StartButton
@onready var _load: NeonButton = %LoadButton
@onready var _multi: NeonButton = %MultiplayerButton
@onready var _build: NeonButton = %BuildButton
@onready var _settings: NeonButton = %SettingsButton
@onready var _quit: NeonButton = %QuitButton
@onready var _background: ColorRect = %Background
@onready var _subtitle: Label = %Subtitle
@onready var _hint: Label = %Hint
@onready var _version: Label = %Version


## Theme anlegen, Hintergrund füllen, Beschriftungen, Fokus-Nachbarn, Signale.
func _ready() -> void:
	if ServerArgs.requested():
		# Der dedizierte Server braucht kein Menü (siehe [DedicatedServer]).
		get_tree().change_scene_to_file.call_deferred(DedicatedServer.SCENE)
		return
	theme = UiTheme.build()
	GameContext.reset()
	MapSource.active_dir = ""
	_setup_background()
	CacheSweep.start()  # nach dem Hintergrund: der schreibt selbst in den Cache
	_setup_labels()
	_setup_focus()
	_add_backing()
	_start.pressed.connect(_on_start_pressed)
	_load.pressed.connect(_on_load_pressed)
	_multi.pressed.connect(_on_multiplayer_pressed)
	_build.pressed.connect(_on_build_pressed)
	_settings.pressed.connect(_on_settings_pressed)
	_quit.pressed.connect(_on_quit_pressed)
	_start.grab_focus()
	_show_notice()
	# Einzelspieler braucht kein Konto: eine gemerkte lokale Anmeldung wird still
	# übernommen (Stände des Kontos), sonst gilt die Ablage ohne Konto.
	# Anmelden muss man sich nur im Mehrspieler ([MultiplayerScreen]).
	LocalAccounts.resume()


## Hinweis aus der letzten Runde (Verbindungsabbruch) einmal zeigen.
func _show_notice() -> void:
	if GameContext.menu_notice.is_empty():
		return
	var box := MenuScreen.new("HINWEIS", "Enter weiter", "A weiter")
	box.name = "Notice"
	var text := Label.new()
	text.text = GameContext.menu_notice
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 240.0
	box.list.add_child(text)
	box.add_button("OK", box.closed.emit)
	GameContext.menu_notice = ""
	_open_overlay(box, _start)
	box.focus_first()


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
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	_hint.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	_hint.add_theme_constant_override("outline_size", 4)
	_version.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	InputHint.attach(_hint, _hint.text, "Steuerkreuz Auswahl · A Bestätigen")
	_version.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Dunkle, halbtransparente Fläche hinter den Knöpfen, damit sie sich von der Stadt abheben.
func _add_backing() -> void:
	var buttons := _start.get_parent() as Control
	var back := Panel.new()
	back.name = "Backing"
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	move_child(back, buttons.get_index())
	var fit := func() -> void:
		var height := buttons.get_combined_minimum_size().y
		back.position = buttons.position - Vector2.ONE * BACKING_PAD
		back.size = Vector2(buttons.size.x, height) + Vector2.ONE * BACKING_PAD * 2.0
	buttons.item_rect_changed.connect(fit)
	fit.call_deferred()


## ↑/↓ laufen um: der erste Eintrag steht unter dem letzten und umgekehrt.
func _setup_focus() -> void:
	var order: Array[NeonButton] = [_start, _load, _multi, _build, _settings, _quit]
	for i: int in order.size():
		var up: NeonButton = order[(i + order.size() - 1) % order.size()]
		var down: NeonButton = order[(i + 1) % order.size()]
		order[i].focus_neighbor_top = order[i].get_path_to(up)
		order[i].focus_neighbor_bottom = order[i].get_path_to(down)


## Alle Knöpfe sperren oder freigeben (während Übergang oder Overlay).
func _set_buttons_disabled(value: bool) -> void:
	_start.disabled = value
	_load.disabled = value
	_multi.disabled = value
	_build.disabled = value
	_settings.disabled = value
	_quit.disabled = value


## Neues Spiel: erst der Charakter-Editor, dann die Kartenauswahl.
func _on_start_pressed() -> void:
	if SceneRouter.is_busy():
		return
	var flow := NewGameFlow.new()
	flow.map_chosen.connect(_on_map_chosen)
	flow.build_new.connect(_on_build_new)
	add_child(flow)
	_set_buttons_disabled(true)
	flow.closed.connect(
		func() -> void:
			flow.queue_free()
			_set_buttons_disabled(false)
			_start.grab_focus()
	)


## Spiel laden: Liste der Spielstände als Overlay.
func _on_load_pressed() -> void:
	if SceneRouter.is_busy():
		return
	var list := SaveList.new(false)
	list.slot_picked.connect(_on_slot_picked)
	_open_overlay(list, _load)


## Mehrspieler: Hosten oder Beitreten als Overlay.
func _on_multiplayer_pressed() -> void:
	if SceneRouter.is_busy():
		return
	var screen := MultiplayerScreen.new()
	screen.host_chosen.connect(_on_host_chosen.bind(screen))
	screen.join_ready.connect(_on_join_ready)
	_open_overlay(screen, _multi)


## Hosten: Kartenwahl über dem Mehrspieler-Bild.
func _on_host_chosen(below: MultiplayerScreen) -> void:
	var picker := MapPicker.new()
	picker.allow_new = false
	picker.map_chosen.connect(func(dir: String) -> void: _ask_host(picker, dir))
	picker.closed.connect(
		func() -> void:
			picker.queue_free()
			below.visible = true
			below.host_button.grab_focus()
	)
	below.visible = false
	add_child(picker)


## Hosten-Dialog (Passwort, öffentlich, Höchstzahl) über der Kartenwahl.
func _ask_host(picker: MapPicker, dir: String) -> void:
	var dialog := HostDialog.new()
	dialog.confirmed.connect(func() -> void: _start_net(dir, GameContext.Net.HOST))
	dialog.closed.connect(dialog.queue_free)
	picker.add_child(dialog)


func _on_join_ready(dir: String) -> void:
	_start_net(dir, GameContext.Net.JOIN)


func _start_net(dir: String, mode: GameContext.Net) -> void:
	if SceneRouter.is_busy():
		return
	EventBus.game_started.emit()
	MultiplayerScreen.apply_to_context(mode)
	if mode == GameContext.Net.HOST:
		HostDialog.apply()
	SaveLauncher.begin(dir)


## Overlay über das Menü legen; beim Schließen geht der Fokus zurück auf [param back].
func _open_overlay(screen: MenuScreen, back: NeonButton) -> void:
	add_child(screen)
	_set_buttons_disabled(true)
	screen.closed.connect(
		func() -> void:
			screen.queue_free()
			_set_buttons_disabled(false)
			back.grab_focus()
	)


## [param profile] = {name, avatar} aus dem Editor.
func _on_map_chosen(dir: String, profile: Dictionary) -> void:
	_set_buttons_disabled(true)
	EventBus.game_started.emit()
	GameContext.pending_profile = profile
	SaveLauncher.begin(dir)


func _on_build_new(profile: Dictionary) -> void:
	_set_buttons_disabled(true)
	EventBus.game_started.emit()
	GameContext.reset()
	GameContext.pending_profile = profile
	GameContext.open_new_map = true
	SceneRouter.go_to(SceneRouter.BUILD_WORLD)


func _on_slot_picked(slot: String) -> void:
	var data := SaveGame.read(slot)
	if data.is_empty():
		return
	_set_buttons_disabled(true)
	EventBus.game_started.emit()
	SaveLauncher.start(data)


## Bauen: Welt im Bau-Modus laden (Karte Neontal).
func _on_build_pressed() -> void:
	if SceneRouter.is_busy():
		return
	_set_buttons_disabled(true)
	EventBus.game_started.emit()
	SceneRouter.go_to(SceneRouter.BUILD_WORLD)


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
