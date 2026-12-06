extends "res://tests/test_case.gd"
## Tests for TrafficLights.

## Energy of a lit or dark lamp, as set in TrafficLights.
const ON_ENERGY: float = 3.2
const OFF_ENERGY: float = 0.07
## Tick that turns junction 0 from green to yellow and triggers the change.
const YELLOW_TICK: float = 13.0
## Dimensions for the box test.
const TEST_DIR := Vector3(1, 0, 0)
const TEST_SIZE := Vector3(2, 3, 4)
## Junction of the first test.
const FIRST_INTERSECTION: int = 0
## Step larger than TrafficLights.NEAR_REFRESH, in seconds.
const NEAR_TICK: float = 0.6

var _controller: TrafficLightController
var _lights: TrafficLights


## Controller on the default network plus fully built signals.
func before_each() -> void:
	_controller = TestRealCity.controller()
	_lights = TrafficLights.new()
	_lights.build(_controller)


## Nodes are cleaned up; without a tree the controller isn't a process child.
func after_each() -> void:
	_lights.free()
	_controller.free()


## The first vehicle signal with NS axis at junction 0.
func _first_ns(layout: TrafficLayout) -> int:
	for k: int in layout.vehicle_count():
		if layout.vehicle_intersections[k] == FIRST_INTERSECTION:
			if layout.vehicle_axes[k] == TrafficPhaseModel.Axis.NS:
				return k
	return -1


## The basis of a box points +Z in the facing direction and scales the dimensions.
func test_box_faces_and_scales() -> void:
	var t := TrafficLights.box(Vector3.ZERO, TEST_DIR, TEST_SIZE)
	assert_true(t.basis.z.normalized().is_equal_approx(TEST_DIR), "+Z zeigt in facing")
	assert_almost_eq(t.basis.x.length(), TEST_SIZE.x, 0.0001, "Breite")
	assert_almost_eq(t.basis.y.length(), TEST_SIZE.y, 0.0001, "Höhe")
	assert_almost_eq(t.basis.z.length(), TEST_SIZE.z, 0.0001, "Tiefe")


## The GLB housings are there as quarter batches, one instance per signal.
func test_glb_housings_built() -> void:
	var layout := _controller.layout
	var vehicles := _lights.get_node("VehicleHousings") as QuarterBatchNode
	var peds := _lights.get_node("PedHousings") as QuarterBatchNode
	assert_true(vehicles != null and peds != null, "Gehäuse-Knoten da")
	assert_eq(_instance_count(vehicles), layout.vehicle_count(), "Fahrzeuggehäuse")
	assert_eq(_instance_count(peds), layout.ped_count(), "Fußgängergehäuse")
	assert_true(vehicles.get_child_count() > 0, "Viertel-Batches vorhanden")


## Number of all instances of a quarter batch.
func _instance_count(batch: QuarterBatchNode) -> int:
	var total := 0
	for child: Node in batch.get_children():
		total += (child as MultiMeshInstance3D).multimesh.instance_count
	return total


## The lamp position of vehicle signal k is placement × GLB offset (±1 cm).
func test_lamp_offsets_match_glb_parts() -> void:
	var layout := _controller.layout
	var k := _first_ns(layout)
	assert_true(k >= 0, "NS-Ampel an Kreuzung 0")
	var facing: Vector3 = -layout.vehicle_dirs[k]
	var placement := TrafficLightAssets.glb_placement(layout.vehicle_positions[k], facing)
	var offsets := TrafficLightAssets.lamp_offsets("vehicle")
	assert_eq(offsets.size(), TrafficLights.LAMPS_PER_VEHICLE, "drei Fahrzeuglampen")
	for j: int in offsets.size():
		var expected: Vector3 = placement * offsets[j]
		var got: Vector3 = _lights.lamp_position(k * TrafficLights.LAMPS_PER_VEHICLE + j)
		assert_almost_eq(got.x, expected.x, 0.01, "Lampen-x aus GLB-Teil (±1 cm)")
		assert_almost_eq(got.y, expected.y, 0.01, "Lampen-y aus GLB-Teil (±1 cm)")
		assert_almost_eq(got.z, expected.z, 0.01, "Lampen-z aus GLB-Teil (±1 cm)")


## The lamp MultiMesh of the fully built signal node.
func _lamp_mesh() -> MultiMesh:
	var inst := _lights.get_node("Lamps") as MultiMeshInstance3D
	assert_true(inst != null, "Lamps ist ein MultiMeshInstance3D")
	if inst == null:
		return MultiMesh.new()
	return inst.multimesh


## Lamp count: three per vehicle signal and two per pedestrian signal.
func test_lamp_count() -> void:
	var layout := _controller.layout
	var vehicles: int = layout.vehicle_count() * TrafficLights.LAMPS_PER_VEHICLE
	var peds: int = layout.ped_count() * TrafficLights.LAMPS_PER_PED
	assert_eq(_lamp_mesh().instance_count, vehicles + peds, "Lampenanzahl")


## At time 0 the NS axis of junction 0 is green; red is dark.
func test_initial_lamp_levels() -> void:
	var k := _first_ns(_controller.layout)
	assert_true(k >= 0, "Es gibt eine NS-Achsel an Kreuzung 0")
	var mm := _lamp_mesh()
	var green_index: int = k * TrafficLights.LAMPS_PER_VEHICLE + 2
	var red_index: int = k * TrafficLights.LAMPS_PER_VEHICLE
	assert_almost_eq(_lights.lamp_level(green_index), ON_ENERGY, 0.0001, "Grün an")
	assert_almost_eq(_lights.lamp_level(red_index), OFF_ENERGY, 0.0001, "Rot aus")


## After the change to yellow the yellow lamp lights, green and red are off.
func test_phase_change_updates() -> void:
	var k := _first_ns(_controller.layout)
	_controller.tick(YELLOW_TICK)
	var mm := _lamp_mesh()
	var yellow_index: int = k * TrafficLights.LAMPS_PER_VEHICLE + 1
	var green_index: int = k * TrafficLights.LAMPS_PER_VEHICLE + 2
	assert_almost_eq(_lights.lamp_level(yellow_index), ON_ENERGY, 0.0001, "Gelb an")
	assert_almost_eq(_lights.lamp_level(green_index), OFF_ENERGY, 0.0001, "Grün aus")


## Vehicle signal far outside the map, for the near list and the tests.
const FAR_LAMP := Vector3(0, 0, 900.0)


## Hand-made layout: two junctions, the second far from Vector3.ZERO.
func _fake_layout() -> TrafficLayout:
	var layout := TrafficLayout.new()
	layout.vehicle_positions = [Vector3.ZERO, FAR_LAMP]
	layout.vehicle_intersections = [0, 1]
	return layout


## The near list only contains junctions closer than [constant TrafficLights.NEAR_DISTANCE].
func test_near_intersections_only_near() -> void:
	var near := _fake_layout().near_intersections(Vector3.ZERO, TrafficLights.NEAR_DISTANCE)
	assert_true(near.has(0), "Kreuzung 0 ist nah")
	assert_true(not near.has(1), "Kreuzung 1 ist fern")
	assert_eq(near.size(), 1, "Nur Kreuzung 0 in der Liste")


## Without a camera the near list stays unchanged, even when catching up.
func test_process_without_camera() -> void:
	_lights._near[7] = true
	_lights._process(NEAR_TICK)
	assert_true(_lights._near.has(7), "Kreuzung 7 bleibt in der Liste")


## The vehicle signals of the last junction are far outside; their
## phase change stays undrawn, near junctions keep switching.
func test_far_intersection_not_updated() -> void:
	var layout := _controller.layout
	var origin := layout.vehicle_positions[_first_ns(layout)]
	var far_id := layout.intersection_count - 1
	var far_k := -1
	for k: int in layout.vehicle_count():
		if layout.vehicle_intersections[k] == far_id:
			layout.vehicle_positions[k] = origin + FAR_LAMP
			if far_k < 0:
				far_k = k
	var lights := TrafficLights.new()
	lights.build(_controller)
	lights._near = layout.near_intersections(origin, TrafficLights.NEAR_DISTANCE)
	assert_true(not lights._near.has(far_id), "Ferne Kreuzung fehlt in der Nahliste")
	var far_red := far_k * TrafficLights.LAMPS_PER_VEHICLE
	var before := lights.lamp_level(far_red)
	var before_signal := _controller.get_vehicle_signal(far_k)
	_controller.tick(YELLOW_TICK)
	assert_eq(lights.lamp_level(far_red), before, "Lampen der fernen Kreuzung bleiben stehen")
	assert_true(
		_controller.get_vehicle_signal(far_k) != before_signal,
		"Der Controller rechnet die ferne Kreuzung weiter"
	)
	var k := _first_ns(layout)
	assert_true(k >= 0, "Es gibt eine NS-Achsel an Kreuzung 0")
	assert_almost_eq(
		lights.lamp_level(k * TrafficLights.LAMPS_PER_VEHICLE + 1),
		ON_ENERGY,
		0.0001,
		"Nahe Kreuzung schaltet auf Gelb"
	)
	lights.free()
