class_name LandscapeStreamer
extends Node3D
## Landschafts-Inhalt der Geländekacheln (W3.1): baut pro Kachel höchstens einen
## Satz MultiMesh-Instanzen (Props, Stämme, Kronen) aus dem LandscapePlanner und
## nimmt sie mit der Kachel wieder weg. Inhalt nur für Kacheln bis Schritt 16;
## der Detailfaktor je Schritt skaliert die Baumdichte im Planer.

const UPDATE_INTERVAL := 0.25
## Kacheln ab diesem Schritt bekommen keinen Inhalt mehr.
const MAX_STEP := 16
## Detailfaktor je Kachel-Schritt: nah voll, fern reduziert.
const DETAIL_BY_STEP := {4: 1.0, 8: 0.7, 16: 0.4}

var _ctx: LandscapePlanner.Ctx = null
var _terrain: TerrainStreamer = null
## Thread-Pool für die reine Kachelplanung (T1.1); MultiMeshes bleiben Mainthread.
var _pool := BuildPool.new()
var _content: Dictionary = {}
var _pending: Array[Vector2] = []
var _timer := 0.0
## Mikrosekunden des letzten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_last: int = 0
## Mikrosekunden des längsten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_max: int = 0
var _props_mat: Material = null
var _trunk_mat: Material = null
var _box: BoxMesh = null


## Kartendaten, Landnutzung, Höhenfeld und der Terrain-Streamer (Kachel-Zustand).
func setup(
	data: WorldMapData, uses: LandUseMap, field: HeightField, terrain: TerrainStreamer
) -> void:
	_ctx = LandscapePlanner.Ctx.new()
	_ctx.data = data
	_ctx.uses = uses
	_ctx.field = field
	if terrain.roads != null:
		_ctx.corridor = terrain.roads.corridor
	_terrain = terrain
	# reine Planungs-Funktion für den Worker-Thread; lokale Kopie fängt den Ctx ein
	var ctx := _ctx
	_pool.setup(
		func(k: Array) -> LandscapePlanner.Plan:
			return LandscapePlanner.plan_tile(ctx, k[0], k[1], k[2])
	)


## Alle 0,25 s abgleichen, höchstens einen Inhalt je Bild bauen.
func _process(delta: float) -> void:
	if _terrain == null or _ctx == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var t0 := Time.get_ticks_usec()
	var camera_xz := Vector2(camera.global_position.x, camera.global_position.z)
	_timer += delta
	if _timer >= UPDATE_INTERVAL:
		_timer = 0.0
		_sync(camera_xz)
	_submit_builds()
	_collect_builds()
	_record_build(Time.get_ticks_usec() - t0)


## Beim Verlassen des Baums auf laufende Planungs-Tasks warten (keine Leaks, T1.1).
func _exit_tree() -> void:
	_pool.wait_all()


## Merkt [usec] als letzten und ggf. längsten Bau-Schritt.
func _record_build(usec: int) -> void:
	build_usec_last = usec
	build_usec_max = maxi(build_usec_max, usec)


## Inhalt wegnehmen, dessen Kachel fehlt oder zu grob ist; fehlende Kacheln
## (bis MAX_STEP) als Warteliste nach Abstand sortieren.
func _sync(camera_xz: Vector2) -> void:
	var gone: Array[Vector2] = []
	for origin: Vector2 in _content.keys():
		var step := _terrain.tile_step_at(origin)
		if step <= 0 or step > MAX_STEP:
			gone.append(origin)
	for origin: Vector2 in gone:
		var node: Node3D = _content[origin]
		_content.erase(origin)
		node.queue_free()
	_pending = []
	var pairs: Array = []
	for origin: Vector2 in _terrain.tile_origins():
		var step := _terrain.tile_step_at(origin)
		if step <= 0 or step > MAX_STEP or _content.has(origin):
			continue
		pairs.append([TerrainStreamer.rect_distance(origin, camera_xz), origin])
	pairs.sort_custom(func(a: Variant, b: Variant) -> bool: return float(a[0]) < float(b[0]))
	for pair: Array in pairs:
		_pending.append(pair[1])


## Reicht bis zu MAX_IN_FLIGHT Kacheln der Warteliste als Planungs-Tasks ein (T1.1).
func _submit_builds() -> void:
	while not _pending.is_empty() and _pool.in_flight() < BuildPool.MAX_IN_FLIGHT:
		var origin: Vector2 = _pending[0]
		_pending.remove_at(0)
		var step := _terrain.tile_step_at(origin)
		if step <= 0 or step > MAX_STEP or _content.has(origin):
			continue
		var tx := int(origin.x / LandscapePlanner.TILE)
		var tz := int(origin.y / LandscapePlanner.TILE)
		var detail: float = DETAIL_BY_STEP.get(step, 0.4)
		_pool.submit([tx, tz, detail])


## Holt fertige Pläne ab und baut sie an; nicht mehr gewollte Ergebnisse werden verworfen.
func _collect_builds() -> void:
	for key: Variant in _pool.result_keys():
		var plan: Variant = _pool.take(key)
		if plan == null:
			continue
		var origin: Vector2 = LandscapePlanner.tile_origin(int(key[0]), int(key[1]))
		var step := _terrain.tile_step_at(origin)
		if _content.has(origin) or step <= 0 or step > MAX_STEP:
			continue
		_place_content(origin, plan)


## Baut einen fertigen Plan: ein Node3D mit drei MultiMeshes (Mainthread).
func _place_content(origin: Vector2, plan: LandscapePlanner.Plan) -> void:
	var tx := int(origin.x / LandscapePlanner.TILE)
	var tz := int(origin.y / LandscapePlanner.TILE)
	var node := Node3D.new()
	node.name = "Land_%d_%d" % [tx, tz]
	_add_meshes(node, plan)
	add_child(node)
	_content[origin] = node


## Die drei MultiMesh-Instanzen aus dem Plan anhängen.
func _add_meshes(node: Node3D, plan: LandscapePlanner.Plan) -> void:
	_ensure_materials()
	if not plan.boxes.is_empty():
		node.add_child(
			PropInstancer.transforms("Props", _box, plan.boxes, plan.box_colors, _props_mat)
		)
	if not plan.trunks.is_empty():
		node.add_child(
			PropInstancer.transforms(
				"Trunks", _box, plan.trunks, PropInstancer.EMPTY_COLORS, _trunk_mat
			)
		)
	if not plan.crowns.is_empty():
		node.add_child(
			PropInstancer.transforms("Crowns", _box, plan.crowns, plan.crown_colors, _props_mat)
		)


## Einheitswürfel und die zwei Materialien einmalig anlegen.
func _ensure_materials() -> void:
	if _box != null:
		return
	_box = BoxMesh.new()
	_box.size = Vector3.ONE
	_props_mat = PropInstancer.plain_material(Color.WHITE, 0.9)
	_props_mat.vertex_color_use_as_albedo = true
	_trunk_mat = PropInstancer.plain_material(NeonPalette.TREE_TRUNK, 0.9)
