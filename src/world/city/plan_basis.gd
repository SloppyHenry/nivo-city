class_name PlanBasis
extends RefCounted
## Street plan, graph and blocks of a map. Between [method begin] and
## [method finish] (one planning run, [method CityPlan.plan_fresh]) every
## map is read and split only once; outside of that [method of] recomputes.
## The parts are read-only.

static var _memo: Dictionary = {}
static var _active := false

var ground: GroundHeight
var plan: StreetPlanData
var graph: StreetGraph
var _blocks: Array[BlockFinder.Block] = []
var _has_blocks := false
var _cover: StreetCover = null


static func begin() -> void:
	_memo.clear()
	_active = true


static func finish() -> void:
	_memo.clear()
	_active = false


static func of(plan_path: String, with_overrides: bool = true) -> PlanBasis:
	var key := "%s|%s" % [plan_path, with_overrides]
	if _active and _memo.has(key):
		return _memo[key]
	MapSource.map_for(plan_path)  # its subway stairs, before anything is planned around them
	var b := PlanBasis.new()
	b.ground = GroundHeight.new()
	b.plan = StreetPlanData.load_file(plan_path, b.ground, with_overrides)
	b.graph = StreetGraph.build(b.plan)
	if _active:
		_memo[key] = b
	return b


func blocks() -> Array[BlockFinder.Block]:
	if not _has_blocks:
		_blocks = BlockFinder.find(graph, plan, ground)
		_has_blocks = true
	return _blocks


## The built street surfaces, for everything that must stay off them.
func cover() -> StreetCover:
	if _cover == null:
		_cover = StreetCover.build(graph, plan)
	return _cover
