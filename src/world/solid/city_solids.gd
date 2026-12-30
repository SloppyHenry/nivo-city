class_name CitySolids
extends RefCounted
## Collects everything solid of a [CityLife] into one [SolidWorld], at the start and after
## changes in build mode, and hands the points people walk around to the crowd.


## Builds [member CityLife.solids] from the streets, [param placed] (buildings and kit) and
## the city's own lamps, lights and furniture.
static func build(
	life: CityLife, graph: StreetGraph, plan: StreetPlanData, placed: Array[GlbPlacement]
) -> void:
	life.solid_source = [graph, plan, placed]
	YardModels.use(placed)
	YardView.refresh(life)
	AirfieldView.refresh(life, placed)
	HarbourSights.refresh(life, placed)
	HarbourLights.refresh(life, placed)
	WorksLights.refresh(life, placed)
	SiteLights.refresh(life, placed)
	if life.solids == null:
		life.solids = SolidWorld.create()
	var out := life.solids
	if out == null:
		return
	out.clear()
	out.add_placed(placed)
	out.add_lamps(life.lamps.layout)
	out.add_lights(life.traffic_layout)
	out.add_furniture(life.furniture_plan)
	StreetSolids.add_all(out, graph, plan)
	var city: Node = life.get_parent().get_node_or_null("Buildings")  # [ServerCity] itself
	var fences: Variant = (city if city != null else life.get_parent()).get(&"fences")
	if fences is Array:
		out.add_fences(fences as Array[PackedVector2Array], GroundHeight.new())
	GroundOpenings.add_solids(out)
	PartyShip.raise(out, life.road.ground_at)
	HarbourModels.raise(out, placed)
	WorksStairs.raise(placed)
	HarbourSights.raise(out)
	Arena.raise(out, life.road.ground_at)
	if life.citizens != null and life.citizens.crowd != null:
		var points := out.points()
		points.append_array(GroundOpenings.points())
		life.citizens.crowd.call(&"set_props", points)
	ParkingDecks.raise(out, placed)  # last: people do not walk in there
	ParkingWorld.attach(life, placed)
	WorksGates.attach(life, placed)
	WorksMachines.attach(life, placed)


## Same streets with [param placed] (houses changed), or same houses with new streets.
static func refresh(
	life: CityLife, placed: Variant, graph: StreetGraph = null, plan: StreetPlanData = null
) -> void:
	var src := life.solid_source
	if src.is_empty():
		return
	build(
		life,
		graph if graph != null else src[0] as StreetGraph,
		plan if plan != null else src[1] as StreetPlanData,
		(placed if placed is Array else src[2]) as Array[GlbPlacement]
	)
