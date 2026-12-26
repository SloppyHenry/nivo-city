class_name RoadStore
extends Node3D
## Build mode street meshes, stored per 32 m cell and displayed per 128 m tile
## (one mesh per tile and material). Swapping a window replaces only its
## cells; the tile meshes of the touched tiles are reassembled.
## Initial source: the finished meshes of the [StreetBuilder] ([method adopt]).

const CELL := 32.0
## Zellen je Kachelkante.
const PER_TILE := 4
## Labels of the [StreetBuilder] children that are not street surfaces.
const SKIP: Array[String] = ["Gelaende"]

## Cell (Vector2i) → {label → [StreetMesher.Surface]}.
var cells := {}
## Label → material (taken from the [StreetBuilder]).
var materials := {}
## Tile (Vector2i) → {label → MeshInstance3D}.
var _nodes := {}
var _task := -1
var _pending: Array = []
## Meshes of the [StreetBuilder]; they only disappear once the cells are displayed.
var _originals: Array[MeshInstance3D] = []
var _ready_flag := false

## How many triangles were last reassembled (measurement).
var last_flush_tris := 0
## Counts the rebuilds (see [RoadHeight]).
var stamp := 0
## Tile → [member stamp] of its last rebuild (see [RoadFeed]).
var tile_stamps := {}
## Tiles without meshes so far (see [method adopt]).
var _unshown := {}
var _shown_later := false


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func is_ready() -> bool:
	return _ready_flag


## Cell for a world point (xz).
static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


## Rectangle of cell [c].
static func cell_rect(c: Vector2i) -> Rect2:
	return Rect2(Vector2(c) * CELL, Vector2(CELL, CELL))


## Tile of cell [c].
static func tile_of_cell(c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / PER_TILE), floori(float(c.y) / PER_TILE))


## Takes over the meshes of the [StreetBuilder] and hides them; splitting into cells
## runs in the background, afterwards [method is_ready] is true (call [method poll]).
## [param later]: the terrain moves all streets right after loading, their tiles get meshes
## only with the first [method flush].
func adopt(streets: StreetBuilder, later := false) -> void:
	_shown_later = later
	var surfs := {}
	for child: Node in streets.get_children():
		var mi := child as MeshInstance3D
		if mi == null or SKIP.has(String(mi.name)) or mi.mesh == null:
			continue
		var label := String(mi.name)
		materials[label] = mi.material_override
		surfs[label] = _surface_of(mi.mesh)
		_originals.append(mi)
	RoadLooks.fill(materials)
	_pending = [surfs]
	_task = WorkerThreadPool.add_task(_split_all.bind(surfs))


## Must run regularly: finishes the split and builds all tile meshes.
func poll() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_pending = []
	var tiles := {}
	for c: Vector2i in cells:
		tiles[tile_of_cell(c)] = true
	if _shown_later:
		_unshown = tiles
	else:
		flush(tiles.keys())
	for mi: MeshInstance3D in _originals:
		mi.visible = false
		if mi.name != BoatDecks.RAIL_MARK:  # the boats read it later
			mi.mesh = null  # the cells hold the same surfaces, a big map saves 200 MB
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


## Replaces the contents of the cells of [rect] (aligned to cells) with [surfaces]
## (label → surface, already clipped to [rect]). Returns the touched tiles.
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


## Cuts the areas of polygons [polys] (xz) out of all cells below them (instant preview
## on demolition); returns the touched tiles and rebuilds their meshes.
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


## Footprint of a street as polygons (width including sidewalk).
static func footprint(line: PackedVector2Array, cls_name: String) -> Array:
	var cls := int(StreetPlanData.CLASS_NAMES.get(cls_name, StreetGraph.Class.GRID))
	var half := StreetGraph.band_half(cls) + 0.3
	return Geometry2D.offset_polyline(line, half, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)


## Reassembles the tile meshes of tiles [tiles].
func flush(tiles: Array) -> void:
	if not _unshown.is_empty():
		for t: Vector2i in tiles:
			_unshown[t] = true
		tiles = _unshown.keys()
		_unshown = {}
	last_flush_tris = 0
	stamp += 1
	for t: Vector2i in tiles:
		tile_stamps[t] = stamp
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
	mi.material_override = (
		materials[label] if materials.has(label) else TunnelLooks.material(label)
	)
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
	arrays = GroundOpenings.cut(arrays)
	if not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## All triangles per label (count for tests and measurement).
func tri_counts() -> Dictionary:
	var out := {}
	for c: Vector2i in cells:
		for label: String in cells[c]:
			out[label] = int(out.get(label, 0)) + (cells[c][label] as StreetMesher.Surface).tris
	return out


## Area in m² per tile and label: tile → {label → m²}.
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
