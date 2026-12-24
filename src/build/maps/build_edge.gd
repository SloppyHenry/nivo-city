class_name BuildEdge
extends RefCounted
## Map border in the build mode ([MapEdge]): takes over the map settings dialog, runs the
## terrain step for the border strip as one undo step, and hangs the far scenery
## ([MapEdgeView]) and the soft border ([MapEdgeGuard]) into the world (editor and game).

var view := MapEdgeView.new()
var guard := MapEdgeGuard.new()

var _m: BuildMode


func setup(m: BuildMode, drive: DriveController, modes: PlayerModeSwitch) -> void:
	_m = m
	var field := m.terrain.field
	WaterQuery.use_field(field as HeightField)  # also below the surface in the editor view
	view.name = "Kartenrand"
	view.process_mode = Node.PROCESS_MODE_ALWAYS  # follows the map while the editor rests the world
	view.map = m.map
	view.area = field.area()
	view.ground = func(p: Vector2) -> float: return _border_height(p)
	m.terrain.view.get_parent().add_child(view)
	guard.name = "KartenrandSperre"
	guard.map = m.map
	guard.area = field.area()
	guard.drive = drive
	guard.modes = modes
	m.add_child(guard)
	attach(m.maps.settings)


## Takes over [param dlg] (map settings); the dialog may come after [method setup].
func attach(dlg: MapSettingsDialog) -> void:
	if dlg != null and not dlg.applied.is_connected(apply):
		dlg.applied.connect(apply)


## Takes over the map settings: time of day and weather, and a new border kind with its terrain
## step. Everything in one undo step.
func apply(environment: Dictionary, edge: Dictionary) -> void:
	var map := _m.map
	var env := {} if MapEnvironment.is_default(environment) else environment
	var new_edge := MapEdge.stored(edge)
	if env == map.environment and new_edge == map.edge:
		return
	_m.terrain.flush()
	var before := MapState.capture(map)
	map.environment = env
	var label := "Karteneinstellungen"
	if new_edge != map.edge:
		map.edge = new_edge
		if not new_edge.is_empty():
			shape_terrain(new_edge)
			label = "Kartenrand: %s" % MapEdge.KIND_NAMES[MapEdge.KINDS.find(new_edge["art"])]
	_m.history.record(label, before, MapState.capture(map))
	_m.terrain.restore()


## The terrain step: writes the shaped border strip into the map's terrain (the grid follows
## through [method BuildTerrain.restore]).
func shape_terrain(edge: Dictionary) -> void:
	var field := _m.terrain.field
	var locked := TerrainBrush.road_mask(field, _m.roads.editor.plan)
	var shaped := HeightField.create(field.area(), field.cell)
	shaped.copy_from(field)
	shaped.heights = MapEdge.shape(field, edge, locked, _m.map.start_seed)
	_m.map.terrain = TerrainCodec.encode(shaped)


func _border_height(p: Vector2) -> float:
	var field := _m.terrain.field
	var inside := field.area().grow(-field.cell)
	var q := Vector2(
		clampf(p.x, inside.position.x, inside.end.x), clampf(p.y, inside.position.y, inside.end.y)
	)
	return field.height_at(q.x, q.y)
