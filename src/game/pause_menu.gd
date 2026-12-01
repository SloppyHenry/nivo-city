class_name PauseMenu
extends MenuScreen
## Pausemenü im Spiel: Weiter, Speichern, Laden, Bauen, Hauptmenü, Beenden.

var session: GameSession

var _sub: MenuScreen


func _init() -> void:
	super._init("PAUSE", "Esc weiter")
	name = "PauseMenu"


func _ready() -> void:
	add_button("Weiter", closed.emit)
	_add_save_buttons()
	if not GameContext.play_only:
		add_button("Zurück zum Bauen", session.return_to_build)
	add_button("Hauptmenü", session.to_main_menu)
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


func _quick() -> void:
	session.quick_save()
	closed.emit()


func _open_save(saving: bool) -> void:
	_sub = SaveList.new(saving)
	_sub.closed.connect(_close_sub)
	(_sub as SaveList).slot_picked.connect(_on_slot.bind(saving))
	add_child(_sub)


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
	super._unhandled_input(event)
