class_name TestRealCity
extends RefCounted
## Gemeinsamer Zwischenspeicher für Tests mit der echten Stadt: `plan_all`
## dauert lange und läuft so nur einmal je Testlauf. Geprüft wird der
## generierte Plan ohne Editor-Änderungen (`street_plan.overrides.json`),
## damit handgebaute Zwischenstände die Tests nicht rot färben.

static var _placements: Array[GlbPlacement] = []


static func placements() -> Array[GlbPlacement]:
	if _placements.is_empty():
		_placements = CityBuildings.plan_all(CityBuildings.PLAN, false, false)
	return _placements


static var _plan: StreetPlanData = null
static var _graph: StreetGraph = null


## Plan der Stadt 1 (flach), einmal je Testlauf geladen.
static func plan() -> StreetPlanData:
	if _plan == null:
		_plan = StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new(), false)
	return _plan


## Straßengraph der Stadt 1, einmal je Testlauf gebaut.
static func graph() -> StreetGraph:
	if _graph == null:
		_graph = StreetGraph.build(plan())
	return _graph


static var _layout: TrafficLayout = null
static var _walks: GraphSidewalks = null
static var _lanes: LaneNet = null


## Ampel-Layout der Stadt 1.
static func layout() -> TrafficLayout:
	if _layout == null:
		_layout = GraphTrafficLayout.build(graph(), plan())
	return _layout


## Gehweg-Graph mit Überwegen der Stadt 1.
static func walks() -> GraphSidewalks:
	if _walks == null:
		_walks = GraphSidewalks.build(graph(), layout())
	return _walks


## Spurnetz der Stadt 1.
static func lanes() -> LaneNet:
	if _lanes == null:
		_lanes = LaneNet.build(graph(), plan(), layout(), walks().crossings)
	return _lanes


## Neuer Ampel-Controller (nicht im Baum) mit Layout und frischen Überwegen.
static func controller() -> TrafficLightController:
	var c := TrafficLightController.new()
	c.timing = TrafficTiming.new()
	c.setup_layout(GraphTrafficLayout.build(graph(), plan()))
	var fresh: Array[Crosswalk] = []
	for cw: Crosswalk in walks().crosswalks:
		fresh.append(Crosswalk.new(cw.id, cw.area, cw.road_axis, cw.intersection))
	c.crosswalks = fresh
	return c
