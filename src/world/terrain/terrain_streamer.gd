class_name TerrainStreamer
extends Node3D
## Die Geländekacheln um die Kamera und eine grobe Mesh über die ganze Karte (Horizont).
##
## Die Entscheidungen sind reine Funktionen – `band_limit`, `step_for`, `origins_for`,
## `freed` – und damit ohne Node testbar. Der Knoten führt sie aus: höchstens eine Kachel
## je Bild bauen, Kacheln über 1.3 × Bandende werden weggenommen (Mesh und Node, nicht nur
## unsichtbar). Die grobe Mesh bleibt immer liegen und liegt 2 m unter dem Terrain.

const TILE := TerrainMesher.TILE
const COARSE_STEP := 80.0
const COARSE_DROP := 2.0
const FREE_FACTOR := 1.3
const UPDATE_INTERVAL := 0.25
## Die Schritte je Sichtband, von Nah bis Fern.
const BAND_STEPS: Array[int] = [4, 8, 16, 32]

var _field: HeightField = null
var _uses: LandUseMap = null
var _corridor: RoadCorridor = null
## Die gebündelten Regionsstraßen (Pfade, Profile, Korridor) dieser Welt.
var roads: RegionRoads = null
## Die geladenen Kartendaten (z. B. für den Landschafts-Streamer, W3).
var map_data: WorldMapData = null
var _tiles: Dictionary = {}
var _tile_steps: Dictionary = {}
var _pending: Array[Vector2] = []
var _timer := 0.0
var _horizon: MeshInstance3D = null
var _refiner: HorizonRefiner = null
## Thread-Pool für das reine Meshing der Kacheln (T1.1); Mesh/Node bleibt Mainthread.
var _pool := BuildPool.new()
## Mikrosekunden des letzten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_last: int = 0
## Mikrosekunden des längsten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_max: int = 0


## Höhenfeld, Landnutzung und optionaler Straßenkorridor; legt horizon-Mesh und Kacheln an.
func setup(field: HeightField, uses: LandUseMap, corridor: RoadCorridor = null) -> void:
	_field = field
	_uses = uses
	_corridor = corridor
	# reine Bau-Funktion für den Worker-Thread; lokale Kopien fangen die Daten ein
	var f := _field
	var u := _uses
	var c := _corridor
	_pool.setup(
		func(k: Array) -> TerrainMesher.Tile: return TerrainMesher.build_tile(f, u, k[0], k[1], c)
	)
	_build_horizon()
	_pending = _wanted(Vector2.ZERO)


## Das Höhenfeld des Streamers (z. B. für die Gelände-Kollision der Kamera).
func height_field() -> HeightField:
	return _field


## Die Regionsstraßen dieser Welt (Pfade, Profile, Korridor); null vor setup().
func region_roads() -> RegionRoads:
	return roads


## Die Landnutzung des Streamers (z. B. für den Landschafts-Streamer, W3).
func land_uses() -> LandUseMap:
	return _uses


## Die Ursprünge aller liegenden Kacheln.
func tile_origins() -> Array[Vector2]:
	var origins: Array[Vector2] = []
	for origin: Vector2 in _tiles.keys():
		origins.append(origin)
	return origins


## Der Schritt der Kachel zu [origin]; -1, wenn keine Kachel dort liegt.
func tile_step_at(origin: Vector2) -> int:
	return int(_tile_steps.get(origin, -1))


## Beim Start: Höhenfeld und Kartendaten laden, Straßenkorridor bauen, Gelände legen.
func _ready() -> void:
	if _field != null:
		return
	var field := HeightField.load_file()
	var data := WorldMapData.load_file()
	if field == null or data == null:
		push_error("Geländekacheln brauchen Höhenfeld und Weltkarte.")
		return
	var uses := LandUseMap.from_map(data)
	roads = RegionRoads.build(data, field, uses)
	map_data = data
	setup(field, uses, roads.corridor)


## baut höchstens eine Kachel je Bild; die Entfernungen alle 0,25 s neu.
func _process(delta: float) -> void:
	if _field == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var t0 := Time.get_ticks_usec()
	var camera_xz := Vector2(camera.global_position.x, camera.global_position.z)
	_timer += delta
	if _timer >= UPDATE_INTERVAL:
		_timer = 0.0
		_pending = _wanted(camera_xz)
		_free_stale(camera_xz)
	_submit_builds(camera_xz)
	_collect_builds(camera_xz)
	if _refiner != null and _refiner.swap_into(_horizon):
		_refiner = null  # feine Horizont-Mesh liegt
	_record_build(Time.get_ticks_usec() - t0)


## Beim Verlassen des Baums auf laufende Build-Tasks warten (keine Leaks, T1.1).
func _exit_tree() -> void:
	_pool.wait_all()
	if _refiner != null:
		_refiner.wait()


## Merkt [usec] als letzten und ggf. längsten Bau-Schritt.
func _record_build(usec: int) -> void:
	build_usec_last = usec
	build_usec_max = maxi(build_usec_max, usec)


## Die grobe Mesh über die ganze Karte; sie liegt 2 m unter dem Terrain.
func _build_horizon() -> void:
	if _field == null or _uses == null:
		return
	var span := float(_field.size - 1) * _field.cell
	var extent := _field.origin + Vector2(span, span)
	var tile := TerrainMesher.build_area(
		_field, _uses, _field.origin, extent, COARSE_STEP, COARSE_DROP, _corridor
	)
	_horizon = MeshInstance3D.new()
	_horizon.name = "Horizon"
	_horizon.mesh = TerrainMesher.mesh_from(tile)
	add_child(_horizon)
	_refiner = HorizonRefiner.new()
	_refiner.prepare(_field, _uses, _field.origin, extent, COARSE_DROP, _corridor)


## Die Ursprünge, die das Sichtband erreichen und noch nicht liegen – nach Abstand geordnet.
func _wanted(camera_xz: Vector2) -> Array[Vector2]:
	var wanted: Array[Vector2] = []
	for origin: Vector2 in origins_for(camera_xz, _stage()):
		var distance := rect_distance(origin, camera_xz)
		if not _tiles.has(origin) or needs_refine(tile_step_at(origin), distance, _stage()):
			wanted.append(origin)
	return wanted


## die Sichtstufe aus den Einstellungen (kein eigener Schlüssel)
func _stage() -> int:
	return int(Settings.data.graphics.view_distance)


## Reicht bis zu MAX_IN_FLIGHT Kacheln der Warteliste als Thread-Tasks ein (T1.1).
func _submit_builds(camera_xz: Vector2) -> void:
	while not _pending.is_empty() and _pool.in_flight() < BuildPool.MAX_IN_FLIGHT:
		var origin: Vector2 = _pending[0]
		_pending.remove_at(0)
		var step := step_for(rect_distance(origin, camera_xz), _stage())
		if step <= 0 or (_tiles.has(origin) and tile_step_at(origin) <= step):
			continue
		_pool.submit([origin, step])


## Holt fertige Kacheln ab und legt sie an; nicht mehr gewollte Ergebnisse werden verworfen.
func _collect_builds(camera_xz: Vector2) -> void:
	for key: Variant in _pool.result_keys():
		var tile: Variant = _pool.take(key)
		if tile == null:
			continue
		var origin: Vector2 = key[0]
		var step: int = key[1]
		if _tiles.has(origin) and tile_step_at(origin) <= step:
			continue
		if step_for(rect_distance(origin, camera_xz), _stage()) <= 0:
			continue
		_place_tile(origin, step, tile)


## Legt eine fertige Kachel an: Mesh auf dem Mainthread, dann Node.
func _place_tile(origin: Vector2, step: int, tile: TerrainMesher.Tile) -> void:
	if tile.verts.is_empty():
		return
	var placed := MeshInstance3D.new()
	placed.name = "Tile_%d_%d" % [int(origin.x), int(origin.y)]
	placed.mesh = TerrainMesher.mesh_from(tile)
	if _tiles.has(origin):
		(_tiles[origin] as Node).queue_free()  # gröbere Kachel erst jetzt ersetzen: keine Lücke
	add_child(placed)
	_tiles[origin] = placed
	_tile_steps[origin] = step


## Kacheln über dem 1.3-Fachen des Bandendes wegnehmen: Mesh und Node, nicht nur unsichtbar.
func _free_stale(camera_xz: Vector2) -> void:
	var gone: Array[Vector2] = []
	for origin: Vector2 in _tiles.keys():
		if freed(origin, camera_xz, int(_tile_steps[origin]), _stage()):
			gone.append(origin)
	for origin: Vector2 in gone:
		var placed: MeshInstance3D = _tiles[origin]
		_tiles.erase(origin)
		_tile_steps.erase(origin)
		placed.queue_free()


## Das Bandende je Band aus der Sichtweiten-Tabelle: die Mittelwerte der Spalten.
static func band_limit(stage: int, band: int) -> float:
	var near := ViewRanges.end(stage, 0)
	var mid := ViewRanges.end(stage, 1)
	var glow := ViewRanges.end(stage, 2)
	var limits: Array[float] = [
		near, (near + mid) * 0.5, (mid + glow) * 0.5, ViewRanges.camera_far(stage)
	]
	return limits[clampi(band, 0, limits.size() - 1)]


## true, wenn die liegende Kachel mit [current_step] für [distance] zu grob ist (nachbauen).
static func needs_refine(current_step: int, distance: float, stage: int) -> bool:
	var step := step_for(distance, stage)
	return step > 0 and step < current_step


## Das Band zu einem Abstand; -1 über dem letzten Bandende.
static func band_of(distance: float, stage: int) -> int:
	for band: int in range(BAND_STEPS.size()):
		if distance <= band_limit(stage, band) + 0.0001:
			return band
	return -1


## Der Schritt des Sichtbands zu einem Abstand; -1 jenseits der Sichtweite.
static func step_for(distance: float, stage: int) -> int:
	var band := band_of(distance, stage)
	if band < 0:
		return -1
	return BAND_STEPS[band]


## Der Abstand der Kamera zum Rechteck einer Kachel (die näheste Stelle der Kachel).
static func rect_distance(origin: Vector2, camera_xz: Vector2) -> float:
	var nearest := Vector2(
		clampf(camera_xz.x, origin.x, origin.x + TILE),
		clampf(camera_xz.y, origin.y, origin.y + TILE)
	)
	return nearest.distance_to(camera_xz)


## Reicht die Kachel bis [limit]?
static func reaches(origin: Vector2, camera_xz: Vector2, limit: float) -> bool:
	return rect_distance(origin, camera_xz) <= limit


## Die Kachel-Ursprünge, die die Sichtweite erreichen – nach Abstand geordnet, aufgestellt.
static func origins_for(camera_xz: Vector2, stage: int) -> Array[Vector2]:
	var far := ViewRanges.camera_far(stage)
	var pairs: Array = []
	for z: float in _axis_values(camera_xz.y, far):
		for x: float in _axis_values(camera_xz.x, far):
			var origin := Vector2(x, z)
			if reaches(origin, camera_xz, far):
				pairs.append([rect_distance(origin, camera_xz), origin])
	pairs.sort_custom(func(a: Variant, b: Variant) -> bool: return float(a[0]) < float(b[0]))
	var origins: Array[Vector2] = []
	for pair: Array in pairs:
		var point: Vector2 = pair[1]
		origins.append(point)
	return origins


## Die Kachel-Ursprünge einer Achse: Vielfache von 256 innerhalb von [far].
static func _axis_values(axis: float, far: float) -> Array[float]:
	var values: Array[float] = []
	var value := floorf((axis - far) / TILE) * TILE
	var last := floorf((axis + far) / TILE) * TILE
	while value <= last:
		values.append(value)
		value += TILE
	return values


## true, wenn die Kachel über dem 1.3-Fachen ihres Bandendes liegt (wegnehmen).
static func freed(origin: Vector2, camera_xz: Vector2, step: int, stage: int) -> bool:
	var band := BAND_STEPS.find(step)
	if band < 0:
		return true
	return rect_distance(origin, camera_xz) > band_limit(stage, band) * FREE_FACTOR
