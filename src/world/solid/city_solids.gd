class_name CitySolids
extends RefCounted
## Collects everything solid of a [CityLife] into one [SolidWorld], at the start and after
## changes in build mode, and hands the points people walk around to the crowd.


## Builds [member CityLife.solids] from the streets, [param placed] (buildings and kit) and
## the city's own lamps, lights and furniture.
static func build(
	life: CityLife, graph: StreetGraph, plan: StreetPlanData, placed: Array[GlbPlacement]
) -> void:
	var all := jobs(life, graph, plan, placed)
	for job: Callable in all[0] + all[1]:
		job.call()


## The same in small steps: [[those that fill a new world], [those that show it]]. The new world
## goes to [param filled] before the second part; until then the old one stays in use.
static func jobs(
	life: CityLife,
	graph: StreetGraph,
	plan: StreetPlanData,
	placed: Array[GlbPlacement],
	filled := Callable()
) -> Array[Array]:
	var out := SolidWorld.create()
	var fill: Array[Callable] = [
		func() -> void: life.solid_source = [graph, plan, placed],
		func() -> void: YardModels.use(placed),
		func() -> void: DoorSteps.use(placed),
		func() -> void: FootSnap.road = life.road,
	]
	var use: Array[Callable] = [
		func() -> void: YardView.refresh(life),
		func() -> void: AirfieldView.refresh(life, placed),
		func() -> void: HarbourSights.refresh(life, placed),
		func() -> void: HarbourLights.refresh(life, placed),
		func() -> void: WorksLights.refresh(life, placed),
		func() -> void: SiteLights.refresh(life, placed),
	]
	if out == null:
		return [fill, use]
	fill.append_array(_filling(life, out, placed))
	if filled.is_valid():
		fill.append(filled.bind(out))
	use.push_front(_take.bind(life, out))
	use.append(func() -> void: ParkingWorld.attach(life, placed))
	use.append(func() -> void: WorksGates.attach(life, placed))
	use.append(func() -> void: WorksMachines.attach(life, placed))
	use.append(func() -> void: Rides.attach(life, placed))
	return [fill, use]


## Steps that put everything solid into [param out]. The decks people walk on are cleared by
## the party ship and filled by the others of its step.
static func _filling(
	life: CityLife, out: SolidWorld, placed: Array[GlbPlacement]
) -> Array[Callable]:
	return [
		func() -> void: out.add_placed(placed),
		func() -> void:
			out.add_lamps(life.lamps.layout)
			out.add_lights(life.traffic_layout),
		func() -> void: out.add_furniture(life.furniture_plan),
		func() -> void:
			StreetSolids.add_all(out, life.solid_source[0], life.solid_source[1])
			_add_fences(life, out),
		func() -> void:
			GroundOpenings.add_solids(out)
			PartyShip.raise(out, life.road.ground_at)
			HarbourModels.raise(out, placed)
			WorksStairs.raise(placed)
			HarbourSights.raise(out)
			Arena.raise(out, life.road.ground_at),
		func() -> void: ParkingDecks.raise(out, placed),  # last: people do not walk in there
	]


static func _add_fences(life: CityLife, out: SolidWorld) -> void:
	var city: Node = life.get_parent().get_node_or_null("Buildings")  # [ServerCity] itself
	var fences: Variant = (city if city != null else life.get_parent()).get(&"fences")
	if fences is Array:
		out.add_fences(fences as Array[PackedVector2Array], GroundHeight.new())


static func _take(life: CityLife, fresh: SolidWorld) -> void:
	if life.solids == null:
		life.solids = fresh
	else:
		life.solids.take(fresh)
	if life.citizens != null and life.citizens.crowd != null:
		var points := life.solids.points()
		points.append_array(GroundOpenings.points())
		life.citizens.crowd.call(&"set_props", points)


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


## Bounding rectangles of what the buildings have on the ground (xz).
static func building_rects(buildings: Array[GlbPlacement]) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b: GlbPlacement in buildings:
		if b.footprint.size() < 3 or YardModels.has(YardModels.key_of(b)):
			continue
		for part: PackedVector2Array in b.outlines():
			out.append(GlbPlacement.bounds(part))
	return out
