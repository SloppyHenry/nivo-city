extends "res://tests/test_case.gd"
## Tests for the buses in AI traffic (BusModels, VehicleModels, Vehicle).

## Surfaces per body mesh (plain + glow): draw calls per bus part.
const MAX_SURFACES: int = 2
## Near body triangles (without wheels) per bus; more than a car, see the report.
const MAX_NEAR_TRIS: int = 12000


func _tris(mesh: ArrayMesh) -> int:
	var n := 0
	for s: int in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


## Every bus loads with length, headlights at the front, wheels and two-surface LODs.
func test_every_bus_loads() -> void:
	for typ: StringName in BusModels.TYPES:
		var m := VehicleModels.model(typ)
		assert_true(m != null, "model %s" % typ)
		assert_almost_eq(m.laenge_m, BusModels.length_of(typ), 0.01, "length %s" % typ)
		assert_true(m.scheinwerfer_m.size() >= 2, "headlights %s" % typ)
		assert_true(m.scheinwerfer_m[0].z > 0.0, "headlights at the front %s" % typ)
		assert_true(m.rad_pos.size() >= 4, "wheels %s" % typ)
		assert_true(m.body_near.get_surface_count() <= MAX_SURFACES, "near %s" % typ)
		assert_true(m.body_far.get_surface_count() <= MAX_SURFACES, "far %s" % typ)
		assert_true(_tris(m.body_near) <= MAX_NEAR_TRIS, "near triangles %s" % typ)


## Only the articulated bus has a rear section, with its wheels behind the joint.
func test_gelenkbus_has_rear_section() -> void:
	var m := VehicleModels.model(&"gelenkbus")
	assert_true(m.body_rear != null and m.body_rear.get_surface_count() > 0)
	assert_true(m.gelenk.z < 0.0, "joint behind the middle")
	assert_true(m.rear_len > 1.0, "rear axle behind the joint")
	assert_true(m.rad_hinten.has(true) and m.rad_hinten.has(false))
	assert_true(VehicleModels.model(&"stadtbus").body_rear == null)


## Buses are a small share of AI traffic, but they do appear.
func test_bus_share_is_small() -> void:
	var buses := 0
	for n: int in 2400:
		if BusModels.is_bus(VehicleModels.ai_type_for(n)):
			buses += 1
	assert_true(buses > 40 and buses < 200, "buses %d of 2400" % buses)


## The rear follows the front heading by the distance driven and bends at most 42°.
func test_rear_follows_and_is_limited() -> void:
	assert_almost_eq(BusModels.follow(0.0, 0.0, 1.0, 2.0), 0.0, 0.0001)
	var half := BusModels.follow(0.0, 0.4, 1.0, 2.0)
	assert_almost_eq(half, 0.2, 0.0001)
	assert_almost_eq(BusModels.follow(0.0, 0.4, 0.0, 2.0), 0.0, 0.0001, "no move, no follow")
	var sharp := BusModels.follow(0.0, 1.5, 0.0, 2.0)
	assert_almost_eq(1.5 - sharp, BusModels.BEND_MAX, 0.0001)


## A gelenkbus vehicle bends its rear section after a turn; rear wheels go with it.
func test_vehicle_rear_bends() -> void:
	var car := Vehicle.new()
	car.setup(VehicleDriver.new(), NeonPalette.NEON_CYAN, null, true, &"gelenkbus")
	assert_true(car.body_rear != null)
	car.follow_rear()
	car.rotation.y = 0.3
	car.follow_rear()
	assert_almost_eq(car.bend, -0.3, 0.0001, "standing still: rear keeps its heading")
	var m := car.model
	var rear := m.rad_hinten.find(true)
	var straight := VehicleWheels.wheel_transform(m, rear, 0.0)
	var bent := VehicleWheels.wheel_transform(m, rear, 0.0, 0.0, car.bend)
	assert_true(straight.origin.distance_to(bent.origin) > 0.1)
	car.free()
