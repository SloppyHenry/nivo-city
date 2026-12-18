class_name MapBuildBridge
extends RefCounted
## Wires the map management into the build mode: holds session,
## autosave and menu so [BuildMode] only knows one component.

## The status line should update (map name, asterisk on changes).
signal status_changed

var session: MapSession
var autosave: MapAutosave
var menu: MapMenu
var start: MapStartDialog

var _dock: BuildDock


## Creates the components and connects all signals.
func setup(active_map: MapData, history: BuildHistory, layer: CanvasLayer, dock: BuildDock) -> void:
	if session != null:
		return
	_dock = dock
	session = MapSession.new(active_map)
	session.changed.connect(_emit_status)
	session.changed.connect(_sync_dock)
	_sync_dock()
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
	start = MapStartDialog.new()
	layer.add_child(start)
	start.open_pressed.connect(open)
	start.new_pressed.connect(open_new)
	if not dock.map_menu_pressed.is_connected(open):
		dock.map_menu_pressed.connect(open)


## Displayed map name with an asterisk for unsaved changes.
func title() -> String:
	if session == null:
		return "Karte"
	return "%s%s" % [session.display_name(), "*" if session.dirty else ""]


## Map name and the "changed" mark in the top bar.
func _sync_dock() -> void:
	_dock.set_map_title(session.display_name())
	_dock.set_dirty(session.dirty)


func open() -> void:
	if menu != null:
		menu.open()


## Start screen: open an existing map or create a new one.
func ask_start() -> void:
	if start != null and session != null:
		start.open(session.display_name())


## Opens the map menu straight at the "New map" dialog.
func open_new() -> void:
	if menu == null:
		return
	menu.open()
	menu.call(&"_on_new")


func close() -> void:
	if menu != null:
		menu.visible = false


func blocking() -> bool:
	return (menu != null and menu.visible) or (start != null and start.visible)


## Opens the save-as dialog from the street bar.
func ask_save_as() -> void:
	if menu != null:
		menu.ask_save_as()


## M or Esc in the menu; true if the build mode must not pass the key on.
func handle_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	if menu == null:
		return false
	if start != null and start.visible:
		if key.physical_keycode == KEY_ESCAPE:
			start.visible = false
		return true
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
