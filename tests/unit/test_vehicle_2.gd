extends "res://tests/test_case.gd"
## Tests rund um vehicle (zusammengelegt aus 2 Dateien).

# --- vehicle_models ------------------------------------------------
# Tests for the Blender car models (VehicleModels, Vehicle, PlayerCar).

## Surfaces per body mesh (plain + glow): draw calls per car.
const MAX_SURFACES: int = 2


## Every AI type has measurements, headlights, wheels and two-surface LODs.
func test_every_ai_type_has_length_and_headlights() -> void:
	for typ: StringName in VehicleModels.AI_TYPES:
		var m := VehicleModels.model(typ)
		assert_true(m != null, "model %s" % typ)
		assert_true(m.laenge_m > 2.5, "laenge_m %s" % typ)
		assert_true(m.scheinwerfer_m.size() >= 2, "scheinwerfer_m %s" % typ)
		assert_true(m.scheinwerfer_m[0].z > 0.0, "headlights at the front %s" % typ)
		assert_eq(m.rad_pos.size(), 4, "wheels %s" % typ)
		assert_true(m.wheel != null and m.wheel.get_surface_count() > 0, "wheel mesh %s" % typ)
		assert_true(m.body_near.get_surface_count() <= MAX_SURFACES, "near surfaces %s" % typ)
		assert_true(m.body_far.get_surface_count() <= MAX_SURFACES, "far surfaces %s" % typ)
		assert_true(m.bremslicht_m.z < 0.0, "brake light at the rear %s" % typ)


## The type choice is deterministic and uses several types.
func test_ai_type_is_deterministic() -> void:
	var seen := {}
	for n: int in 40:
		assert_eq(VehicleModels.ai_type_for(n), VehicleModels.ai_type_for(n))
		seen[VehicleModels.ai_type_for(n)] = true
	assert_true(seen.size() >= 4, "several types")


## An AI car gets both LODs with the paint as instance colour.
func test_vehicle_body_is_painted() -> void:
	var car := Vehicle.new()
	var driver := VehicleDriver.new()
	car.setup(driver, NeonPalette.NEON_CYAN, null, true, &"car_station_wagon")
	assert_eq(car.typ, &"car_station_wagon")
	var paint: Variant = car.body.get_instance_shader_parameter(&"lack_farbe")
	assert_eq(paint, VehicleParts.paint_of(NeonPalette.NEON_CYAN))
	assert_true(car.body_near != null)
	assert_almost_eq(car.half_length(), car.model.laenge_m * 0.5, 0.001)
	car.free()


## Wheels of a rolling car turn around their axle and stay in place.
func test_wheel_transform_rolls() -> void:
	var m := VehicleModels.model(&"car_city_compact")
	var a := VehicleWheels.wheel_transform(m, 0, 0.0)
	var b := VehicleWheels.wheel_transform(m, 0, 1.0)
	assert_eq(a.origin, b.origin)
	assert_true(not a.basis.is_equal_approx(b.basis))


## Only the front wheels (+z) follow the steering angle from the sim.
func test_front_wheels_steer() -> void:
	var m := VehicleModels.model(&"car_city_compact")
	var steered := 0
	for i: int in m.rad_pos.size():
		var a := VehicleWheels.wheel_transform(m, i, 0.0)
		var b := VehicleWheels.wheel_transform(m, i, 0.0, 0.4)
		var front := m.rad_pos[i].z > 0.0
		assert_eq(not a.basis.is_equal_approx(b.basis), front)
		steered += int(front)
	assert_eq(steered, 2)


## Player car: GLB scene, brake light only while braking, phone anchor per model.
func test_player_car_brake_light_and_anchor() -> void:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_PINK, lots, 100.0)
	assert_true(car.parts.scene != null, "GLB scene")
	for _i: int in 5:
		car.drive(0.1, 1.0, 0.0, false)
	assert_false(car.parts.brake_lights[0].visible, "no brake light while accelerating")
	car.drive(0.1, 0.0, 0.0, true)
	assert_true(car.parts.brake_lights[0].visible, "brake light while braking")
	assert_eq(car.get_meta(&"handy_anker"), car.model.handy_anker)
	PhoneProp.mount(car, {"modell": "smartphone", "farbe": "#223344"})
	assert_eq((car.get_node("Handy") as Node3D).position, car.model.handy_anker)
	car.free()


## Steering left turns the front wheels and the steering wheel.
func test_player_car_steers_wheels() -> void:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_PINK, lots, 100.0)
	for _i: int in 5:
		car.drive(0.1, 1.0, -1.0, false)
	assert_true(car.parts.steering.rotation.z > 0.0, "steering wheel turns left")
	var front := 0
	for w: Node3D in car.parts.wheels:
		if absf(w.rotation.y) > 0.01:
			front += 1
	assert_eq(front, 2, "two front wheels steer")
	car.free()


## The player model has its own speedometer needle, brake light and indicators.
func test_player_car_needle_and_indicators() -> void:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_PINK, lots, 100.0)
	var needle := GlbMeta.find_part(car.parts.scene, "_zeiger_tacho") as Node3D
	var left := GlbMeta.find_part(car.parts.scene, "_blinker_l") as Node3D
	var right := GlbMeta.find_part(car.parts.scene, "_blinker_r") as Node3D
	assert_true(needle != null and left != null and right != null, "needle and indicators")
	assert_true(GlbMeta.find_part(car.parts.scene, "_bremslicht") != null, "own brake light")
	var rest := needle.rotation.z
	for _i: int in 3:
		car.drive(0.1, 1.0, -1.0, false)
	assert_true(not is_equal_approx(needle.rotation.z, rest), "needle moves with speed")
	assert_true(left.visible, "left indicator blinks while steering left")
	assert_false(right.visible, "right indicator stays off")
	car.free()


## Vehicles for later phases load with wheels and two-surface LODs.
func test_later_types_load() -> void:
	for typ: StringName in VehicleTypes.LATER:
		var m := VehicleModels.model(typ)
		assert_true(m != null, "model %s" % typ)
		assert_true(m.rad_pos.size() >= 2, "wheels %s" % typ)
		assert_true(m.body_near.get_surface_count() <= MAX_SURFACES, "near surfaces %s" % typ)
		assert_true(m.body_far.get_surface_count() <= MAX_SURFACES, "far surfaces %s" % typ)


## Aircraft, boats and loads have a near and a far body and stay off the road.
func test_types_off_the_road_load() -> void:
	for typ: StringName in VehicleTypes.AIR + VehicleTypes.WATER + VehicleTypes.LOADS:
		var m := VehicleModels.model(typ)
		assert_true(m != null, "model %s" % typ)
		assert_true(m.body_far.get_surface_count() > 0, "far body %s" % typ)
		assert_true(is_finite(m.radius()), "radius %s" % typ)
		assert_true(m.body_near.get_surface_count() > 0, "body %s" % typ)
		assert_false(VehicleTypes.AI_TRAFFIC.has(typ), "not in traffic %s" % typ)


## The interior stays out of the traffic body and is drawn only near the camera in a car of
## its own; service cars keep the colours of their model.
func test_interior_and_factory_paint() -> void:
	var car := Node3D.new()
	var parts := PlayerCarModel.new()
	parts.build(car, NeonPalette.NEON_PINK, &"emg_police_patrol")
	var inside := 0
	for mi: MeshInstance3D in parts.scene.find_children("*", "MeshInstance3D", true, false):
		if BusModels.skipped(mi, parts.scene):
			inside += 1
			assert_true(mi.visibility_range_end > 0.0, "interior ends %s" % mi.name)
	assert_true(inside > 0, "has an interior")
	assert_false(VehicleModels.paintable(&"emg_police_patrol", parts.scene), "keeps its paint")
	assert_true(VehicleModels.model(&"stadtbus") != null, "former bus name still loads")
	car.free()


## Every part of every car for sale mounts with all its pieces, at the place it was made for,
## and leaves nothing behind.
func test_every_tuning_part_mounts() -> void:
	for entry: Array in TuningRules.cars():
		var typ := StringName(str(entry[0]))
		var teile: Dictionary = CarParts.fit_of(typ).get("teile", {})
		assert_true(teile.size() > 30, "parts for %s" % typ)
		var car := Node3D.new()
		var model := PlayerCarModel.new()
		model.build(car, NeonPalette.NEON_PINK, typ)
		var parts := CarParts.new()
		parts.setup(model)
		var before := model.scene.find_children("*", "", true, false).size()
		for id: String in teile:
			var fit: Dictionary = teile[id]
			var slot := str(fit["kategorie"])
			if slot == "felge":
				continue
			parts.apply({slot: id})
			var nodes: Array = parts._nodes.get(slot, [])
			var pieces := 1 + (fit.get("glieder", []) as Array).size()
			assert_eq(nodes.size(), pieces, "%s on %s" % [id, typ])
			for node: Node3D in nodes:
				var at := GlbFlattener._relative(node, model.scene).origin
				assert_true(at.length() < 0.002, "%s of %s sits right" % [node.name, typ])
			parts.apply({})
		var after := model.scene.find_children("*", "", true, false).size()
		assert_eq(after, before, "clean %s" % typ)
		car.free()


## On the player car rims replace the wheel meshes and the ducktail hides the factory
## spoiler (if the model has one); the factory build brings both back.
func test_player_car_rims_and_spoiler() -> void:
	var car := PlayerCar.new()
	var lots: Array[Rect2] = []
	car.setup(NeonPalette.NEON_PINK, lots, 100.0)
	var factory := car.parts.scene.find_child("Spoiler_Rear", true, false) as Node3D
	car.parts.show_plan({"felge": "nc_felge_turbofan", "spoiler": "nc_heck_ducktail"})
	for w: Node3D in car.parts.wheels:
		assert_true((w as MeshInstance3D).mesh == null, "rim instead of wheel %s" % w.name)
		assert_eq(w.get_child_count(), 1, "rim under %s" % w.name)
	if factory != null:
		assert_false(factory.visible, "factory spoiler hidden")
	car.parts.show_plan({})
	for w: Node3D in car.parts.wheels:
		assert_true((w as MeshInstance3D).mesh != null, "wheel back %s" % w.name)
	if factory != null:
		assert_true(factory.visible, "factory spoiler back")
	car.free()


# --- vehicle_parts -------------------------------------------------
# Tests for VehicleParts (neon car made of voxels).


## The car in a body color of the palette.
func _car(body_color: Color) -> VoxelModel:
	return VehicleParts.build(body_color)


## The grid has the expected size and the car is filled.
func test_size() -> void:
	var model: VoxelModel = _car(NeonPalette.NEON_PINK)
	assert_eq(model.size, VehicleParts.GRID)
	assert_true(model.count_solid() > 100, "Auto enthält genug Voxel.")


## Headlights and tail lights glow with HDR energy.
func test_headlights_and_taillights_emissive() -> void:
	var model: VoxelModel = _car(NeonPalette.NEON_PINK)
	var head: float = model.energy_of(model.get_voxel(Vector3i(1, 3, 19)))
	assert_almost_eq(head, VehicleParts.HEADLIGHT_ENERGY, 0.001, "Scheinwerfer-Energie.")
	var tail: float = model.energy_of(model.get_voxel(Vector3i(1, 3, 0)))
	assert_almost_eq(tail, VehicleParts.TAILLIGHT_ENERGY, 0.001, "Rücklicht-Energie.")
	var color: Color = model.color_of(model.get_voxel(Vector3i(7, 3, 19)))
	assert_eq(color, NeonPalette.HEADLIGHT, "Scheinwerferfarbe.")


## Wheels are roof color, the body is the darkened neon color.
func test_wheels_and_body() -> void:
	var body_color: Color = NeonPalette.NEON_CYAN
	var model: VoxelModel = _car(body_color)
	var wheel_color: Color = model.color_of(model.get_voxel(Vector3i(0, 0, 3)))
	assert_true(model.is_solid(Vector3i(0, 0, 3)), "Radvoxel ist solide.")
	assert_eq(wheel_color, NeonPalette.ROOF, "Radfarbe.")
	var paint: Color = body_color.darkened(VehicleParts.BODY_DARKEN)
	var body: Color = model.color_of(model.get_voxel(Vector3i(4, 2, 10)))
	assert_eq(body, paint, "Karosseriefarbe ist abgedunkelt.")


## Side, front and rear windows are dark; the roof stays body.
func test_windows_dark() -> void:
	var body_color: Color = NeonPalette.NEON_CYAN
	var model: VoxelModel = _car(body_color)
	var paint: Color = body_color.darkened(VehicleParts.BODY_DARKEN)
	var side: Color = model.color_of(model.get_voxel(Vector3i(1, 4, 8)))
	assert_eq(side, NeonPalette.WINDOW_DARK, "Seitenfenster dunkel.")
	var rear: Color = model.color_of(model.get_voxel(Vector3i(4, 4, 5)))
	assert_eq(rear, NeonPalette.WINDOW_DARK, "Heckscheibe dunkel.")
	var roof: Color = model.color_of(model.get_voxel(Vector3i(4, 6, 8)))
	assert_eq(roof, paint, "Dach in Karosseriefarbe.")


## Die Unterbodenleiste leuchtet.
func test_underglow_emissive() -> void:
	var model: VoxelModel = _car(NeonPalette.NEON_GREEN)
	var energy: float = model.energy_of(model.get_voxel(Vector3i(4, 1, 10)))
	assert_true(energy > 0.0, "Unterboden voxel hat HDR-Energie.")


## The mesh has matte surfaces and at least one glowing surface.
func test_mesh_builds() -> void:
	var mesh: ArrayMesh = VoxelMeshBuilder.build(_car(NeonPalette.NEON_VIOLET))
	assert_true(mesh.get_surface_count() >= 2, "Mesh hat zu wenige Flächen.")


## The same seed gives the same color; the color comes from the palette.
func test_random_color_deterministic() -> void:
	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 2026
	var rng_b: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_b.seed = 2026
	var color: Color = VehicleParts.random_color(rng_a)
	assert_eq(color, VehicleParts.random_color(rng_b), "Farbe ist seedgleich.")
	assert_true(NeonPalette.NEON_COLORS.has(color), "Farbe stammt aus NEON_COLORS.")

# Summary: seven tests check dimensions, lights, wheels, windows,
# underbody strip, mesh build and the random color choice.
