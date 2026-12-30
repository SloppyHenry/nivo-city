extends "res://tests/test_case.gd"
## The pole of a lamp the player stands at is drawn, no matter where in its quarter it stands.

const SPACING := CityLife.BATCH_CELL
## Around the player (m) every pole shows its full model.
const CLOSE_M := 60.0


func test_poles_at_the_edge_of_a_quarter_are_drawn() -> void:
	var before := Settings.data.graphics.view_distance
	for stage: int in ViewRanges.NEAR_END.size():
		Settings.data.graphics.view_distance = stage as SettingsOptions.ViewDistance
		_check_poles()
	Settings.data.graphics.view_distance = before


func _check_poles() -> void:
	var quarter := SPACING * StreetLamps.POLE_CELL * QuarterBatchNode.CELLS
	var layout := LampLayout.new()
	var step := quarter / 8.0
	for x: int in range(-8, 8):
		for z: int in range(-8, 8):
			var at := Vector3((x + 0.05) * step, 0.0, (z + 0.05) * step)
			layout.add(at, Vector3.RIGHT, LampLayout.Kind.STANDARD)
	var lamps := StreetLamps.new()
	lamps.build_layout(layout, SPACING)
	var near := lamps.get_node("Poles/Poles0") as QuarterBatchNode
	assert_eq(near.get_child_count(), 4)
	near._process(QuarterBatchNode.REFRESH)
	for inst: MultiMeshInstance3D in near.get_children():
		var middle := inst.get_aabb().get_center()
		var full := inst.visibility_range_end - inst.visibility_range_end_margin
		for i: int in inst.multimesh.instance_count:
			var far := inst.multimesh.get_instance_transform(i).origin.distance_to(middle)
			assert_true(full >= far + CLOSE_M, "Mast %.0f m neben der Mitte voll zu sehen" % far)
	for stick: MultiMeshInstance3D in lamps.get_node("Poles/PoleSticks0").get_children():
		assert_eq(stick.visibility_range_begin, 0.0, "Stab ohne Lücke zwischen nah und fern")
	lamps.free()


## The drawn sidewalk rises and runs higher or lower than the foot of the pole: a light spot laid
## level at the pole is cut off or hidden there.
func test_light_spots_lie_on_the_drawn_sidewalk() -> void:
	for up: float in [-0.3, 0.0, 0.5]:
		var walk := StreetMesher.Surface.new()
		var at := func(x: float, z: float) -> Vector3: return Vector3(x, 3.0 + up + 0.1 * z, z)
		walk.add_quad(at.call(1, 1), at.call(20, 1), at.call(20, 30), at.call(1, 30))
		var road := RoadHeight.new()
		road.use_surfaces({"Gehweg": walk})
		var into := LampSpots.place(road, Vector3(10, 4.5, 15), Vector3.LEFT).affine_inverse()
		for way: float in [-6.0, 0.0, 6.0]:
			var y: float = (into * (at.call(8, 15 + way) as Vector3)).y
			assert_true(absf(y + LampSpots.CLEAR) < 0.01, "sidewalk %.2f m from the spot" % y)
		var beside := Vector3(90, 4.5, 15)
		assert_eq(LampSpots.place(road, beside, Vector3.LEFT), LampSpots.level(beside))
