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
