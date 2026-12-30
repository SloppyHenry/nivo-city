extends "res://tests/test_case.gd"
## Stations, entrances and cars of the subway as one sees them: names the right way round,
## entrances on the pavement, nothing of a station above the street, slim poles.

const Maps := preload("res://tools/dev/ubahn/metro_map.gd")


## Sloping ground.
class Slope:
	extends GroundHeight

	func height_at(x: float, _z: float) -> float:
		return x * 0.01


func after_each() -> void:
	MapSource.active_dir = ""
	MapSource.reset()
	MetroLayout.forget()
	GroundOpenings.use(null)


func _station(at: int) -> MetroStation:
	var l := MetroLayout.of(Maps.make())
	return MetroStation.create(l.halls[at], l, NeonPalette.NEON_CYAN)


func test_names_face_the_tracks_on_both_platforms() -> void:
	var station := _station(1)
	var names := 0
	for label: Label3D in station.inside.find_children("*", "Label3D", false, false):
		if label.text != station.hall.name.to_upper():
			continue
		names += 1
		assert_true(label.basis.z.x * label.position.x < 0.0, "mirrored at %s" % label.position)
	assert_eq(names, roundi(station.hall.length / MetroKit.MODULE) * 2)
	station.free()


func test_station_stays_below_a_sloping_street() -> void:
	for kind: String in ["kopf", "mittel"]:
		for wall: String in ["beton", "fliesen", "glas"]:
			var box := MetroKit.module(kind, wall, NeonPalette.NEON_CYAN).get_aabb()
			assert_true(box.end.y <= MetroKit.TOP + 0.001, "%s %s: %.2f" % [kind, wall, box.end.y])
			assert_true(box.end.y > 5.0, "still a ceiling")


func test_entrances_lie_on_the_ground() -> void:
	var station := _station(0)
	var mouths := station.mouths.find_children("*", "MetroMouth", false, false)
	assert_true(mouths.size() > 0)
	var before: Array[float] = []
	for m: MetroMouth in mouths:
		before.append((station.transform * m.transform).origin.y)
	var road := RoadHeight.new()
	road.use_surfaces({}, Slope.new())
	for i: int in 2:  # settling twice must not add up
		station.settle(road)
	for i: int in mouths.size():
		var xf := station.transform * (mouths[i] as MetroMouth).transform
		assert_almost_eq(before[i], 0.0, 0.001)
		var front := xf * Vector3(0.0, 0.0, -MetroLayout.OPENING.y * 0.5 - 1.0)
		assert_almost_eq(xf.origin.y, front.x * 0.01, 0.001)
	station.free()


func test_one_walks_upright_below_the_roof() -> void:
	var box := MetroKit.outdoor(MetroMouth.MODEL, NeonPalette.NEON_CYAN).get_aabb()
	assert_true(box.end.y > 3.0 and box.end.y < 4.5, "roof at %.2f" % box.end.y)
	assert_true(box.size.x <= MetroLayout.OPENING.x + 1.2, "%.2f m wide" % box.size.x)
	var mouth := MetroMouth.create(
		MetroLayout.Shaft.new(), NeonPalette.NEON_CYAN, ["U1 → Hafen"], "Ulmenhof", "U1"
	)
	for shape: CollisionShape3D in mouth.find_children("*", "CollisionShape3D", true, false):
		var size := (shape.shape as BoxShape3D).size
		var over_way := absf(shape.position.x) < 0.5 and shape.position.z < 0.0
		assert_true(not over_way or shape.position.y + size.y * 0.5 < 0.01, "way is blocked")
	mouth.free()


func test_no_pole_stands_in_the_way() -> void:
	for kind: String in MetroStock.KINDS:
		for file: String in [MetroTrain.END_CAR, MetroTrain.MIDDLE_CAR]:
			var middle := 0
			for at: Vector3 in MetroStock.mesh(kind, file, MetroStock.GRIPS).get_faces():
				middle += int(absf(at.x) < 0.2 and at.y < 2.0)
			assert_eq(middle, 0, "%s %s" % [kind, file])


func test_poles_do_not_stop_anyone() -> void:
	for file: String in [MetroTrain.END_CAR, MetroTrain.MIDDLE_CAR]:
		var grips := MetroStock.mesh(MetroStock.KINDS[0], file, MetroStock.GRIPS)
		assert_true(grips.get_surface_count() > 0, file)
		var chamber := MetroChamber.create(file, 0)
		for shape: CollisionShape3D in chamber.find_children("*", "CollisionShape3D", true, false):
			var solid := shape.shape as ConcavePolygonShape3D
			if solid == null:
				continue
			var pole := grips.get_faces()[0]
			assert_true(not pole in solid.get_faces(), "poles are solid in " + file)
		chamber.free()
