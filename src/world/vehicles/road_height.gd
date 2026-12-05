class_name RoadHeight
extends RefCounted
## Höhe der gezeichneten Fahrbahn: liest dieselben Dreiecke, aus denen die sichtbaren Meshes
## entstehen ([RoadStore] im Bau-Modus, sonst die Flächen des [StreetBuilder]). Je 32-m-Zelle
## wird bei der ersten Abfrage ein 4-m-Raster der Dreiecke angelegt.

## Flächen, auf denen ein Auto stehen kann.
const LABELS: Array[String] = ["Asphalt", "Pflaster", "Gehweg", "Kantstein"]
## So weit darf die Fläche unter bzw. über der Bezugshöhe liegen (m): trennt Brücke und
## Straße darunter.
const BELOW := 2.5
const ABOVE := 1.2
const BUCKET := 4.0
const SIDE := int(RoadStore.CELL / BUCKET)
## Randtoleranz der Dreiecke (baryzentrisch).
const EDGE := 0.001

var _store: RoadStore = null
var _streets: StreetBuilder = null
## Gelände neben der Straße (Bau-Modus: das des Straßen-Editors).
var _editor: RoadEditor = null
## Zellen aus dem [StreetBuilder] (nur ohne [RoadStore]).
var _own := {}
var _split := false
## Zelle -> Array der Raster (je PackedVector3Array, drei Ecken je Dreieck).
var _index := {}
var _stamp := -1


## Quelle Bau-Modus: [param store] zeichnet die Straßen.
func use_store(store: RoadStore, editor: RoadEditor) -> void:
	_store = store
	_editor = editor
	_index.clear()


## Quelle ohne Bau-Modus: die Meshes des [param streets].
func use_streets(streets: StreetBuilder) -> void:
	_streets = streets
	_own = {}
	_split = false
	_index.clear()


## Feste Quelle: Beschriftung -> [StreetMesher.Surface] (ohne Szene, Tests).
func use_surfaces(surfaces: Dictionary) -> void:
	_store = null
	_split = true
	_own = {}
	_index.clear()
	for label: String in surfaces:
		_add_cells(label, surfaces[label])


## Zählt Änderungen der Fahrbahn (Autos stellen sich dann neu auf).
func stamp() -> int:
	return 0 if _store == null else _store.stamp


## Alle befahrbaren Flächen in einem Stück ([code][Ecken, Indizes][/code]) für den
## Rust-Verkehr; leer im Bau-Modus (die Fahrbahn ändert sich) und ohne Straßen.
func merged_surfaces() -> Array:
	if _store != null or _streets == null:
		return []
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for label: String in LABELS:
		var mi := _streets.get_node_or_null(label) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var surf := RoadStore._surface_of(mi.mesh)
		var base := verts.size()
		verts.append_array(surf.verts)
		for i: int in surf.indices:
			indices.append(base + i)
	return [] if indices.is_empty() else [verts, indices]


## Gelände neben der Fahrbahn.
func ground_at(x: float, z: float) -> float:
	if _editor != null:
		return _editor.ground.height_at(x, z)
	return 0.0 if _streets == null else _streets.ground.height_at(x, z)


## Oberste Fahrfläche an (x, z) nahe [param near]; NAN ohne Fläche. [param near] = INF:
## die oberste Fläche überhaupt.
func height_at(x: float, z: float, near: float = INF) -> float:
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


## Höhe der Dreiecksebene an (x, z); NAN außerhalb.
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


## Jedes Dreieck in alle Raster, die sein Hüllrechteck berührt.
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


## Die gezeichneten Zellen; leer, solange der [RoadStore] noch zerlegt.
func _cells() -> Dictionary:
	if _store != null:
		return _store.cells if _store.is_ready() else {}
	if not _split and _streets != null:
		_split = true
		_split_streets()
	return _own


func _split_streets() -> void:
	for label: String in LABELS:
		var mi := _streets.get_node_or_null(label) as MeshInstance3D
		if mi != null and mi.mesh != null:
			_add_cells(label, RoadStore._surface_of(mi.mesh))


func _add_cells(label: String, surface: StreetMesher.Surface) -> void:
	var parts := SurfaceCells.split(surface, RoadStore.CELL)
	for c: Vector2i in parts:
		if not _own.has(c):
			_own[c] = {}
		(_own[c] as Dictionary)[label] = parts[c]
