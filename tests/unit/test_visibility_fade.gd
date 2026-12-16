extends "res://tests/test_case.gd"
## Tests for the distance fade of figures, dogs and cars.


## A fully filled-in profile as in the city spawner.
func _profile() -> CitizenProfile:
	var profile: CitizenProfile = CitizenProfile.new()
	profile.skin_tone = NeonPalette.SKIN_TONES[0]
	profile.top_color = NeonPalette.CLOTHING[0]
	profile.bottom_color = NeonPalette.CLOTHING[1]
	profile.hair_color = NeonPalette.HAIR_COLORS[0]
	return profile


## Every mesh of a CitizenBody (V2 figure) is faded.
func test_citizen_body_fades() -> void:
	var body: CitizenBody = CitizenBody.new()
	body.setup(_profile())
	var meshes := body.find_children("*", "MeshInstance3D", true, false)
	assert_false(meshes.is_empty(), "Figur hat Meshes")
	for n: Node in meshes:
		var mi := n as MeshInstance3D
		assert_eq(
			mi.visibility_range_fade_mode, GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF, mi.name
		)
		assert_eq(mi.visibility_range_end, VisibilityFade.CITIZEN_END, mi.name)
	body.free()


## Body and leash of a dog are faded.
func test_dog_fades() -> void:
	var dog: Dog = Dog.new()
	dog.setup(_profile(), Vector2(0.0, 0.0), Vector2(0.0, 1.0))
	assert_eq(dog.body.visibility_range_end, VisibilityFade.CITIZEN_END, "Hund blendet")
	assert_eq(
		dog.leash.visibility_range_fade_mode,
		GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,
		"Leine blendet"
	)
	dog.free()


## The body of a car is faded.
func test_vehicle_fades() -> void:
	var controller := TestRealCity.controller()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var router := LaneRouter.create(TestRealCity.lanes(), rng)
	var driver := LaneDriver.new()
	driver.setup_lane(router, controller, rng, 0, router.random_lane(rng), 0.0)
	var vehicle := Vehicle.new()
	vehicle.setup(driver, NeonPalette.NEON_PINK)
	assert_eq(vehicle.body.visibility_range_end, VisibilityFade.CAR_END, "Ende des Autos")
	assert_eq(
		vehicle.body.visibility_range_end_margin, VisibilityFade.CAR_FADE, "Übergang des Autos"
	)
	vehicle.free()
	controller.free()


## apply writes the three properties onto a mesh.
func test_apply_sets_range() -> void:
	var mesh: MeshInstance3D = MeshInstance3D.new()
	VisibilityFade.apply(mesh, 100.0, 30.0)
	assert_eq(
		mesh.visibility_range_fade_mode, GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF, "Modus SELF"
	)
	assert_eq(mesh.visibility_range_end, 100.0, "Ende gesetzt")
	assert_eq(mesh.visibility_range_end_margin, 30.0, "Übergang gesetzt")
	assert_eq(mesh.visibility_range_begin, 0.0, "Anfang bleibt 0")
	mesh.free()
