class_name RoadStore
extends Node3D
## Straßen-Meshes des Bau-Modus, gespeichert je 32-m-Zelle und angezeigt je 128-m-Kachel
## (ein Mesh je Kachel und Material). Austauschen eines Fensters ersetzt nur dessen
## Zellen; die Kachel-Meshes der berührten Kacheln werden neu zusammengesetzt.
## Quelle am Anfang: die fertigen Meshes des [StreetBuilder] ([method adopt]).

const CELL := 32.0
## Zellen je Kachelkante.
const PER_TILE := 4
## Beschriftung der Kinder des [StreetBuilder], die keine Straßenflächen sind.
const SKIP: Array[String] = ["Gelaende"]

## Zelle (Vector2i) → {Beschriftung → [StreetMesher.Surface]}.
var cells := {}
## Beschriftung → Material (vom [StreetBuilder] übernommen).
var materials := {}
## Kachel (Vector2i) → {Beschriftung → MeshInstance3D}.
var _nodes := {}
var _task := -1
var _pending: Array = []
## Meshes des [StreetBuilder]; sie verschwinden erst, wenn die Zellen angezeigt werden.
var _originals: Array[MeshInstance3D] = []
var _ready_flag := false

## Wie viele Dreiecke zuletzt neu zusammengesetzt wurden (Messung).
var last_flush_tris := 0
## Zählt die Neuaufbauten (siehe [RoadHeight]).
var stamp := 0


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func is_ready() -> bool:
	return _ready_flag


## Zelle zu einem Weltpunkt (xz).
static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


## Rechteck der Zelle [c].
static func cell_rect(c: Vector2i) -> Rect2:
	return Rect2(Vector2(c) * CELL, Vector2(CELL, CELL))


## Kachel der Zelle [c].
static func tile_of_cell(c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / PER_TILE), floori(float(c.y) / PER_TILE))


## Übernimmt die Meshes des [StreetBuilder] und blendet sie aus; die Zerlegung in Zellen
## läuft im Hintergrund, danach ist [method is_ready] wahr (Aufruf von [method poll]).
func adopt(streets: StreetBuilder) -> void:
	var surfs := {}
	for child: Node in streets.get_children():
		var mi := child as MeshInstance3D
		if mi == null or SKIP.has(String(mi.name)) or mi.mesh == null:
			continue
		var label := String(mi.name)
		materials[label] = mi.material_override
		surfs[label] = _surface_of(mi.mesh)
		_originals.append(mi)
	_pending = [surfs]
	_task = WorkerThreadPool.add_task(_split_all.bind(surfs))


## Muss regelmäßig laufen: schließt die Zerlegung ab und baut alle Kachel-Meshes.
func poll() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_pending = []
	var tiles := {}
	for c: Vector2i in cells:
		tiles[tile_of_cell(c)] = true
	flush(tiles.keys())
	for mi: MeshInstance3D in _originals:
		mi.visible = false
	_originals.clear()
	_ready_flag = true


func _split_all(surfs: Dictionary) -> void:
	for label: String in surfs:
		var parts := SurfaceCells.split(surfs[label], CELL)
		for c: Vector2i in parts:
			if not cells.has(c):
				cells[c] = {}
			(cells[c] as Dictionary)[label] = parts[c]


static func _surface_of(mesh: Mesh) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	if mesh.get_surface_count() == 0:
		return out
	var arr := mesh.surface_get_arrays(0)
	out.verts = arr[Mesh.ARRAY_VERTEX]
	out.uvs = arr[Mesh.ARRAY_TEX_UV]
	out.indices = arr[Mesh.ARRAY_INDEX]
	out.tris = out.indices.size() / 3
	return out


## Ersetzt den Inhalt der Zellen von [rect] (an Zellen ausgerichtet) durch [surfaces]
## (Beschriftung → Fläche, schon auf [rect] zugeschnitten). Liefert die berührten Kacheln.
func replace_rect(rect: Rect2, surfaces: Dictionary) -> Array:
	var lo := cell_of(rect.position)
	var hi := cell_of(rect.end - Vector2(0.01, 0.01))
	var touched := {}
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			var c := Vector2i(cx, cz)
			if cells.erase(c):
				touched[tile_of_cell(c)] = true
	for label: String in surfaces:
		var parts := SurfaceCells.split(surfaces[label], CELL)
		for c: Vector2i in parts:
			var part: StreetMesher.Surface = parts[c]
			if part.tris == 0 or c.x < lo.x or c.x > hi.x or c.y < lo.y or c.y > hi.y:
				continue
			if not cells.has(c):
				cells[c] = {}
			(cells[c] as Dictionary)[label] = part
			touched[tile_of_cell(c)] = true
	return touched.keys()


## Schneidet die Flächen der Polygone [polys] (xz) aus allen Zellen darunter (Sofortbild
## beim Abriss); liefert die berührten Kacheln und baut ihre Meshes neu.
func erase_footprints(polys: Array) -> Array:
	var box := Rect2(polys[0][0], Vector2.ZERO)
	for poly: PackedVector2Array in polys:
		for v: Vector2 in poly:
			box = box.expand(v)
	var lo := cell_of(box.position)
	var hi := cell_of(box.end)
	var touched := {}
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			var c := Vector2i(cx, cz)
			if not cells.has(c):
				continue
			var bucket: Dictionary = cells[c]
			for label: String in bucket:
				bucket[label] = SurfaceCells.minus_polygons(bucket[label], polys, box)
			touched[tile_of_cell(c)] = true
	flush(touched.keys())
	return touched.keys()


## Fußabdruck einer Straße als Polygone (Breite samt Gehweg).
static func footprint(line: PackedVector2Array, cls_name: String) -> Array:
	var cls := int(StreetPlanData.CLASS_NAMES.get(cls_name, StreetGraph.Class.GRID))
	var half := StreetGraph.band_half(cls) + 0.3
	return Geometry2D.offset_polyline(line, half, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)


## Baut die Kachel-Meshes der Kacheln [tiles] neu zusammen.
func flush(tiles: Array) -> void:
	last_flush_tris = 0
	stamp += 1
	for t: Vector2i in tiles:
		var merged := _merge_tile(t)
		var have: Dictionary = _nodes.get(t, {})
		for label: String in have.keys():
			if not merged.has(label):
				(have[label] as MeshInstance3D).queue_free()
				have.erase(label)
		for label: String in merged:
			var surf: StreetMesher.Surface = merged[label]
			last_flush_tris += surf.tris
			if not have.has(label):
				have[label] = _new_node(t, label)
			(have[label] as MeshInstance3D).mesh = mesh_of(surf)
		_nodes[t] = have


func _merge_tile(t: Vector2i) -> Dictionary:
	var out := {}
	for cx: int in PER_TILE:
		for cz: int in PER_TILE:
			var c := Vector2i(t.x * PER_TILE + cx, t.y * PER_TILE + cz)
			if not cells.has(c):
				continue
			var bucket: Dictionary = cells[c]
			for label: String in bucket:
				if (bucket[label] as StreetMesher.Surface).tris == 0:
					continue
				if not out.has(label):
					out[label] = StreetMesher.Surface.new()
				SurfaceCells.append(out[label], bucket[label])
	return out


func _new_node(t: Vector2i, label: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "%s_%d_%d" % [label, t.x, t.y]
	mi.material_override = materials.get(label)
	add_child(mi)
	return mi


static func mesh_of(surf: StreetMesher.Surface) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = surf.verts
	arrays[Mesh.ARRAY_TEX_UV] = surf.uvs
	arrays[Mesh.ARRAY_INDEX] = surf.indices
	arrays[Mesh.ARRAY_NORMAL] = TerrainMesh.normals(surf.verts, surf.indices)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Alle Dreiecke je Beschriftung (Zählung für Tests und Messung).
func tri_counts() -> Dictionary:
	var out := {}
	for c: Vector2i in cells:
		for label: String in cells[c]:
			out[label] = int(out.get(label, 0)) + (cells[c][label] as StreetMesher.Surface).tris
	return out


## Fläche in m² je Kachel und Beschriftung: Kachel → {Beschriftung → m²}.
func tile_areas() -> Dictionary:
	var out := {}
	for c: Vector2i in cells:
		var t := tile_of_cell(c)
		if not out.has(t):
			out[t] = {}
		for label: String in cells[c]:
			var a := RoadSurfaces.area_of(cells[c][label])
			out[t][label] = float(out[t].get(label, 0.0)) + a
	return out
