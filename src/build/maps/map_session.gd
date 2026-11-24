class_name MapSession
extends RefCounted
## Sitzung der offenen Karte im Bau-Modus (B6-B): Kennung, Änderungsstand und
## alle Wege zwischen Kartenmenü, Speichern und dem Spiel. Reine Logik plus Router.

## Der Änderungsstand hat sich geändert (Statuszeile im Dock).
signal changed

## Aktuell bearbeitete Karte.
var map: MapData
## Ordnername unter `user://karten`; "" = mitgelieferte Karte Neontal.
var map_id: String = ""
## Seit dem letzten Speichern wurde die Karte verändert.
var dirty: bool = false


func _init(active_map: MapData) -> void:
	map = active_map
	_adopt_active_dir()


## Kennung aus [member MapSource.active_dir] übernehmen (nach einem Szenenwechsel).
func _adopt_active_dir() -> void:
	var dir := MapSource.active_dir
	if dir.is_empty():
		return
	var prefix := MapLibrary.root + "/"
	if not dir.begins_with(prefix):
		return
	var parts := dir.trim_prefix(prefix).split("/")
	if not parts.is_empty() and MapStore.is_valid_name(parts[0]):
		map_id = parts[0]


## Anzeigename der Karte (für Statuszeile und Eingabefelder).
func display_name() -> String:
	return "" if map == null else map.map_name


## Von [signal BuildHistory.changed] aufrufen; markiert ungespeicherte Änderungen.
func mark_dirty() -> void:
	if dirty:
		return
	dirty = true
	changed.emit()


## Karte unter ihrer Kennung speichern, samt Vorschaubild. False ohne Kennung.
func save() -> bool:
	if map == null or map_id.is_empty():
		return false
	var dir := MapLibrary.user_dir(map_id)
	if dir.is_empty() or not MapStore.save_map(map, dir):
		return false
	MapPreview.save(map, dir)
	_set_saved()
	return true


## Karte unter neuem Anzeigenamen ablegen; liefert die neue Kennung oder "".
func save_as(display_name: String) -> String:
	if map == null or display_name.is_empty():
		return ""
	var id := MapLibrary.save_as(map, display_name)
	if id.is_empty():
		return ""
	map_id = id
	MapPreview.save(map, MapLibrary.user_dir(id))
	_set_saved()
	return id


## Karte [kind] anlegen, speichern und (außer in Tests) die Welt neu laden.
func new_map(
	kind: StringName, size_km: int, seed: int, display_name: String, reload: bool = true
) -> String:
	var created := MapTemplates.create(kind, size_km, seed, display_name)
	map = created
	map_id = MapLibrary.save_as(created, display_name)
	if map_id.is_empty():
		return ""
	MapPreview.save(created, MapLibrary.user_dir(map_id))
	_set_saved()
	if reload:
		to_game(MapLibrary.user_dir(map_id))
	return map_id


## Gespeicherte Karte [id] in Spiel und Bau-Modus laden; "" = Neontal.
func load_into_game(id: String) -> void:
	var dir := "" if id.is_empty() else MapLibrary.user_dir(id)
	if not id.is_empty() and dir.is_empty():
		return
	to_game(dir)


## Neueren Autosave derselben Karte laden (Eintrag im Kartenmenü).
func load_autosave(id: String) -> void:
	var dir := MapLibrary.user_dir(id)
	if not dir.is_empty():
		to_game(dir.path_join("autosave"))


## Ganze Welt auf [dir] umstellen und die Bau-Szene neu starten.
func to_game(dir: String) -> void:
	MapSource.active_dir = dir
	MapSource.reset()
	# In Unit-Tests ohne laufende Szene gibt es keine Blende für den Szenenwechsel.
	if SceneRouter.is_inside_tree() and SceneRouter.get_tree().current_scene != null:
		SceneRouter.go_to(SceneRouter.BUILD_WORLD)


func _set_saved() -> void:
	if not dirty:
		return
	dirty = false
	changed.emit()
