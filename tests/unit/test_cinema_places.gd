extends "res://tests/test_case.gd"
## Cinema halls in the city: where the figure sits, where the film hangs.


func _places(xf: Transform3D) -> CinemaPlaces:
	var p := GlbPlacement.new()
	p.group = "freizeit"
	p.model = "xxl_kino"
	p.transform = xf
	var other := GlbPlacement.new()
	other.model = "bowling"
	var places := CinemaPlaces.new()
	places.scan([other, p])
	return places


func test_every_hall_is_found_where_it_stands() -> void:
	var xf := Transform3D(Basis(Vector3.UP, 1.2), Vector3(300, 2, -80))
	var places := _places(xf)
	assert_eq(places.halls.size(), 5)
	assert_eq(places.hall_at(xf * Vector3(-14, 3, 28)).id, "saal_1_max")
	assert_eq(places.hall_at(xf * Vector3(12, 1.5, 25)).id, "saal_2_normal")
	assert_eq(places.hall_at(xf * Vector3(12, 7, 25)).id, "saal_4_luxus")
	assert_eq(places.hall_at(xf * Vector3(0, 0, 5)), null, "foyer")
	assert_eq(places.halls[0].building, "freizeit/xxl_kino@300,-80")


func test_halls_do_not_overlap() -> void:
	var halls := _places(Transform3D.IDENTITY).halls
	for a: CinemaPlaces.Hall in halls:
		for b: CinemaPlaces.Hall in halls:
			assert_true(a == b or not a.area.intersects(b.area), "%s and %s" % [a.id, b.id])


func test_canvas_covers_the_screen_and_faces_the_audience() -> void:
	for hall: CinemaPlaces.Hall in _places(Transform3D.IDENTITY).halls:
		var mesh := CinemaCanvas.build(hall)
		var box := mesh.get_aabb()
		assert_almost_eq(box.size.y, hall.size.y, 0.01)
		assert_almost_eq(maxf(box.size.x, box.size.z), hall.size.x, 0.01)
		var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var left_to_right := points[points.size() - 2] - points[0]
		# Looking at the screen, the right hand points to the end of the picture.
		var right := (-hall.facing).cross(Vector3.UP)
		assert_true(left_to_right.dot(right) > 0.0, hall.id)
		assert_true((points[0] - hall.center).dot(hall.facing) > 0.0, "in front of the wall")


func test_the_film_is_never_mirrored() -> void:
	var plain := CinemaCanvas.fit_of(_places(Transform3D.IDENTITY).halls[1])
	var mirrored := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	assert_almost_eq(plain.x, 10.0 / 4.175 / (16.0 / 9.0), 0.01)
	assert_almost_eq(CinemaCanvas.fit_of(_places(mirrored).halls[1]).x, -plain.x, 0.001)
