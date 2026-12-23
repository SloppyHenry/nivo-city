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
func test_articulated_bus_has_rear_section() -> void:
	var m := VehicleModels.model(&"bus_articulated")
	assert_true(m.body_rear != null and m.body_rear.get_surface_count() > 0)
	assert_true(m.gelenk.z < 0.0, "joint behind the middle")
	assert_true(m.rear_len > 1.0, "rear axle behind the joint")
	assert_true(m.rad_hinten.has(true) and m.rad_hinten.has(false))
	assert_true(VehicleModels.model(&"bus_city_normal").body_rear == null)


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


## A articulated bus vehicle bends its rear section after a turn; rear wheels go with it.
func test_vehicle_rear_bends() -> void:
	var car := Vehicle.new()
	car.setup(VehicleDriver.new(), NeonPalette.NEON_CYAN, null, true, &"bus_articulated")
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


## The articulated bus tail light sits at the end of the bent rear section.
func test_tail_light_follows_rear_section() -> void:
	var car := Vehicle.new()
	car.setup(VehicleDriver.new(), NeonPalette.NEON_CYAN, null, true, &"bus_articulated")
	var half := car.half_length()
	var straight := car.tail_origin() - Vector3(0, 0, 1) * half
	car.bend = 0.4
	var h := car.tail_heading()
	var bent := car.tail_origin() - Vector3(h.x, 0.0, h.y) * half
	var joint := car.model.gelenk
	assert_almost_eq(straight.z, -half, 0.001, "straight: rear end")
	assert_almost_eq(bent.distance_to(joint), straight.distance_to(joint), 0.001, "same arm")
	assert_true(absf(bent.x) > 0.5, "bent end swings sideways")
	car.free()


## A bus is covered by car-sized boxes along its whole length; a car by one.
func test_hit_boxes_cover_the_bus() -> void:
	var bus := Vehicle.new()
	bus.setup(VehicleDriver.new(), NeonPalette.NEON_CYAN, null, true, &"bus_city_normal")
	var boxes := bus.hit_boxes()
	assert_eq(boxes.size(), 3)
	var player := Vector3(0.0, -5.5, 0.0)
	var hit := false
	for b: Vector3 in boxes:
		hit = hit or CarBoxHit.overlaps(player, b)
	assert_true(hit, "player car at the bus rear is pushed out")
	var car := Vehicle.new()
	car.setup(VehicleDriver.new(), NeonPalette.NEON_CYAN, null, true, &"car_station_wagon")
	assert_eq(car.hit_boxes().size(), ceili(car.model.laenge_m / (2.0 * CarBoxHit.HALF.y)))
	bus.free()
	car.free()


## A figure walking into a box is pushed out to its side, never through it.
func test_figure_bounces_off_a_box() -> void:
	var box := Vector3(0.0, 0.0, 0.0)
	var out := CarBoxHit.push_circle(Vector2(1.0, 0.0), 0.4, box)
	assert_almost_eq(1.0 + out.x, CarBoxHit.HALF.x + 0.4, 0.001, "side")
	var inside := CarBoxHit.push_circle(Vector2(0.2, 0.0), 0.4, box)
	assert_almost_eq(0.2 + inside.x, CarBoxHit.HALF.x + 0.4, 0.001, "from inside")
	assert_eq(CarBoxHit.push_circle(Vector2(3.0, 0.0), 0.4, box), Vector2.ZERO)
