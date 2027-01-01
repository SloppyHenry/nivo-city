class_name RoadHeight
extends RefCounted
## Height of the drawn road surface: reads the same triangles the visible meshes are made
## from ([RoadStore] in build mode, otherwise the areas of the [StreetBuilder]). For each 32 m cell,
## a 4 m grid of the triangles is created on the first query.

## Areas AI cars drive on.
const DRIVE_LABELS: Array[String] = ["Asphalt", "Pflaster", "Gehweg", "Kantstein"]
## All walkable and drivable street surfaces (including footpaths, trails and stairs).
const LABELS: Array[String] = [
	"Asphalt",
	"Pflaster",
	"Gehweg",
	"Kantstein",
	"Parkweg",
	"Schotterweg",
	"Waldweg",
	"Treppe",
]
## How far the surface may lie below or above the reference height (m): separates a bridge from
## the street below.
const BELOW := 2.5
const ABOVE := 1.2
const BUCKET := 4.0
const SIDE := int(RoadStore.CELL / BUCKET)
## Edge tolerance of the triangles (barycentric).
const EDGE := 0.001

var _store: RoadStore = null
var _streets: StreetBuilder = null
## Surfaces and terrain without a scene ([method use_surfaces]).
var _loose := {}
var _loose_ground: GroundHeight = null
## Terrain next to the street (build mode: that of the street editor).
var _editor: RoadEditor = null
## Cells from the [StreetBuilder] (only without [RoadStore]).
var _own := {}
var _split := false
## Cell -> array of the grids (each a PackedVector3Array, three corners per triangle).
var _index := {}
var _stamp := -1


## Source build mode: [param store] draws the streets.
func use_store(store: RoadStore, editor: RoadEditor) -> void:
	_store = store
	_editor = editor
	_index.clear()


## Source without build mode: the meshes of [param streets].
func use_streets(streets: StreetBuilder) -> void:
	_streets = streets
	_own = {}
	_split = false
	_index.clear()


## Source without a scene (dedicated server, tests): label -> [StreetMesher.Surface], beside
## them the terrain [param ground].
func use_surfaces(surfaces: Dictionary, ground: GroundHeight = null) -> void:
	_store = null
	_streets = null
	_loose = surfaces
	_loose_ground = ground
	_split = false
	_own = {}
	_index.clear()


## The streets of the build mode; null without it.
func store() -> RoadStore:
	return _store


## Counts changes of the road surface (cars then pose themselves anew).
func stamp() -> int:
	return 0 if _store == null else _store.stamp


## All drivable areas in one piece ([code][corners, indices][/code]) for the
## Rust traffic; empty in build mode ([RoadFeed] does it there) and without streets.
func merged_surfaces() -> Array:
	if _store != null:
		return []
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for label: String in DRIVE_LABELS:
		var surf := _surface(label)
		if surf == null:
			continue
		var base := verts.size()
		verts.append_array(surf.verts)
		for i: int in surf.indices:
			indices.append(base + i)
	return [] if indices.is_empty() else [verts, indices]


## Terrain next to the road surface (drawn conformed terrain when available).
func ground_at(x: float, z: float) -> float:
	var drawn := DrawnGround.height_at(x, z)
	if not is_nan(drawn):
		return drawn
	if _editor != null:
		return _editor.ground.height_at(x, z)
	var beside := terrain()
	# At quays and walls the land is level up to the edge: the coarse grid knows only a slope.
	if beside is HeightField:
		var field := beside as HeightField
		if field.waters.works.touches(Rect2(x, z, 0.01, 0.01)):
			return field.bed_height_at(x, z)
	return 0.0 if beside == null else beside.height_at(x, z)


## The terrain object next to the road ([HeightField] on an editor map with terrain).
func terrain() -> GroundHeight:
	if _editor != null:
		return _editor.ground
	return _loose_ground if _streets == null else _streets.ground


## Topmost driving surface at (x, z) near [param near]; NAN without a surface. [param near] = INF:
## the topmost surface at all. The floor of a yard ([YardModels]) and the levels of a car park
## ([ParkingDecks]) count as well.
func height_at(x: float, z: float, near: float = INF) -> float:
	var deck := ParkingDecks.height_at(x, z, near, ParkingDecks.WHEEL_UP)
	if not is_nan(deck):
		return deck
	var yard := YardModels.height_at(x, z, near)
	return _street_at(x, z, near) if is_nan(yard) else yard


func _street_at(x: float, z: float, near: float) -> float:
	var c := RoadStore.cell_of(Vector2(x, z))
	var grid := _grid(c)
	if grid.is_empty():
		return NAN
	var local := Vector2(x, z) - RoadStore.cell_rect(c).position
	var bx := clampi(int(local.x / BUCKET), 0, SIDE - 1)
	var bz := clampi(int(local.y / BUCKET), 0, SIDE - 1)
	var tris: PackedVector3Array = grid[bz * SIDE + bx]
	var lo := -INF if near == INF else near - BELOW
	var hi := INF if near == INF else near + ABOVE
	var best := NAN
	for i: int in range(0, tris.size(), 3):
		var y := _on_triangle(tris[i], tris[i + 1], tris[i + 2], x, z)
		if y >= lo and y <= hi and not y <= best:
			best = y
	return best


## Surface triangles (three corners each) whose 4 m cells touch [param rect].
func triangles_in(rect: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	var lo := Vector2i((rect.position / BUCKET).floor())
	var hi := Vector2i((rect.end / BUCKET).floor())
	for bx: int in range(lo.x, hi.x + 1):
		for bz: int in range(lo.y, hi.y + 1):
			var p := (Vector2(bx, bz) + Vector2(0.5, 0.5)) * BUCKET
			var c := RoadStore.cell_of(p)
			var grid := _grid(c)
			if grid.is_empty():
				continue
			var local := (p - RoadStore.cell_rect(c).position) / BUCKET
			out.append_array(grid[int(local.y) * SIDE + int(local.x)] as PackedVector3Array)
	return out


## Height of the triangle plane at (x, z); NAN outside.
static func _on_triangle(a: Vector3, b: Vector3, c: Vector3, x: float, z: float) -> float:
	var det := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(det) < 1e-9:
		return NAN
	var u := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / det
	var v := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / det
	if u < -EDGE or v < -EDGE or u + v > 1.0 + EDGE:
		return NAN
	return u * a.y + v * b.y + (1.0 - u - v) * c.y


func _grid(c: Vector2i) -> Array:
	if stamp() != _stamp:
		_stamp = stamp()
		_index.clear()
	if _index.has(c):
		return _index[c]
	var cells := _cells()
	if not cells.has(c):
		return []
	var grid: Array = []
	grid.resize(SIDE * SIDE)
	var lists: Array[Array] = []
	for i: int in SIDE * SIDE:
		lists.append([])
	var origin := RoadStore.cell_rect(c).position
	for label: String in LABELS:
		var surf := (cells[c] as Dictionary).get(label) as StreetMesher.Surface
		if surf != null:
			_sort_in(surf, origin, lists)
	for i: int in SIDE * SIDE:
		grid[i] = PackedVector3Array(lists[i])
	_index[c] = grid
	return grid


## Each triangle into all grids its bounding rectangle touches.
static func _sort_in(surf: StreetMesher.Surface, origin: Vector2, lists: Array[Array]) -> void:
	for t: int in range(0, surf.indices.size(), 3):
		var a := surf.verts[surf.indices[t]]
		var b := surf.verts[surf.indices[t + 1]]
		var c := surf.verts[surf.indices[t + 2]]
		var x0 := int((minf(a.x, minf(b.x, c.x)) - origin.x - 0.01) / BUCKET)
		var x1 := int((maxf(a.x, maxf(b.x, c.x)) - origin.x + 0.01) / BUCKET)
		var z0 := int((minf(a.z, minf(b.z, c.z)) - origin.y - 0.01) / BUCKET)
		var z1 := int((maxf(a.z, maxf(b.z, c.z)) - origin.y + 0.01) / BUCKET)
		for bz: int in range(maxi(z0, 0), mini(z1, SIDE - 1) + 1):
			for bx: int in range(maxi(x0, 0), mini(x1, SIDE - 1) + 1):
				lists[bz * SIDE + bx].append_array([a, b, c])


## The drawn cells; empty while the [RoadStore] is still decomposing.
func _cells() -> Dictionary:
	if _store != null:
		return _store.cells if _store.is_ready() else {}
	if not _split:
		_split = true
		for label: String in LABELS:
			var surf := _surface(label)
			if surf != null:
				_add_cells(label, surf)
	return _own


## Surface [param label] of the streets in one piece (not in build mode); null without one.
func _surface(label: String) -> StreetMesher.Surface:
	if _streets == null:
		return _loose.get(label) as StreetMesher.Surface
	var mi := _streets.get_node_or_null(label) as MeshInstance3D
	return null if mi == null or mi.mesh == null else RoadStore._surface_of(mi.mesh)


func _add_cells(label: String, surface: StreetMesher.Surface) -> void:
	var parts := SurfaceCells.split(surface, RoadStore.CELL)
	for c: Vector2i in parts:
		if not _own.has(c):
			_own[c] = {}
		(_own[c] as Dictionary)[label] = parts[c]
