class_name RoadPlanJob
extends RefCounted
## Street plan of the edited map with its heights and construction kinds. On a big map that
## takes longer than a frame may, so it is worked out in the background, on copies of what the
## editor may change meanwhile.

const LABEL := "Strassenplan"

var _map := MapData.new()
var _ground: GroundHeight
var _follow: TerrainFollow
## The terrain itself; the plan refers to it again once it is done.
var _field: HeightField
var _plan: StreetPlanData
var _task := -1


## The plan of [param map] right away.
static func make(map: MapData, ground: GroundHeight, follow: TerrainFollow) -> StreetPlanData:
	var plan := MapPlan.to_plan(map, ground)
	if follow != null:
		follow.apply(plan)
	return plan


## Starts working out the plan of [param map] as it is now.
static func start(map: MapData, ground: GroundHeight, follow: TerrainFollow) -> RoadPlanJob:
	var out := RoadPlanJob.new()
	out._copy(map)
	out._ground = ground
	out._follow = follow
	if follow != null and follow.field != null:
		var still := HeightField.new()
		still.copy_from(follow.field)
		out._field = follow.field
		out._follow = TerrainFollow.new()
		out._follow.field = still
		out._follow.active = follow.active
		if ground == follow.field:
			out._ground = still
	out._task = WorkerThreadPool.add_task(out._work, true, LABEL)
	return out


func is_done() -> bool:
	return WorkerThreadPool.is_task_completed(_task)


## The finished plan (waits for it). Call once.
func take() -> StreetPlanData:
	WorkerThreadPool.wait_for_task_completion(_task)
	var idx := _plan.kind_index
	if idx != null and idx.field != null:
		idx.field = _field
	return _plan


## The plan is not wanted any more: true once the work has ended ([param wait]: waits for it).
func forget(wait: bool) -> bool:
	if not wait and not is_done():
		return false
	WorkerThreadPool.wait_for_task_completion(_task)
	return true


## Everything [method MapPlan.to_plan] reads.
func _copy(map: MapData) -> void:
	_map.half_extent = map.half_extent
	_map.max_grade = map.max_grade.duplicate()
	_map.nodes = map.nodes.duplicate(true)
	_map.segments = map.segments.duplicate(true)
	_map.plazas = map.plazas.duplicate(true)
	_map.areas = map.areas.duplicate(true)
	_map.gates = map.gates.duplicate(true)
	_map.cul_de_sacs = map.cul_de_sacs.duplicate(true)
	_map.stops = map.stops.duplicate(true)
	_map.canal = map.canal.duplicate()


func _work() -> void:
	_plan = make(_map, _ground, _follow)
