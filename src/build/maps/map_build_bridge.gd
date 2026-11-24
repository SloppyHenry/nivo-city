class_name MapBuildBridge
extends RefCounted
## Verdrahtung der Karten-Verwaltung mit dem Bau-Modus (B6-B): hält Sitzung,
## Autosave und Menü, damit [BuildMode] nur eine Komponente kennt.

## Statuszeile soll aktualisiert werden (Kartenname, Sternchen bei Änderungen).
signal status_changed

var session: MapSession
var autosave: MapAutosave
var menu: MapMenu

var _dock: BuildDock


## Komponenten erzeugen und alle Signale verbinden.
func setup(active_map: MapData, history: BuildHistory, layer: CanvasLayer, dock: BuildDock) -> void:
	if session != null:
		return
	_dock = dock
	session = MapSession.new(active_map)
	session.changed.connect(_emit_status)
	if not history.changed.is_connected(session.mark_dirty):
		history.changed.connect(session.mark_dirty)
	autosave = MapAutosave.new()
	autosave.name = "MapAutosave"
	autosave.session = session
	layer.add_child(autosave)
	menu = MapMenu.new()
	menu.session = session
	layer.add_child(menu)
	menu.load_requested.connect(_on_load)
	menu.autosave_requested.connect(_on_autosave_load)
	menu.autosave_now.connect(save_now)
	menu.closed.connect(close)
	if not dock.map_menu_pressed.is_connected(open):
		dock.map_menu_pressed.connect(open)


## Angezeigter Kartennamen mit Sternchen für ungespeicherte Änderungen.
func title() -> String:
	if session == null:
		return "Karte"
	return "%s%s" % [session.display_name(), "*" if session.dirty else ""]


func open() -> void:
	if menu != null:
		menu.open()


func close() -> void:
	if menu != null:
		menu.visible = false


func blocking() -> bool:
	return menu != null and menu.visible


## Speichern-Unter-Dialog aus der Straßenleiste öffnen.
func ask_save_as() -> void:
	if menu != null:
		menu.ask_save_as()


## M oder Esc im Menü; true, wenn der Bau-Modus die Taste nicht weitergeben darf.
func handle_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if menu == null:
		return false
	if menu.visible:
		if key.physical_keycode == KEY_M or key.physical_keycode == KEY_ESCAPE:
			close()
		return true
	if key.physical_keycode == KEY_M:
		open()
		return true
	return false


func save_now() -> void:
	if autosave != null:
		autosave.save()


## Statuszeile aktualisieren.
func _emit_status() -> void:
	status_changed.emit()


func shutdown() -> void:
	if is_instance_valid(autosave):
		autosave.shutdown()


func _on_load(id: String) -> void:
	shutdown()
	session.load_into_game(id)


func _on_autosave_load(id: String) -> void:
	shutdown()
	session.load_autosave(id)
