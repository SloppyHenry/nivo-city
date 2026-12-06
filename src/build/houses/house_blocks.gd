class_name HouseBlocks
extends RefCounted
## Building blocks of the current map ([BlockFinder]), recomputed in the background whenever the
## street network changed. Plus the painted districts ([member MapData.districts]).

var blocks: Array[BlockFinder.Block] = []

var _edits := -1
var _task := -1
var _result: Array[BlockFinder.Block] = []


## Starts the computation if the network ([param edits]) is newer than the current state.
func request(plan: StreetPlanData, edits: int) -> void:
	if edits == _edits:
		return
	_edits = edits
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = WorkerThreadPool.add_task(
		func() -> void:
			var ground := GroundHeight.new()
			_result = BlockFinder.find(StreetGraph.build(plan), plan, ground)
	)


## Takes over a finished result; true if the blocks are new. [param wait]: wait for it.
func poll(wait: bool = false) -> bool:
	if _task < 0:
		return false
	if not wait and not WorkerThreadPool.is_task_completed(_task):
		return false
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	blocks = _result
	return true


## Waits for a running run (before quitting or freeing).
func shutdown() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func is_ready() -> bool:
	return _task < 0 and not blocks.is_empty()


## The buildable block under [p] (excluding outer area and islands), otherwise null.
func block_at(p: Vector2) -> BlockFinder.Block:
	for b: BlockFinder.Block in blocks:
		if b.outer or not b.island.is_empty() or b.polygon.size() < 3:
			continue
		if Geometry2D.is_point_in_polygon(p, b.polygon):
			return b
	return null


## District of the block: painted one from [param districts], otherwise the plan's area.
static func quarter_of(b: BlockFinder.Block, districts: Array[Dictionary]) -> String:
	for d: Dictionary in districts:
		if Geometry2D.is_point_in_polygon(Vector2(float(d["x"]), float(d["z"])), b.polygon):
			return str(d["name"])
	return b.area_name
