class_name TestRealCity
extends RefCounted
## Gemeinsamer Zwischenspeicher für Tests mit der echten Stadt: `plan_all`
## dauert lange und läuft so nur einmal je Testlauf.

static var _placements: Array[GlbPlacement] = []


static func placements() -> Array[GlbPlacement]:
	if _placements.is_empty():
		_placements = CityBuildings.plan_all(CityBuildings.PLAN)
	return _placements


static var _plan: StreetPlanData = null
static var _graph: StreetGraph = null


## Plan der Stadt 1 (flach), einmal je Testlauf geladen.
static func plan() -> StreetPlanData:
	if _plan == null:
		_plan = StreetPlanData.load_file(StreetBuilder.PLAN, GroundHeight.new())
	return _plan


## Straßengraph der Stadt 1, einmal je Testlauf gebaut.
static func graph() -> StreetGraph:
	if _graph == null:
		_graph = StreetGraph.build(plan())
	return _graph
