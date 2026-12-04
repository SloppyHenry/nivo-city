class_name PlanBasis
extends RefCounted
## Straßenplan, Graph und Blöcke einer Karte. Zwischen [method begin] und
## [method finish] (ein Planungslauf, [method CityPlan.plan_fresh]) wird jede
## Karte nur einmal gelesen und zerlegt; außerhalb rechnet [method of] neu.
## Die Teile sind nur zum Lesen da.

static var _memo: Dictionary = {}
static var _active := false

var ground: GroundHeight
var plan: StreetPlanData
var graph: StreetGraph
var _blocks: Array[BlockFinder.Block] = []
var _has_blocks := false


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
