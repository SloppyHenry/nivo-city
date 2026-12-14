class_name MainMenu
extends Control
## The city's main menu: neon logo, hints, six buttons, skyline background.
##
## The background is a separate node [member _background] and can be swapped via
## [method _setup_background]; the menu logic doesn't touch it otherwise.

const SETTINGS_MENU: String = "res://src/ui/settings_menu/settings_menu.tscn"
## Fraction of the screen width over which the darkening on the left fades out.
const SCRIM_WIDTH := 0.55

@onready var _continue: NeonButton = %ContinueButton
@onready var _start: NeonButton = %StartButton
@onready var _load: NeonButton = %LoadButton
@onready var _multi: NeonButton = %MultiplayerButton
@onready var _build: NeonButton = %BuildButton
@onready var _settings: NeonButton = %SettingsButton
@onready var _quit: NeonButton = %QuitButton
@onready var _background: ColorRect = %Background
@onready var _hint: Label = %Hint
@onready var _version: Label = %Version
@onready var _logo: TextureRect = $Title

var _continue_slot := ""


## Creates the theme, fills the background, labels, focus neighbors, signals.
func _ready() -> void:
	if ServerArgs.requested():
		# The dedicated server needs no menu (see [DedicatedServer]).
		get_tree().change_scene_to_file.call_deferred(DedicatedServer.SCENE)
		return
	theme = UiTheme.build()
	GameContext.reset()
	MapSource.active_dir = ""
	_setup_background()
	CacheSweep.start()  # after the background: it writes to the cache itself
	_setup_labels()
	_continue_slot = MainMenuChrome.newest_slot()
	_continue.visible = not _continue_slot.is_empty()
	_setup_focus()
	_add_scrim()
	_continue.pressed.connect(func() -> void: _on_slot_picked(_continue_slot))
	_start.pressed.connect(_on_start_pressed)
	_load.pressed.connect(_on_load_pressed)
	_multi.pressed.connect(_on_multiplayer_pressed)
	_build.pressed.connect(_on_build_pressed)
	_settings.pressed.connect(_on_settings_pressed)
	_quit.pressed.connect(_on_quit_pressed)
	(_continue if _continue.visible else _start).grab_focus()
	_show_notice()
	# Single player needs no account: a remembered local login is taken over
	# silently (the account's saves), otherwise the storage without an account applies.
	# Logging in is only required in multiplayer ([MultiplayerScreen]).
	LocalAccounts.resume()
	MainMenuChrome.add_tagline(self, _logo)
	MainMenuChrome.add_player_card(self)


## Shows the hint from the last session (connection lost) once.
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


## Fills the background shader parameters from the palette.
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


## Labels the hints and the version number from ProjectSettings.
func _setup_labels() -> void:
	_hint.add_theme_font_override("font", UiFonts.mono())
	_hint.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	_version.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	InputHint.attach(_hint, _hint.text, "Steuerkreuz Auswahl · A Bestätigen")
	_version.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Darkening from the left: logo, menu and hints sit on a calm background,
## the city stays bright on the right.
func _add_scrim() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(NeonPalette.NIGHT_SKY, 0.7))
	grad.set_color(1, Color(NeonPalette.NIGHT_SKY, 0.0))
	grad.add_point(0.45, Color(NeonPalette.NIGHT_SKY, 0.45))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 4
	var scrim := TextureRect.new()
	scrim.name = "Scrim"
	scrim.texture = tex
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.anchor_bottom = 1.0
	scrim.anchor_right = SCRIM_WIDTH
	add_child(scrim)
	move_child(scrim, _background.get_index() + 1)


## ↑/↓ wrap around: the first entry is below the last and vice versa.
func _setup_focus() -> void:
	var order: Array[NeonButton] = [_start, _load, _multi, _build, _settings, _quit]
	if _continue.visible:
		order.push_front(_continue)
	for i: int in order.size():
		var up: NeonButton = order[(i + order.size() - 1) % order.size()]
		var down: NeonButton = order[(i + 1) % order.size()]
		order[i].focus_neighbor_top = order[i].get_path_to(up)
		order[i].focus_neighbor_bottom = order[i].get_path_to(down)


## Locks or unlocks all buttons (during a transition or overlay).
func _set_buttons_disabled(value: bool) -> void:
	for b: Node in $Buttons.get_children():
		(b as NeonButton).disabled = value


## New game: the character editor first, then the map selection.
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


## Load game: list of save games as an overlay.
func _on_load_pressed() -> void:
	if SceneRouter.is_busy():
		return
	var list := SaveList.new(false)
	list.slot_picked.connect(_on_slot_picked)
	_open_overlay(list, _load)


## Multiplayer: host or join as an overlay.
func _on_multiplayer_pressed() -> void:
	if SceneRouter.is_busy():
		return
	var screen := MultiplayerScreen.new()
	screen.host_chosen.connect(_on_host_chosen.bind(screen))
	screen.join_ready.connect(_on_join_ready)
	_open_overlay(screen, _multi)


## Hosting: map choice over the multiplayer screen.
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


## Host dialog (password, public, maximum) over the map choice.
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


## Puts an overlay over the menu; on close the focus returns to [param back].
func _open_overlay(screen: MenuScreen, back: NeonButton) -> void:
	add_child(screen)
	_set_buttons_disabled(true)
	screen.closed.connect(
		func() -> void:
			screen.queue_free()
			_set_buttons_disabled(false)
			back.grab_focus()
	)


## [param profile] = {name, avatar} from the editor.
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


## Build: loads the world in build mode (Neontal map).
func _on_build_pressed() -> void:
	if SceneRouter.is_busy():
		return
	_set_buttons_disabled(true)
	EventBus.game_started.emit()
	GameContext.ask_map_start = true
	SceneRouter.go_to(SceneRouter.BUILD_WORLD)


## Puts the settings menu over the main menu as an overlay.
func _on_settings_pressed() -> void:
	if not ResourceLoader.exists(SETTINGS_MENU):
		return
	var scene: PackedScene = load(SETTINGS_MENU) as PackedScene
	var menu: Node = scene.instantiate()
	add_child(menu)
	if menu.has_method("dock_beside_menu"):
		menu.call("dock_beside_menu")
	_set_buttons_disabled(true)
	_show_active(_settings, true)
	if menu.has_signal("closed"):
		menu.connect("closed", _on_settings_closed)


## Overlay gone: unlocks the buttons and focuses the settings button.
func _on_settings_closed() -> void:
	_show_active(_settings, false)
	_set_buttons_disabled(false)
	_settings.grab_focus()


## Keeps [param b] lit up while its overlay is open (it is disabled meanwhile).
func _show_active(b: NeonButton, on: bool) -> void:
	if on:
		b.set_meta(&"idle_disabled", b.get_theme_stylebox("disabled"))
		b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("focus"))
		b.add_theme_color_override("font_disabled_color", NeonPalette.MOON)
	elif b.has_meta(&"idle_disabled"):
		b.add_theme_stylebox_override("disabled", b.get_meta(&"idle_disabled") as StyleBox)
		b.remove_theme_color_override("font_disabled_color")


## Quit: fade out briefly, then close cleanly.
func _on_quit_pressed() -> void:
	_set_buttons_disabled(true)
	await SceneRouter.fade_out()
	SceneRouter.quit_clean()
