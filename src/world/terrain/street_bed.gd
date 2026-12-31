class_name StreetBed
extends RefCounted
## Keeps the drawn terrain below all street surfaces (Rust, [code]StreetBedNative[/code]).
## Between two points of its grid (4 m) a triangle of the terrain may rise above a street that
## dips there or runs at the foot of a slope: grass then lies on the roadway. The corners of
## every such triangle go down as far as needed.

const NATIVE := &"StreetBedNative"
## The terrain lies at least this far below a street (m); the far stages of the terrain
## ([constant TerrainStages.LIMITS]) may rise a little.
const CLEAR := 0.06
## A street further below the terrain than this runs in a tunnel (m).
const FAR := 1.2

## The streets as drawn; without them nothing is lowered.
var store: RoadStore = null

## Tile -> [heights as built with one more point on every side, corner, step].
var _raw := {}
## Tile -> how far its points were lowered.
var _drops := {}
var _stamp := 0
## Tiles whose streets changed, still to be compared.
var _queue := {}


## Points of tile [param t] ([param arrays] of [method TerrainTileMesher.build]), lowered below
## the streets.
func lower(f: HeightField, t: Vector2i, arrays: Array) -> PackedVector3Array:
	var verts: PackedVector3Array = arrays[0]
	if store == null or arrays.size() < 6 or not ClassDB.class_exists(NATIVE):
		return verts
	var step := verts[1].x - verts[0].x
	var corner := Vector2(verts[0].x - step, verts[0].z - step)
	_raw[t] = [arrays[5], corner, step, f.tile_rect(t)]
	_drops[t] = _drops_of(t)
	return shifted(verts, _drops[t])


## [param verts] lowered by [param drops], which have one more point on every side.
static func shifted(verts: PackedVector3Array, drops: PackedFloat32Array) -> PackedVector3Array:
	if drops.is_empty():
		return verts
	var side := roundi(sqrt(float(verts.size())))
	var out := verts.duplicate()
	for i: int in verts.size():
		out[i].y -= drops[(i / side + 1) * (side + 2) + i % side + 1]
	return out


func forget(t: Vector2i) -> void:
	_raw.erase(t)
	_drops.erase(t)
	_queue.erase(t)


func is_settled() -> bool:
	return store == null or (store.stamp == _stamp and _queue.is_empty())


## Compares the tiles below changed streets for about [param budget_ms]; returns those whose
## terrain no longer fits.
func outdated(budget_ms: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if is_settled():
		return out
	if store.stamp != _stamp:
		_queue_changed()
	var t0 := Time.get_ticks_usec()
	for t: Vector2i in _queue.keys():
		_queue.erase(t)
		if _drops_of(t) != _drops[t]:
			out.append(t)
		if float(Time.get_ticks_usec() - t0) / 1000.0 >= budget_ms:
			break
	return out


func _queue_changed() -> void:
	var changed: Array[Rect2] = []
	var edge := RoadStore.CELL * RoadStore.PER_TILE
	for t: Vector2i in store.tile_stamps:
		if int(store.tile_stamps[t]) > _stamp:
			changed.append(Rect2(Vector2(t) * edge, Vector2.ONE * edge))
	_stamp = store.stamp
	for t: Vector2i in _raw:
		var area := (_raw[t][3] as Rect2).grow(float(_raw[t][2]))
		if changed.any(func(r: Rect2) -> bool: return r.intersects(area)):
			_queue[t] = true


## Per point of tile [param t] how far it has to go down; empty without a street.
func _drops_of(t: Vector2i) -> PackedFloat32Array:
	var raw: Array = _raw[t]
	var meshes := surfaces((raw[3] as Rect2).grow(float(raw[2])))
	if (meshes[0] as Array).is_empty():
		return PackedFloat32Array()
	var sink := TerrainMesh.SINK
	return ClassDB.class_call_static(
		NATIVE, &"drops", raw[0], raw[1], raw[2], meshes[0], meshes[1], CLEAR - sink, FAR + sink
	)


## Street area in tile [param t] and the part of it below the terrain as drawn, in m², with the
## worst place (see [code]StreetBedNative.above[/code]); [param drawn] false: before lowering.
func above(t: Vector2i, least: float, drawn := true) -> PackedFloat64Array:
	if not _raw.has(t):
		return PackedFloat64Array()
	var raw: Array = _raw[t]
	var heights := (raw[0] as PackedFloat32Array).duplicate()
	var drops: PackedFloat32Array = _drops[t]
	if drawn and not drops.is_empty():
		for i: int in heights.size():
			heights[i] -= drops[i]
	var meshes := surfaces((raw[3] as Rect2).grow(float(raw[2])))
	var sink := TerrainMesh.SINK
	return ClassDB.class_call_static(
		NATIVE, &"above", heights, raw[1], raw[2], meshes[0], meshes[1], least + sink, FAR + sink
	)


func tiles() -> Array:
	return _raw.keys()


## Meshes of all street surfaces in the cells of [param area]: [corners, indices] per mesh.
func surfaces(area: Rect2) -> Array:
	var verts: Array[PackedVector3Array] = []
	var indices: Array[PackedInt32Array] = []
	var lo := RoadStore.cell_of(area.position)
	var hi := RoadStore.cell_of(area.end)
	for x: int in range(lo.x, hi.x + 1):
		for z: int in range(lo.y, hi.y + 1):
			var cell: Dictionary = store.cells.get(Vector2i(x, z), {})
			for label: String in RoadHeight.LABELS:
				if cell.has(label):
					verts.append((cell[label] as StreetMesher.Surface).verts)
					indices.append((cell[label] as StreetMesher.Surface).indices)
	return [verts, indices]
