class_name StreetLiveReload
extends Node
## Live reload for the street editor (`docs/reference/STREET_EDITOR.md`): checks the
## override file's modification time every second and on change rebuilds the
## street meshes of [member streets]. Debug builds only. Buildings,
## lamps and traffic stay on the old network until restart.

## After every rebuild: number of edges of the new graph.
signal reloaded(edges: int)

const INTERVAL := 1.0

## The street build to watch.
var streets: StreetBuilder = null
var _path := ""
var _stamp := 0
var _wait := 0.0


## Starts watching for [param builder].
func watch(builder: StreetBuilder) -> void:
	streets = builder
	_path = StreetOverrides.path_for(builder.plan_path)
	_stamp = stamp_of(_path)


## Modification time of the file; 0 = missing.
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
