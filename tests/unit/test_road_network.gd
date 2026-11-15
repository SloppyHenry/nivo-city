extends "res://tests/test_case.gd"
## Tests für RoadNetwork.

const SPACING := 44.0


## Hilfnetz mit [count] Straßen je Achse.
func _network(count: int) -> RoadNetwork:
	var cfg := CityConfig.new()
	cfg.grid_count = count
	return RoadNetwork.build(cfg)


## 3x3-Raster ergibt 9 Kreuzungen und ein mittiges Linienraster.
func test_grid_three_has_nine_intersections() -> void:
	var net: RoadNetwork = _network(3)
	assert_eq(net.intersections.size(), 9, "Neun Kreuzungen erwartet.")
	assert_almost_eq(net.road_lines_x[0], -SPACING, 0.0001, "Erste Linie bei -44.")
	assert_almost_eq(net.road_lines_x[1], 0.0, 0.0001, "Mittlere Linie bei 0.")
	assert_almost_eq(net.road_lines_x[2], SPACING, 0.0001, "Dritte Linie bei +44.")


## Sezehn Platten und sezehn Baugrundstücke; die erste Platte liegt am Rand.
func test_blocks_and_lots() -> void:
	var net: RoadNetwork = _network(3)
	assert_eq(net.sidewalk_slabs.size(), 16, "Sezehn Gehwegplatten erwartet.")
	assert_eq(net.building_lots.size(), 16, "Sezehn Baugrundstücke erwartet.")
	assert_almost_eq(net.sidewalk_slabs[0].position.x, -104.0, 0.0001, "Platte am Rand.")
	assert_almost_eq(net.sidewalk_slabs[0].size.x, 56.0, 0.0001, "Plattentiefe in x.")


## Anzahl der Markierungen und Überwege im 3x3-Raster.
func test_markings_counts() -> void:
	var net: RoadNetwork = _network(3)
	assert_eq(net.center_lines.size(), 48, "48 Mittellinien.")
	assert_eq(net.edge_lines.size(), 48, "48 Randlinien.")
	assert_eq(net.stop_lines.size(), 36, "36 Haltelinien.")
	assert_eq(net.crosswalks.size(), 36, "36 Überwege.")
	assert_eq(net.crosswalk_axes.size(), 36, "36 Achsen-Einträge.")
	assert_eq(net.zebra_stripes.size(), 288, "288 Zebrastreifen.")


## Die Mittellinien bleiben an der Kreuzung ausgespart.
func test_center_line_trimmed_at_intersection() -> void:
	var net: RoadNetwork = _network(1)
	assert_eq(net.center_lines.size(), 8, "Acht Mittellinien.")
	var box: Rect2 = RoadNetwork.rect_centered(Vector2.ZERO, Vector2(14.0, 14.0))
	for line: Rect2 in net.center_lines:
		assert_true(not line.intersects(box), "Mittellinie kreuzt die Kreuzungsfläche.")


## Haltelinie der ersten Zufahrt liegt rechts und vor der Kreuzung.
func test_stop_line_on_right_lane() -> void:
	var net: RoadNetwork = _network(1)
	var center: Vector2 = net.stop_lines[0].get_center()
	assert_almost_eq(center.x, -2.0, 0.0001, "Haltelinie in der rechten Spur.")
	assert_almost_eq(center.y, -7.0, 0.0001, "Haltelinie vor der Kreuzung.")


## Eine Kreuzung: vier Platten, vier Überwege, 32 Streifen.
func test_single_intersection_has_four_slabs() -> void:
	var net: RoadNetwork = _network(1)
	assert_eq(net.sidewalk_slabs.size(), 4, "Vier Platten.")
	assert_eq(net.crosswalks.size(), 4, "Vier Überwege.")
	assert_eq(net.zebra_stripes.size(), 32, "32 Streifen.")


## Raster und Hälfte einer großen Karte: am Rand liegt Land.
const LARGE_GRID := 17
const LARGE_HALF := 452.0
const SEED := 7
const EPSILON := 0.0001
## Überwege je Kreuzung (die Datenliste bleibt voll).
const CROSSWALKS_PER_INTERSECTION := 4
## Haltelinien je Siedlungs-Kreuzung.
const STOPS_PER_INTERSECTION := 4
## Streifen je Überweg einer Siedlungs-Kreuzung.
const STRIPES_PER_CROSSWALK := 8


## grodes Netz ohne Zonenkarte: dieselbe Karte wie [func]_zoned[/func].
func _plain_large() -> RoadNetwork:
	var cfg := CityConfig.new()
	cfg.grid_count = LARGE_GRID
	cfg.half_extent = LARGE_HALF
	return RoadNetwork.build(cfg)


## Straßennetz und Zonenkarte auf der großen Karte.
func _zoned() -> Array:
	var cfg := CityConfig.new()
	cfg.grid_count = LARGE_GRID
	cfg.half_extent = LARGE_HALF
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var map := ZonePlanner.plan(cfg, rng)
	return [RoadNetwork.build(cfg, map), map]


## Anzahl der Blockfacher in den Siedlungsgebieten.
func _settlement_cells(map: ZoneMap) -> int:
	var count := 0
	for zone: int in RoadNetwork.SIDEWALK_ZONES:
		count += map.cells_of_zone(zone).size()
	return count


## true, wenn ein Punkt in der Innenstadt liegt.
func _downtown(map: ZoneMap, point: Vector2) -> bool:
	return map.zone_at(point) == ZoneMap.Zone.DOWNTOWN


## Gehwegplatten entstehen nur in Siedlungsgebieten: die Zahl folgt der Karte.
func test_sidewalks_only_in_settlement() -> void:
	var pair := _zoned()
	var net := pair[0] as RoadNetwork
	var map := pair[1] as ZoneMap
	var expected := _settlement_cells(map)
	assert_true(expected > 0, "Die Karte hat Siedlungsgebiete.")
	assert_true(expected < net.building_lots.size(), "Die Karte hat Land am Rand.")
	assert_eq(net.sidewalk_slabs.size(), expected, "Platten nur in Siedlungsgebieten.")
	for slab: Rect2 in net.sidewalk_slabs:
		assert_true(net.settlement_at(slab.get_center()), "Platte liegt auf dem Land.")


## Ausserhalb der Innenstadt ist die Mittellinie gestrichelt: jeder Strich kurz.
func test_center_lines_dashed_outside_downtown() -> void:
	var pair := _zoned()
	var net := pair[0] as RoadNetwork
	var map := pair[1] as ZoneMap
	var dashes := 0
	for line: Rect2 in net.center_lines:
		var longest: float = maxf(line.size.x, line.size.y)
		var center: Vector2 = line.get_center()
		if _downtown(map, center):
			assert_true(longest > RoadNetwork.DASH_LENGTH, "Innenstadt-Linie bleibt lang.")
		else:
			dashes += 1
			assert_true(longest <= RoadNetwork.DASH_LENGTH + EPSILON, "Strich zu lang.")
	assert_true(dashes > 0, "Es gibt gestrichelte Landstraßen.")


## Landkreuzungen ohne Siedlungsgebiet bleiben ohne Haltelinien und Streifen.
func test_country_intersections_are_unmarked() -> void:
	var pair := _zoned()
	var net := pair[0] as RoadNetwork
	var marked := 0
	for i: int in net.intersections.size():
		if net.has_pedestrian_crossings(i):
			marked += 1
			assert_true(net.settlement_at(net.intersections[i]), "markierte Landkreuzung.")
		else:
			assert_true(not net.settlement_at(net.intersections[i]), "markierte Landkreuzung.")
	assert_true(marked > 0, "mindestens eine Siedlungs-Kreuzung.")
	assert_true(marked < net.intersections.size(), "mindestens eine Landkreuzung.")
	assert_eq(net.stop_lines.size(), marked * STOPS_PER_INTERSECTION, "Haltelinien.")
	assert_eq(net.crosswalks.size(), net.intersections.size() * CROSSWALKS_PER_INTERSECTION)
	assert_eq(
		net.zebra_stripes.size(),
		marked * STRIPES_PER_CROSSWALK * CROSSWALKS_PER_INTERSECTION,
		"Streifen nur in Siedlungsgebieten."
	)


## Die Überweg-Flächen bleiben vollzählig: Ampel- und Autos-Index bleibt gleich.
func test_crosswalk_data_stays_complete() -> void:
	var plain := _plain_large()
	var pair := _zoned()
	var net := pair[0] as RoadNetwork
	assert_eq(net.crosswalks.size(), plain.crosswalks.size(), "Überwege bleiben indexgleich.")
	assert_eq(net.crosswalk_axes.size(), plain.crosswalk_axes.size(), "Achsen bleiben voll.")
	assert_true(net.zebra_stripes.size() < plain.zebra_stripes.size(), "Streifen weniger.")
