class_name PauseMenu
extends MenuScreen
## In-game pause menu: resume, appearance, save, load, build, main menu,
## settings, quit.

const SETTINGS_MENU := "res://src/ui/settings_menu/settings_menu.tscn"

var session: GameSession

## Open sub-screen ([SaveList] or [AvatarEditor]).
var _sub: Control


func _init() -> void:
	super._init("PAUSE", "Esc weiter", "B weiter")
	name = "PauseMenu"


func _ready() -> void:
	add_button("Weiter", closed.emit)
	if session.client != null and session.client.state.welcomed:
		add_button("Aussehen ändern", _open_look)
	_add_save_buttons()
	if not GameContext.play_only:
		add_button("Zurück zum Bauen", session.return_to_build)
	add_button("Hauptmenü", session.to_main_menu)
	add_button("Einstellungen", _open_settings)
	add_button("Beenden", session.quit_game)
	_add_phone_card()
	focus_first()


## The phone pairing code beside the buttons; it hides itself without a local game.
func _add_phone_card() -> void:
	var center := panel.get_parent()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.remove_child(panel)
	row.add_child(panel)
	row.add_child(PhonePairCard.new())
	center.add_child(row)


## In multiplayer there is only the server's world state.
func _add_save_buttons() -> void:
	if session.net == null:
		add_button("Schnellspeichern (F5)", _quick)
		add_button("Speichern …", _open_save.bind(true))
		add_button("Laden …", _open_save.bind(false))
	elif session.net.is_host():
		add_button("Welt speichern (F5)", _quick)
	if session.client != null and (session.net == null or session.net.is_host()):
		add_button("Wetter …", _open_weather)


## The same editor as for a new game, over the world; the name is fixed.
func _open_look() -> void:
	var state := session.client.state
	var editor := AvatarEditor.new(
		AvatarProfile.config(state.avatar), state.name, true, "Übernehmen"
	)
	editor.cancelled.connect(_close_sub)
	editor.confirmed.connect(_on_look)
	_sub = editor
	add_child(editor)


## Weather of the world (host and single player).
func _open_weather() -> void:
	var screen := WeatherScreen.new()
	screen.client = session.client
	screen.closed.connect(_close_sub)
	_sub = screen
	add_child(screen)


## Settings over the world; they save and remove themselves.
func _open_settings() -> void:
	var settings := (load(SETTINGS_MENU) as PackedScene).instantiate() as SettingsMenu
	settings.closed.connect(_close_sub)
	_sub = settings
	add_child(settings)


## Sends the request and keeps playing: the server only answers once it runs again.
func _on_look(player_name: String, avatar: Dictionary) -> void:
	if session.net != null:
		AvatarStore.save(player_name, avatar)
	session.client.request_avatar(avatar)
	closed.emit()


func _quick() -> void:
	session.quick_save()
	closed.emit()


func _open_save(saving: bool) -> void:
	var list_screen := SaveList.new(saving)
	list_screen.closed.connect(_close_sub)
	list_screen.slot_picked.connect(_on_slot.bind(saving))
	_sub = list_screen
	add_child(list_screen)


func _close_sub() -> void:
	if _sub != null:
		_sub.queue_free()
		_sub = null
		focus_first()


func _on_slot(slot: String, saving: bool) -> void:
	if saving:
		session.save(slot)
		_close_sub()
		closed.emit()
	else:
		session.load_slot(slot)


func _unhandled_input(event: InputEvent) -> void:
	if _sub != null:
		return
	if event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
		closed.emit()
		return
	super._unhandled_input(event)
