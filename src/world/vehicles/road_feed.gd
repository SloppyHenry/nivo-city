class_name RoadFeed
extends RefCounted
## Hands the road surface of the [RoadStore] to the Rust traffic: all cells once, spread over
## frames, then the tiles rebuilt since ([member RoadStore.tile_stamps]). Until the first pass is
## through, Rust poses no cars and [method Vehicle.apply_pose] does it.

## Cells handed over per frame.
const CELLS_PER_FRAME := 150

var _seen := -1
var _open: Array[Vector2i] = []
var _done := false


## One frame: hands what changed in [param store] to the traffic [param sim].
func update(sim: RefCounted, store: RoadStore) -> void:
	if not store.is_ready():
		return
	if _seen != store.stamp:
		_collect(sim, store)
	for _i: int in mini(CELLS_PER_FRAME, _open.size()):
		_hand_over(sim, store, _open.pop_back())
	if not _done and _open.is_empty():
		_done = true
		sim.call(&"finish_road")


## Queues the cells of all tiles rebuilt since the last call.
func _collect(sim: RefCounted, store: RoadStore) -> void:
	if _seen < 0:
		sim.call(&"open_road", StreetMesher.Y_OFFSET)
	for t: Vector2i in store.tile_stamps:
		if int(store.tile_stamps[t]) <= _seen:
			continue
		for k: int in RoadStore.PER_TILE * RoadStore.PER_TILE:
			var at := Vector2i(k % RoadStore.PER_TILE, k / RoadStore.PER_TILE)
			_open.append(t * RoadStore.PER_TILE + at)
	_seen = store.stamp


func _hand_over(sim: RefCounted, store: RoadStore, c: Vector2i) -> void:
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var bucket: Dictionary = store.cells.get(c, {})
	for label: String in RoadHeight.LABELS:
		var surf := bucket.get(label) as StreetMesher.Surface
		if surf == null:
			continue
		var base := verts.size()
		verts.append_array(surf.verts)
		for i: int in surf.indices:
			indices.append(base + i)
	sim.call(&"set_road_cell", c, RoadStore.CELL, verts, indices)
