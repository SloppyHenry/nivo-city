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
var versions: MapVersionsDialog
var recover: MapRecoverDialog
var settings: MapSettingsDialog
var publish: MapPublishDialog
var live: MapLiveDialog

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
	versions = MapVersionsDialog.new()
	layer.add_child(versions)
	versions.restore_requested.connect(restore_version)
	recover = MapRecoverDialog.new()
	layer.add_child(recover)
	recover.load_pressed.connect(func(dir: String) -> void: _go(dir))
	settings = MapSettingsDialog.new()
	layer.add_child(settings)
	publish = MapPublishDialog.new()
	layer.add_child(publish)
	live = MapLiveDialog.new()
	layer.add_child(live)
	if not dock.map_action.is_connected(map_action):
		dock.map_action.connect(map_action)
	_guard_start()


## Crash guard: offer the autosave of an unclean close, then mark this editor as open.
## Only in a running scene (unit tests leave no marker behind).
func _guard_start() -> void:
	if not SceneRouter.is_inside_tree() or SceneRouter.get_tree().current_scene == null:
		return
	var pending := MapCrashGuard.pending()
	MapCrashGuard.open(autosave.target_dir())
	if not pending.is_empty():
		recover.open(pending)


## "Ältere Stände …" of the open map.
func open_versions() -> void:
	close()
	versions.open(autosave.base_dir())


## Further "Karte" menu entries ([signal BuildDock.map_action]).
func map_action(key: String) -> void:
	if key == "settings":
		close()
		settings.open(session.map.environment, session.map.edge)


## "KI-Verbindung …": switch, help and pause for an AI that builds along ([MapLive]).
func open_live() -> void:
	close()
	live.open()


## "Veröffentlichen …" for the saved map with the check [param findings]; false without an ID.
func open_publish(findings: Array[Dictionary]) -> bool:
	close()
	if session.map_id.is_empty():
		return false
	publish.open(MapLibrary.user_dir(session.map_id), session.map_id, findings)
	return true


## Restores version folder [param dir]; the current state is kept as a version first.
func restore_version(dir: String) -> void:
	autosave.backup("vor_wiederherstellen")
	_go(dir)


## Backup before generating terrain (connected before the generator itself).
func backup_before_terrain(_params: Dictionary = {}) -> void:
	autosave.backup("vor_gelaende")


func _go(dir: String) -> void:
	shutdown()
	session.to_game(dir)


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
	for d: Control in [versions, recover, settings, publish, live]:
		if d != null:
			d.visible = false


func blocking() -> bool:
	return focus_control() != null


## The open dialog of the map management (gamepad focus), or null.
func focus_control() -> Control:
	for d: Control in [menu, start, versions, recover, settings, publish, live]:
		if d != null and d.visible:
			return d
	return null


## Opens the save-as dialog from the street bar.
func ask_save_as() -> void:
	if menu != null:
		menu.ask_save_as()


## M or Esc in the menu; true if the build mode must not pass the key on.
func handle_key(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or menu == null:
		return false
	if start != null and start.visible:
		if key.physical_keycode == KEY_ESCAPE:
			start.visible = false
		return true
	if _dialog_key(key):
		return true
	if menu.visible:
		if key.physical_keycode == KEY_M or key.physical_keycode == KEY_ESCAPE:
			close()
		return true
	if key.physical_keycode == KEY_M:
		open()
		return true
	return false


## Esc in the versions or recovery dialog; true while one of them is open.
func _dialog_key(key: InputEventKey) -> bool:
	var open := [versions, recover, settings, publish, live].filter(
		func(d: Control) -> bool: return d != null
	)
	if not open.any(func(d: Control) -> bool: return d.visible):
		return false
	if key.physical_keycode == KEY_ESCAPE:
		close()
	return true


func save_now() -> void:
	if autosave != null:
		autosave.save()


## Statuszeile aktualisieren.
func _emit_status() -> void:
	status_changed.emit()


func shutdown() -> void:
	if is_instance_valid(autosave):
		autosave.shutdown()
	MapCrashGuard.close()


func _on_load(id: String) -> void:
	autosave.backup("vor_laden")
	shutdown()
	session.load_into_game(id)


func _on_autosave_load(id: String) -> void:
	autosave.backup("vor_laden")
	shutdown()
	session.load_autosave(id)
