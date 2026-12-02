class_name PauseMenu
extends MenuScreen
## Pausemenü im Spiel: Weiter, Aussehen, Speichern, Laden, Bauen, Hauptmenü,
## Einstellungen, Beenden.

const SETTINGS_MENU := "res://src/ui/settings_menu/settings_menu.tscn"

var session: GameSession

## Offenes Unterbild ([SaveList] oder [AvatarEditor]).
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
	focus_first()


## Im Mehrspieler gibt es nur den Weltstand des Servers.
func _add_save_buttons() -> void:
	if session.net == null:
		add_button("Schnellspeichern (F5)", _quick)
		add_button("Speichern …", _open_save.bind(true))
		add_button("Laden …", _open_save.bind(false))
	elif session.net.is_host():
		add_button("Welt speichern (F5)", _quick)


## Derselbe Editor wie beim neuen Spiel, über der Welt; der Name steht fest.
func _open_look() -> void:
	var state := session.client.state
	var editor := AvatarEditor.new(
		AvatarProfile.config(state.avatar), state.name, true, "Übernehmen"
	)
	editor.cancelled.connect(_close_sub)
	editor.confirmed.connect(_on_look)
	_sub = editor
	add_child(editor)


## Einstellungen über der Welt; sie speichern und entfernen sich selbst.
func _open_settings() -> void:
	var settings := (load(SETTINGS_MENU) as PackedScene).instantiate() as SettingsMenu
	settings.closed.connect(_close_sub)
	_sub = settings
	add_child(settings)


## Anfrage abschicken und weiterspielen: der Server antwortet erst, wenn er wieder läuft.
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
