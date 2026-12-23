extends "res://tests/test_case.gd"
## Typed driving (Rust CarDynamicsNative through CarPhysics), the driver's eye per model,
## looking around in the car and the made car sound.

const DT: float = 1.0 / 60.0


func _typed(typ: StringName) -> CarPhysics:
	var p := CarPhysics.new()
	p.use_type(typ, VehicleBuild.size(VehicleModels.model(typ)))
	return p


## Seconds of full throttle until [param speed] m/s.
func _time_to(p: CarPhysics, speed: float) -> float:
	var t := 0.0
	while p.speed < speed and t < 30.0:
		p.ground = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		p.step(DT, 1.0, 0.0, false)
		t += DT
	return t


func test_types_drive_differently() -> void:
	if not ClassDB.class_exists(CarPhysics.NATIVE):
		return
	var sport := _time_to(_typed(&"car_roadster"), 12.0)
	var van := _time_to(_typed(&"util_delivery_van"), 12.0)
	assert_true(van > sport * 1.3, "Transporter langsamer: %f gegen %f" % [van, sport])


func test_braking_dives_the_body() -> void:
	if not ClassDB.class_exists(CarPhysics.NATIVE):
		return
	var p := _typed(&"car_hatchback")
	_time_to(p, 12.0)
	for _i: int in 20:
		p.step(DT, 0.0, 0.0, true)
	assert_true(p.body_pose().y > 0.01, "Bug taucht ein: %s" % p.body_pose())


func test_crash_knock_turns_and_slows() -> void:
	if not ClassDB.class_exists(CarPhysics.NATIVE):
		return
	var p := _typed(&"car_hatchback")
	_time_to(p, 10.0)
	var yaw := p.yaw
	p.knock(-p.forward() * 8.0, 1.5)
	p.step(DT, 0.0, 0.0, false)
	assert_true(p.speed < 4.0, "gebremst: %f" % p.speed)
	assert_true(absf(p.yaw - yaw) > 0.01, "gedreht")


func test_eye_sits_above_the_seat_per_model() -> void:
	var a := VehicleModels.instantiate(&"car_jdm_coupe")
	var b := VehicleModels.instantiate(&"util_delivery_van")
	var ea := VehicleBuild.eye(a)
	var eb := VehicleBuild.eye(b)
	assert_true(ea != Vector3.INF and eb != Vector3.INF, "Augpunkt aus dem Modell")
	assert_true(ea.y > 0.8 and ea.y < 1.4, "Coupé-Auge %s" % ea)
	assert_true(eb.y > ea.y + 0.3, "Transporter sitzt höher: %s" % eb)
	assert_true(ea.x > 0.2, "Fahrerseite links: %s" % ea)
	a.free()
	b.free()


func test_head_swings_back_and_keys_only_inside() -> void:
	var h := CarHead.new()
	h.step(0.5, 1.0, false)
	assert_eq(h.look, Vector2.ZERO, "Q/E außen ohne Wirkung")
	h.step(0.5, 1.0, true)
	assert_true(h.look.x > 1.0, "Q schaut links: %s" % h.look)
	h.mouse(Vector2(-200.0, 0.0) * AvatarController.MOUSE_SPEED, true)
	var turned := h.look.x
	h.step(0.5, 0.0, true)
	assert_almost_eq(h.look.x, turned, 0.0001, "kurz nach der Maus bleibt der Blick")
	for _i: int in 240:
		h.step(DT, 0.0, true)
	assert_true(h.look.length() < 0.05, "schwenkt nach vorn zurück: %s" % h.look)


func test_sound_starts_and_takes_drive() -> void:
	var s := CarSound.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(s)
	s.start(&"car_muscle_v8")
	assert_true(s.player != null, "Spieler da")
	s.drive(12.0, 20.0, 1.0, false, PackedFloat32Array([0.0, 0.0, 0.0, 0.0]))
	s.queue_free()


func test_wheels_stay_on_the_road_when_the_body_leans() -> void:
	if not ClassDB.class_exists(CarPhysics.NATIVE):
		return
	var car := PlayerCar.new()
	car.setup(NeonPalette.NEON_CYAN, [] as Array[Rect2], 500.0, &"util_delivery_van")
	for i: int in 200:
		car.drive(DT, 1.0 if i < 180 else 0.0, 0.0, i >= 180)
		car.parts.animate(car.physics, DT)
	assert_true(car.physics.springs().x > 0.02, "taucht ein: %s" % car.physics.springs())
	for w: Node3D in car.parts.wheels:
		var rest := GlbFlattener._relative(w, car.parts.scene).origin
		var at := car.transform * car.parts.scene.transform * rest
		assert_almost_eq(at.y, car.parts.model.radius(), 0.03, w.name)
	car.free()


func test_ai_wheel_frame_ignores_the_lean() -> void:
	var v := Vehicle.new()
	v.lean = Vector2(0.1, 0.05)
	v.rotation = Vector3(0.1, 0.7, 0.05)
	assert_true(v.wheel_frame().basis.is_equal_approx(Basis(Vector3.UP, 0.7)), "eben")
	v.free()


## Godot has room for few instances with instance uniforms; past that they read foreign
## values (wheels and cars burst into spikes in the snow). Only single cars may use them.
func test_shared_meshes_use_no_instance_values() -> void:
	var wheel := VehicleWheels.plain_mesh(VehicleModels.model(&"util_delivery_van").wheel)
	var shaders: Array[Shader] = [
		(wheel.surface_get_material(0) as ShaderMaterial).shader,
		VehicleWheels.plain(true).shader,
		SnowCapMaterials.building().shader,
		SnowCapMaterials.plant().shader,
		SnowCapMaterials.prop().shader,
		SnowCapMaterials.bank().shader,
	]
	for shader: Shader in shaders:
		assert_false(shader.code.contains("\ninstance uniform"), shader.resource_path)
	assert_true(SnowCapMaterials.car().shader.code.contains("\ninstance uniform"), "Autos")
