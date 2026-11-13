extends "res://tests/test_case.gd"
## Tests für die Entfernungs-Blendung von Figuren, Hunden und Autos.


## Ein vollständig ausgefülltes Profil wie im Stadtspawner.
func _profile() -> CitizenProfile:
	var profile: CitizenProfile = CitizenProfile.new()
	profile.skin_tone = NeonPalette.SKIN_TONES[0]
	profile.top_color = NeonPalette.CLOTHING[0]
	profile.bottom_color = NeonPalette.CLOTHING[1]
	profile.hair_color = NeonPalette.HAIR_COLORS[0]
	return profile


## Oberkörper und Beinmesh eines CitizenBody sind geblendet.
func test_citizen_body_fades() -> void:
	var body: CitizenBody = CitizenBody.new()
	body.setup(_profile())
	assert_eq(
		body.upper.visibility_range_fade_mode,
		GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF,
		"Oberkörper blendet sich selbst"
	)
	assert_eq(body.upper.visibility_range_end, VisibilityFade.CITIZEN_END, "Ende der Figur")
	assert_eq(
		body.upper.visibility_range_end_margin, VisibilityFade.CITIZEN_FADE, "Übergang der Figur"
	)
	var leg_mesh: MeshInstance3D = body.leg_left.get_child(0) as MeshInstance3D
	assert_eq(leg_mesh.visibility_range_end, VisibilityFade.CITIZEN_END, "Bein blendet")
	body.free()


## Körper und Leine eines Hundes sind geblendet.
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


## Die Karosserie eines Autos ist geblendet.
func test_vehicle_fades() -> void:
	var network := RoadNetwork.build(CityConfig.new())
	var graph := RoadGraph.build(network)
	var controller := TrafficLightController.new()
	controller.timing = TrafficTiming.new()
	controller.setup(network)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var driver := VehicleDriver.new()
	driver.setup(graph, controller, rng, 0)
	var vehicle := Vehicle.new()
	vehicle.setup(driver, NeonPalette.NEON_PINK)
	assert_eq(vehicle.body.visibility_range_end, VisibilityFade.CAR_END, "Ende des Autos")
	assert_eq(
		vehicle.body.visibility_range_end_margin, VisibilityFade.CAR_FADE, "Übergang des Autos"
	)
	vehicle.free()
	controller.free()


## apply schreibt die drei Eigenschaften auf ein Mesh.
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
