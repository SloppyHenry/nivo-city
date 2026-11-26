class_name StreetLiveReload
extends Node
## Live-Neuladen für den Straßeneditor (`archiv/strassen_editor/STRASSENEDITOR.md`): prüft jede
## Sekunde die Änderungszeit der Override-Datei und baut bei Änderung die
## Straßen-Meshes von [member streets] neu. Nur in Debug-Builds. Gebäude,
## Laternen und Verkehr bleiben bis zum Neustart auf dem alten Netz.

## Nach jedem Neubau: Anzahl der Kanten des neuen Graphen.
signal reloaded(edges: int)

const INTERVAL := 1.0

## Der zu beobachtende Straßenbau.
var streets: StreetBuilder = null
var _path := ""
var _stamp := 0
var _wait := 0.0


## Startet die Beobachtung für [param builder].
func watch(builder: StreetBuilder) -> void:
	streets = builder
	_path = StreetOverrides.path_for(builder.plan_path)
	_stamp = stamp_of(_path)


## Änderungszeit der Datei; 0 = fehlt.
static func stamp_of(path: String) -> int:
	return int(FileAccess.get_modified_time(path)) if FileAccess.file_exists(path) else 0


func _process(delta: float) -> void:
	if streets == null:
		return
	_wait += delta
	if _wait < INTERVAL:
		return
	_wait = 0.0
	var now := stamp_of(_path)
	if now == _stamp:
		return
	_stamp = now
	streets.rebuild()
	reloaded.emit(streets.graph.edges.size())
