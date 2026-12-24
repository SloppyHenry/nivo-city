extends "res://tests/test_case.gd"
## Nothing stands on the roadway: houses, plants and furniture on the shipped map and on a
## generated one, measured against the street surfaces as built ([StreetCover]).

## A works gate spans the drive into its yard and so stands over the sidewalk.
const GATE := "werkstor"

## The clinic beside the town hall reaches with one corner onto the 8 m sidewalk of the slanting
## main street: at most this much of it (m²) ...
const CLINIC := "bld_klinik"
const CLINIC_AREA := 12.0
## ... and at least this much (m) stays free in front of the corner.
const CLINIC_FREE := 4.0

## Folder of the map -> its city, built once.
static var _cities: Dictionary = {}


class City:
	var plan: CityPlan
	var cover: StreetCover
	var graph: StreetGraph
	var furniture: Array[StreetFurniturePlanner.FurnitureSpec] = []
	var map: MapData


static func _city(dir: String) -> City:
	if _cities.has(dir):
		return _cities[dir]
	var before := MapSource.active_dir
	MapSource.active_dir = dir
	MapSource.reset()
	var c := City.new()
	c.map = MapSource.map_for(CityBuildings.PLAN)
	var basis := PlanBasis.of(CityBuildings.PLAN)
	c.graph = basis.graph
	c.cover = basis.cover()
	c.plan = CityPlan.plan_fresh(CityBuildings.PLAN)
	var rng := RandomNumberGenerator.new()
	rng.seed = CityLife.SEED
	c.furniture = GraphFurniturePlanner.plan(c.graph, GraphLampLayout.build(c.graph).positions, rng)
	MapSource.active_dir = before
	MapSource.reset()
	_cities[dir] = c
	return c


func _both() -> Dictionary:
	if not ClassDB.class_exists(StreetCover.NATIVE):
		return {}
	var town := TestTownMap.save()
	assert_false(town.is_empty(), "Teststadt gespeichert: %s" % str(MapStore.last_errors))
	return {"Neontal": _city(""), "Teststadt": _city(town)}


func test_no_house_on_a_street() -> void:
	var cities := _both()
	for name: String in cities:
		var c: City = cities[name]
		assert_true(c.plan.placements.size() > 50, "%s: %d" % [name, c.plan.placements.size()])
		for p: GlbPlacement in c.plan.placements:
			if p.footprint.size() < 3:
				continue
			var y := p.transform.origin.y
			var at := "%s: %s %v" % [name, p.model, p.transform.origin]
			var road := c.cover.overlap(StreetCover.Layer.ROAD, p.footprint, y)
			assert_true(road <= StreetCover.TOUCH, at + " auf der Fahrbahn")
			if p.model != GATE:
				var walk := c.cover.overlap(StreetCover.Layer.WALK, p.footprint, y)
				var most := CLINIC_AREA if p.model == CLINIC else StreetCover.TOUCH
				assert_true(walk <= most, at + " auf dem Gehweg")


## In front of the clinic's corner the sidewalk stays wide, and people walk around it: the
## crowd knows no walls, so its lines keep [constant SidewalkHouses.GAP] m off every house.
func test_people_walk_around_the_corner_of_the_clinic() -> void:
	var c: City = _both().get("Neontal")
	if c == null:
		return
	for p: GlbPlacement in c.plan.placements:
		if p.model == CLINIC:
			for foot: Vector2 in p.footprint:
				var at := Vector3(foot.x, p.transform.origin.y, foot.y)
				assert_false(c.cover.on_road(at, CLINIC_FREE), "%v" % foot)
	var layout := GraphTrafficLayout.build(c.graph, PlanBasis.of(CityBuildings.PLAN).plan)
	var walks := GraphSidewalks.build(c.graph, layout)
	var none: Array[PackedVector2Array] = []
	var houses := FootprintGrid.from(none, c.plan.placements)
	var before := _tight_links(walks.graph, houses)
	assert_true(before > 0, "the corner reaches the walking line")
	SidewalkHouses.clear(walks, houses)
	assert_eq(_tight_links(walks.graph, houses), 0, "before: %d" % before)


## Links of wide sidewalks on which somebody stepping aside would touch a house.
func _tight_links(g: SidewalkGraph, houses: FootprintGrid) -> int:
	var out := 0
	for a: int in g.nodes.size():
		for b: int in g.neighbors[a]:
			if b < a or minf(g.room[a], g.room[b]) < SidewalkHouses.GAP:
				continue
			if g.crossing_between(a, b) >= 0:
				continue
			for i: int in 9:
				var q := g.nodes[a].lerp(g.nodes[b], i / 8.0)
				if houses.push_out(q, 1.2) != q:
					out += 1
					break
	return out


func test_no_plant_and_no_furniture_on_the_roadway() -> void:
	var cities := _both()
	for name: String in cities:
		var c: City = cities[name]
		for p: GlbPlacement in c.plan.kit:
			var at := "%s: %s %v" % [name, p.model, p.transform.origin]
			assert_false(c.cover.on_road(p.transform.origin, StreetCover.POST), at)
		assert_true(c.furniture.size() > 20, name + ": Möbel")
		for f: StreetFurniturePlanner.FurnitureSpec in c.furniture:
			var at := "%s: %s %v" % [name, f.prop, f.position]
			assert_false(c.cover.on_road(f.position, StreetCover.POST), at)


## Terraces belong to the lot, the pier and its gangway to the bank.
func test_no_terrace_and_no_pier_on_the_roadway() -> void:
	var c: City = _both().get("Neontal")
	if c == null:
		return
	var pubs := 0
	for p: GlbPlacement in c.plan.placements:
		if p.group == NightlifeModels.GROUP:
			pubs += 1
			_assert_clear(c, p.transform, NightlifeModels.lot(p.group + "/" + p.model), p.model)
	assert_true(pubs >= NightlifeModels.all().size(), "Kneipen und Clubs: %d" % pubs)
	var piers := PartyShip.piers()
	assert_eq(piers.size(), 1, "Partyschiff")
	for pier: Transform3D in piers:
		for r: Rect2 in [PartyShip.JETTY, PartyShip.PLATFORM, PartyShip.RAMP]:
			_assert_clear(c, pier, r, "Anleger")
		_assert_clear(c, PartyShip.ship_at(pier), PartyShip.MAIN[0], "Partyschiff")


## [param rect] in the space of [param xf] touches neither roadway nor sidewalk.
func _assert_clear(c: City, xf: Transform3D, rect: Rect2, what: String) -> void:
	var feet := PackedVector2Array()
	for k: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
		var at := rect.position + rect.size * k
		var w := xf * Vector3(at.x, 0.0, at.y)
		feet.append(Vector2(w.x, w.z))
	for layer: StreetCover.Layer in [StreetCover.Layer.ROAD, StreetCover.Layer.WALK]:
		var area := c.cover.overlap(layer, feet, 0.0)
		assert_true(area <= StreetCover.TOUCH, "%s: %.1f m² Straße" % [what, area])


## The turning circles of the shipped map lie clear of every other street.
func test_turning_circles_do_not_reach_into_other_streets() -> void:
	var c: City = _both().get("Neontal")
	if c == null:
		return
	var r := StreetRules.CUL_RADIUS
	for n: int in c.graph.cul_nodes:
		var at := c.graph.nodes[n]
		for e: StreetGraph.Edge in c.graph.edges:
			if e.a == n or e.b == n:
				continue
			for i: int in e.points.size() - 1:
				var q := Geometry3D.get_closest_point_to_segment(at, e.points[i], e.points[i + 1])
				var gap := q.distance_to(at) - r - StreetGraph.road_half(e.cls)
				assert_true(gap > 0.0, "Wendekreis %v ragt %.1f m in eine Straße" % [at, -gap])


func test_the_fries_stand_has_a_free_place() -> void:
	var c: City = _both().get("Neontal")
	if c == null:
		return
	var houses: Array[PackedVector2Array] = []
	for p: GlbPlacement in c.plan.placements:
		houses.append(p.footprint)
	var spot := FriesStand.spot(c.map, c.graph, houses)
	assert_false(spot.is_empty(), "Neontal hat eine Pommesbude")
	var xf := Transform2D(-float(spot["yaw"]), spot["pos"] as Vector2)
	var feet: PackedVector2Array = xf * ParkPlanner.rect_polygon(FriesStand.RECT)
	assert_false(c.cover.blocks(feet), "steht nicht auf der Straße")
	assert_false(FootprintGrid.from([], c.plan.placements).overlaps(feet), "nicht im Haus")
	var empty := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 3, "Leer")
	var none: Array[PackedVector2Array] = []
	assert_true(FriesStand.spot(empty, null, none).is_empty(), "leere Karte: keine Bude")
