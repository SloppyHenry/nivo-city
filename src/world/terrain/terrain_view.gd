class_name TerrainView
extends Node3D
## Sichtbares Gelände: eine Mesh-Instanz je Kachel (256 m), nur für Kacheln mit gemaltem
## Inhalt. Stufe 1 (sofort): grobes Gitter aus den Zellmitten. Stufe 2 (Hintergrund): feines
## Gitter mit der Höhenfunktion der Straßen ([ConformedHeight]: Böschungen). Neubau je Kachel.

## Teilung der feinen Stufe (4 m).
const FINE_SUB := 2

var field: HeightField
## Straßenplan der feinen Stufe: daraus entstehen Einschnitte und Dämme ([ConformedHeight]);
## null = nur das Gitter selbst. Wird nur gelesen, nie verändert.
var fine_plan: StreetPlanData
var last_coarse_ms := 0.0
var last_fine_ms := 0.0
## Anzahl der Kacheln mit Mesh.
var tile_count := 0
## Solange true, startet die feine Stufe nicht (während eines Pinselstrichs).
var hold := false

var _tiles := {}
var _mat := StandardMaterial3D.new()
var _task := -1
var _prep := -1
var _conformed: GroundHeight
var _job_tiles: Array = []
var _results: Array = []
var _pending := {}
var _t_fine := 0
var _snapshot: HeightField


func _ready() -> void:
	name = "TerrainView"
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	TerrainTileMesher.indices(HeightField.TILE)
	TerrainTileMesher.indices(HeightField.TILE * FINE_SUB)


## Grobe Kacheln neu bauen (sofort); die feine Stufe folgt im Hintergrund.
func refresh(tiles: Array) -> void:
	var t0 := Time.get_ticks_usec()
	for t: Vector2i in tiles:
		var flat := TerrainTileMesher.is_flat(field, t)
		_set_tile(t, [] if flat else TerrainTileMesher.build(field, t, 1, field))
		_pending[t] = true
	last_coarse_ms = float(Time.get_ticks_usec() - t0) / 1000.0


## Kacheln [tiles] für die feine Stufe vormerken (ohne das grobe Bild zu ändern).
func mark_fine(tiles: Array) -> void:
	for t: Vector2i in tiles:
		_pending[t] = true


## Kacheln unter den Linien [param lines] (xz) für die feine Stufe vormerken.
func mark_fine_lines(lines: Array) -> void:
	var tiles := {}
	for line: PackedVector2Array in lines:
		for q: Vector2 in line:
			var c := field.cell_of(q.x, q.y)
			tiles[Vector2i(c.x / HeightField.TILE, c.y / HeightField.TILE)] = true
	mark_fine(tiles.keys())


## Alle Kacheln des Gitters prüfen und bauen (Laden, Rückgängig).
func refresh_all() -> void:
	var n := field.tile_count()
	var all: Array = []
	for z: int in n.y:
		for x: int in n.x:
			all.append(Vector2i(x, z))
	refresh(all)


## Jeden Frame: fertige feine Stufe einsetzen, nächste starten.
func process() -> void:
	if _prep >= 0 and WorkerThreadPool.is_task_completed(_prep):
		_start_tiles()
	if _task >= 0 and WorkerThreadPool.is_group_task_completed(_task):
		_finish_fine()
	if _task < 0 and _prep < 0 and not hold and not _pending.is_empty():
		_start_fine()


func is_busy() -> bool:
	return _task >= 0 or _prep >= 0 or not _pending.is_empty()


## Beenden: laufende Aufgabe abwarten (Ergebnis verwerfen).
func shutdown() -> void:
	if _prep >= 0:
		WorkerThreadPool.wait_for_task_completion(_prep)
		_prep = -1
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	_pending.clear()


## Wartet auf alle ausstehenden feinen Kacheln (Messung, Test).
func settle() -> void:
	while is_busy():
		if _prep >= 0:
			WorkerThreadPool.wait_for_task_completion(_prep)
		elif _task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(_task)
		process()


func _start_fine() -> void:
	_job_tiles = _pending.keys()
	_pending.clear()
	_snapshot = HeightField.new()
	_snapshot.copy_from(field)
	_t_fine = Time.get_ticks_usec()
	var snap := _snapshot
	var plan := fine_plan
	_conformed = snap
	_prep = WorkerThreadPool.add_task(
		func() -> void: _conformed = ConformedHeight.create(plan, snap) if plan != null else snap,
		false,
		"Gelaende-Boeschung"
	)


func _start_tiles() -> void:
	WorkerThreadPool.wait_for_task_completion(_prep)
	_prep = -1
	_results = []
	_results.resize(_job_tiles.size())
	var snap := _snapshot
	var tiles := _job_tiles
	var out := _results
	var ground := _conformed
	var work := func(i: int) -> void:
		var t: Vector2i = tiles[i]
		if not TerrainTileMesher.is_flat(snap, t):
			out[i] = TerrainTileMesher.build(snap, t, FINE_SUB, ground)
	_task = WorkerThreadPool.add_group_task(work, _job_tiles.size(), -1, true, "Gelaende-Fein")


func _finish_fine() -> void:
	WorkerThreadPool.wait_for_group_task_completion(_task)
	_task = -1
	for i: int in _job_tiles.size():
		var t: Vector2i = _job_tiles[i]
		if _pending.has(t):
			continue
		if _results[i] != null:
			_set_tile(t, _results[i])
	_job_tiles = []
	_results = []
	last_fine_ms = float(Time.get_ticks_usec() - _t_fine) / 1000.0


func _set_tile(t: Vector2i, arrays: Array) -> void:
	var inst: MeshInstance3D = _tiles.get(t)
	if TerrainTileMesher.is_flat(field, t):
		if inst != null:
			inst.queue_free()
			_tiles.erase(t)
			tile_count = _tiles.size()
		return
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = arrays[0]
	a[Mesh.ARRAY_NORMAL] = arrays[1]
	a[Mesh.ARRAY_COLOR] = arrays[2]
	a[Mesh.ARRAY_INDEX] = arrays[3]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	if inst == null:
		inst = MeshInstance3D.new()
		inst.name = "T_%d_%d" % [t.x, t.y]
		inst.material_override = _mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		_tiles[t] = inst
		tile_count = _tiles.size()
	inst.mesh = mesh
