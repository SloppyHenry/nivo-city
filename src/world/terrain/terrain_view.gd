class_name TerrainView
extends Node3D
## Visible terrain: one mesh instance per tile (256 m), only for tiles with painted
## content. Stage 1 (instant): coarse grid from the cell centers. Stage 2 (background): fine
## grid with the streets' height function ([ConformedHeight]: slopes). Rebuild per tile.

## Subdivision of the fine stage (4 m).
const FINE_SUB := 2
## Time per frame for showing finished tiles (ms).
const SHOW_MS := 8.0

var field: HeightField
## Street plan of the fine stage: cuts and embankments come from it ([ConformedHeight]);
## null = only the grid itself. Only read, never changed.
var fine_plan: StreetPlanData
var last_coarse_ms := 0.0
var last_fine_ms := 0.0
## Number of tiles with a mesh.
var tile_count := 0
## While true, the fine stage doesn't start (during a brush stroke).
var hold := false

var _tiles := {}
var _mat := ShaderMaterial.new()
var _layers := TerrainLayers.new()
var _portals: TunnelPortals
var _kit: KitModels
var _task := -1
var _prep := -1
var _conformed: GroundHeight
var _near: Image
var _job_tiles: Array = []
var _results: Array = []
## Next tile of [member _job_tiles] to show; -1 = none is waiting.
var _showing := -1
var _pending := {}
var _t_fine := 0
var _snapshot: HeightField
var _cut := GroundCut.new()


func _ready() -> void:
	name = "TerrainView"
	_mat.shader = load("res://src/world/terrain/terrain.gdshader") as Shader
	TerrainGround.dress(_mat)
	Settings.changed.connect(_on_settings_changed)
	SnowLayer.put_on(_mat)
	TerrainTileMesher.indices(HeightField.TILE)
	TerrainTileMesher.indices(HeightField.TILE * FINE_SUB)


func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		TerrainGround.refresh()


func _exit_tree() -> void:
	GroundCut.current = {}
	DrawnGround.clear()


## Rebuild coarse tiles (instantly); the fine stage follows in the background. The loading screen
## waits for the fine stage, so behind it the coarse one is left out.
func refresh(tiles: Array) -> void:
	var t0 := Time.get_ticks_usec()
	var unseen := WorldLoadScreen.is_active()
	for t: Vector2i in tiles:
		var flat := TerrainTileMesher.is_flat(field, t)
		if flat or not unseen:
			_set_tile(t, [] if flat else TerrainTileMesher.build(field, t, 1, field))
		_pending[t] = true
	last_coarse_ms = float(Time.get_ticks_usec() - t0) / 1000.0


## Queue tiles [tiles] for the fine stage (without changing the coarse image).
func mark_fine(tiles: Array) -> void:
	for t: Vector2i in tiles:
		_pending[t] = true


## Queue the tiles under the lines [param lines] (xz) for the fine stage.
## Every tile a line piece or its slopes ([ConformedHeight]) reach counts, not only the
## tiles of the points (long straight streets cross whole tiles between two points).
func mark_fine_lines(lines: Array) -> void:
	var tiles := {}
	var reach := ConformedHeight.SHOULDER + ConformedHeight.REACH + ConformedHeight.FADE + 16.0
	for line: PackedVector2Array in lines:
		for i: int in line.size():
			var b := line[mini(i + 1, line.size() - 1)]
			var box := Rect2(line[i], Vector2.ZERO).expand(b).grow(reach)
			for t: Vector2i in field.tiles_in(box):
				tiles[t] = true
	mark_fine(tiles.keys())


## Check and build all tiles of the grid (load, undo).
func refresh_all() -> void:
	var n := field.tile_count()
	var all: Array = []
	for z: int in n.y:
		for x: int in n.x:
			all.append(Vector2i(x, z))
	refresh(all)


## Every frame: apply the finished fine stage, start the next one.
func process() -> void:
	if TerrainCityWater.changed() and field != null:
		refresh_all()
	if _prep >= 0 and WorkerThreadPool.is_task_completed(_prep):
		_start_tiles()
	if _task >= 0 and WorkerThreadPool.is_group_task_completed(_task):
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
		_showing = 0
	if _showing >= 0:
		_show_fine(INF if WorldLoadScreen.is_active() else SHOW_MS)
	elif _task < 0 and _prep < 0 and not hold and not _pending.is_empty():
		_start_fine()


func is_busy() -> bool:
	return (
		_task >= 0
		or _prep >= 0
		or _showing >= 0
		or not _pending.is_empty()
		or (_kit != null and _kit.is_busy())
	)


## Beenden: laufende Aufgabe abwarten (Ergebnis verwerfen).
func shutdown() -> void:
	if _prep >= 0:
		WorkerThreadPool.wait_for_task_completion(_prep)
		_prep = -1
	if _task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	_showing = -1
	_pending.clear()


## Waits for all pending fine tiles (benchmark, test).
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
		func() -> void:
			_conformed = ConformedHeight.create(plan, snap) if plan != null else snap
			_near = TerrainGround.near_image(snap, plan),
		false,
		"Gelaende-Boeschung"
	)


func _start_tiles() -> void:
	WorkerThreadPool.wait_for_task_completion(_prep)
	_prep = -1
	TerrainGround.publish(_snapshot, _near)
	_results = []
	_results.resize(_job_tiles.size())
	var snap := _snapshot
	var tiles := _job_tiles
	var out := _results
	var ground := _conformed
	var work := func(i: int) -> void:
		var t: Vector2i = tiles[i]
		if not TerrainTileMesher.is_flat(snap, t):
			out[i] = TerrainTileMesher.build(snap, t, WaterBed.fine_sub(snap, t, FINE_SUB), ground)
	_task = WorkerThreadPool.add_group_task(work, _job_tiles.size(), -1, true, "Gelaende-Fein")


## Shows the finished tiles for [param budget_ms]; those that changed again meanwhile wait.
func _show_fine(budget_ms: float) -> void:
	var t0 := Time.get_ticks_usec()
	while _showing < _job_tiles.size():
		var i := _showing
		var t: Vector2i = _job_tiles[i]
		_showing += 1
		if not _pending.has(t) and _results[i] != null:
			_set_tile(t, _results[i])
			_cut.set_tile(t, _results[i][4])
		if float(Time.get_ticks_usec() - t0) / 1000.0 >= budget_ms:
			return
	_showing = -1
	_cut.publish(self, field)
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
		_cut.set_tile(t, PackedByteArray())
		DrawnGround.set_tile(field, t, PackedVector3Array())
		return
	DrawnGround.set_tile(field, t, arrays[0])
	arrays = TerrainCityWater.apply(field, arrays)
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = arrays[0]
	a[Mesh.ARRAY_NORMAL] = arrays[1]
	a[Mesh.ARRAY_COLOR] = arrays[2]
	a[Mesh.ARRAY_INDEX] = arrays[3]
	var mesh := TerrainStages.mesh(a)
	if inst == null:
		inst = MeshInstance3D.new()
		inst.name = "T_%d_%d" % [t.x, t.y]
		inst.material_override = _layers.material(_mat)
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		_tiles[t] = inst
		tile_count = _tiles.size()
	inst.mesh = mesh
	_set_mist(inst, mesh, arrays[0], t)


## Tunnel mouths ([method TunnelPortal.of_line]) open the terrain; modelled portals stand
## there ([TunnelPortals]).
func set_portals(portals: Array) -> void:
	_layers.set_portals([_mat], portals)
	if _portals == null:
		_portals = TunnelPortals.new()
		add_child(_portals)
	_portals.sync(portals)


## Modelled kit parts (piers, abutments, edges, tunnel lining) of [param idx] ([KitModels]).
func set_kit(idx: StreetKindIndex) -> void:
	if _kit == null:
		_kit = KitModels.new()
		add_child(_kit)
	_kit.sync(idx)


## Underground view on/off: terrain see-through, tunnels highlighted ([TunnelLooks]).
func set_underground(on: bool) -> void:
	_layers.underground = on
	for inst: MeshInstance3D in _tiles.values():
		inst.material_override = _layers.material(_mat)
	TunnelLooks.show_underground(on)


## Terrain materials: normal and see-through (the map editor brightens them).
func materials() -> Array[ShaderMaterial]:
	return [_mat, _layers.ghost]


func is_underground() -> bool:
	return _layers.underground


## Ground mist over the sea and canal parts of a tile; tiles without them get none. A river or
## lake bed lies at sea height too, but such water has its own mist: a second one would lie
## in the same plane as its surface and flicker through it in patches.
func _set_mist(inst: MeshInstance3D, mesh: Mesh, verts: PackedVector3Array, t: Vector2i) -> void:
	var water_y := TerrainTileMesher.WATER_LEVEL - TerrainMesh.SINK
	var mist: WaterMist = inst.get_node_or_null(^"WasserNebel")
	var wet := false
	for v: Vector3 in verts:
		if absf(v.y - water_y) < 0.01:
			wet = true
			break
	if wet and field.waters.touches(field.tile_rect(t)) and not field.has_sea(t):
		wet = false
	if not wet:
		if mist != null:
			mist.queue_free()
		return
	if mist == null:
		mist = WaterMist.new()
		mist.name = "WasserNebel"
		inst.add_child(mist)
	mist.add_layers(mesh, water_y)
