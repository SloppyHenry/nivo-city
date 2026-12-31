extends "res://tests/test_case.gd"
## Cars and people press the grass ([GrassPress]): who counts and that the map answers.


func _row(at: Vector3) -> PackedFloat32Array:
	var where := Transform3D(Basis(Vector3.UP, PI * 0.5), at)
	return GrassPress.row(where, GrassPress.CAR, 0.0)


func test_only_bodies_on_the_ground_nearby_count() -> void:
	var car := _row(Vector3(4.0, 0.1, 5.0))
	assert_eq(car.size(), 6, "Auto auf der Wiese")
	assert_almost_eq(car[2], 1.0, 0.001, "fährt nach +x")
	assert_almost_eq(car[5], GrassPress.CAR.y, 0.001, "halbe Länge")
	assert_true(_row(Vector3(4.0, 6.0, 5.0)).is_empty(), "auf der Brücke")
	var where := Transform3D(Basis.IDENTITY, Vector3(90.0, 0.0, 5.0))
	assert_true(GrassPress.row(where, GrassPress.CAR, NAN).is_empty(), "kein Boden")


## The ground below the car counts, not the one below the camera further up the hill.
func test_a_car_on_a_hill_presses_the_grass() -> void:
	if not ClassDB.class_exists(CityGround.NATIVE):
		return
	var field: RefCounted = ClassDB.instantiate(CityGround.NATIVE)
	var size: Vector2 = ClassDB.class_call_static(CityGround.NATIVE, &"press_size")
	var car := Node3D.new()
	car.add_to_group(SnowTrails.CARS)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(car)
	car.global_position = Vector3(10.0, 3.0, 5.0)
	var press := GrassPress.new()
	press.setup(ShaderMaterial.new(), size)
	var hill := func(p: Vector2) -> float: return p.x * 0.3
	press.update(GrassPress.UPDATE_S, field, tree, Vector2.ZERO, 26.0, hill)
	var at := Vector2i(int(10.0 * size.x / size.y), int(5.0 * size.x / size.y))
	assert_almost_eq(press._picture.get_pixelv(at).b, 1.0, 0.01, "Auto am Hang")
	car.free()


func test_the_map_shows_a_car_and_forgets_it() -> void:
	if not ClassDB.class_exists(CityGround.NATIVE):
		return
	var field: RefCounted = ClassDB.instantiate(CityGround.NATIVE)
	var size: Vector2 = ClassDB.class_call_static(CityGround.NATIVE, &"press_size")
	var car := PackedFloat32Array([4.0, 5.0, 0.0, 1.0, 0.9, 2.1])
	var none := PackedFloat32Array()
	assert_true((field.call(&"pressed", 0.04, Vector2.ZERO, none) as PackedByteArray).is_empty())
	var map: PackedByteArray = field.call(&"pressed", 0.04, Vector2.ZERO, car)
	assert_eq(map.size(), int(size.x * size.x) * 4)
	var cell := size.y / size.x
	var at := (int(5.0 / cell) * int(size.x) + int(4.0 / cell)) * 4
	assert_eq(map[at + 2], 255, "unter dem Auto ganz unten")
	map = field.call(&"pressed", 60.0, Vector2.ZERO, none)
	assert_eq(map[at + 2], 0, "steht wieder auf")
