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


## A light spot that lies level is cut off in a straight line where the sidewalk rises.
func test_light_spots_stay_above_a_rising_street() -> void:
	var hill: Array[Vector3] = [Vector3(-40, -4, 0), Vector3(0, 0, 0), Vector3(40, 1, 30)]
	var slope: Array[Vector3] = [Vector3(0, 0, 0), Vector3(30, 3, 40)]
	var reach := StreetLamps.GROUND_RADIUS
	for line: Array[Vector3] in [hill, slope]:
		var arc := StreetMesher.path_length(line) * 0.5
		var foot: Vector3 = StreetMesher.point_at(line, arc)[0]
		var spot := StreetLamps.spot_at(foot, LampLayout.lie_of(line, arc, reach))
		var into := spot.affine_inverse()
		for k: int in 21:
			var on: Vector3 = StreetMesher.point_at(line, arc + reach * (k / 10.0 - 1.0))[0]
			assert_true((into * on).y < -0.15, "street %.2f m above the spot" % (into * on).y)
	assert_eq(LampLayout.lie_of([Vector3.ZERO, Vector3(50, 0, 0)], 20.0, reach), Vector3.ZERO)
