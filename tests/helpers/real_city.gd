class_name TestRealCity
extends RefCounted
## Shared cache for tests with the real city: `plan_all`
## takes long and so runs only once per test run. What is checked is the
## generated plan without editor changes (`street_plan.overrides.json`),
## so hand-built work in progress doesn't turn the tests red.

static var _placements: Array[GlbPlacement] = []


static func placements() -> Array[GlbPlacement]:
	if _placements.is_empty():
		_placements = CityBuildings.plan_all(CityBuildings.PLAN, false, false)
	return _placements


static var _plan: StreetPlanData = null
static var _graph: StreetGraph = null


## Plan of city 1 (flat), loaded once per test run.
static func plan() -> StreetPlanData:
	if _plan == null:
		_plan = StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new(), false)
	return _plan


## Street graph of city 1, built once per test run.
static func graph() -> StreetGraph:
	if _graph == null:
		_graph = StreetGraph.build(plan())
	return _graph


static var _layout: TrafficLayout = null
static var _walks: GraphSidewalks = null
static var _lanes: LaneNet = null


## Traffic light layout of city 1.
static func layout() -> TrafficLayout:
	if _layout == null:
		_layout = GraphTrafficLayout.build(graph(), plan())
	return _layout


## Sidewalk graph with crossings of city 1.
static func walks() -> GraphSidewalks:
	if _walks == null:
		_walks = GraphSidewalks.build(graph(), layout())
	return _walks


## Lane network of city 1.
static func lanes() -> LaneNet:
	if _lanes == null:
		_lanes = LaneNet.build(graph(), plan(), layout(), walks().crossings)
	return _lanes


## New traffic light controller (not in the tree) with layout and fresh crossings.
static func controller() -> TrafficLightController:
	var c := TrafficLightController.new()
	c.timing = TrafficTiming.new()
	c.setup_layout(GraphTrafficLayout.build(graph(), plan()))
	var fresh: Array[Crosswalk] = []
	for cw: Crosswalk in walks().crosswalks:
		fresh.append(Crosswalk.new(cw.id, cw.area, cw.road_axis, cw.intersection))
	c.crosswalks = fresh
	return c
