extends "res://tests/test_case.gd"
## Tests für DogParts und DogMotion (Hündchen an der Leine).


## Profil mit Fellfarbe und Ohrenform.
func _profile(ears: CitizenProfile.Ears) -> CitizenProfile:
	var profile: CitizenProfile = CitizenProfile.new()
	profile.dog_fur = NeonPalette.DOG_FUR[0]
	profile.dog_ears = ears
	return profile


## Das Körper-Gitter hat die erwartete Größe und ist gefüllt.
func test_body_size_and_filled() -> void:
	var model: VoxelModel = DogParts.body(_profile(CitizenProfile.Ears.UP))
	assert_eq(model.size, Vector3i(5, 5, 10))
	assert_true(model.is_solid(Vector3i(2, 0, 4)), "Rumpf-voxel ist solide.")
	assert_true(model.is_solid(Vector3i(2, 2, 8)), "Kopf-voxel ist solide.")
	assert_true(model.count_solid() > 20, "Körper enthält genug Voxel.")


## Das Halsband leuchtet (Energie > 0).
func test_collar_is_emissive() -> void:
	var model: VoxelModel = DogParts.body(_profile(CitizenProfile.Ears.UP))
	var energy: float = model.energy_of(model.get_voxel(Vector3i(2, 0, 6)))
	assert_true(energy > 0.0, "Halsband-voxel hat HDR-Energie.")


## Stehohren sitzen oben, Schlappohren seitlich.
func test_ears_up_vs_floppy() -> void:
	var up: VoxelModel = DogParts.body(_profile(CitizenProfile.Ears.UP))
	assert_true(up.is_solid(Vector3i(1, 4, 7)), "Stehohren oben solide.")
	assert_false(up.is_solid(Vector3i(0, 2, 7)), "Stehohren seitlich leer.")
	var floppy: VoxelModel = DogParts.body(_profile(CitizenProfile.Ears.FLOPPY))
	assert_true(floppy.is_solid(Vector3i(0, 2, 7)), "Schlappohren seitlich solide.")
	assert_false(floppy.is_solid(Vector3i(1, 4, 7)), "Schlappohren oben leer.")


## Die Augen benutzen die Nachtfarbe.
func test_eyes_dark() -> void:
	var model: VoxelModel = DogParts.body(_profile(CitizenProfile.Ears.UP))
	var color: Color = model.color_of(model.get_voxel(Vector3i(1, 2, 9)))
	assert_eq(color, NeonPalette.NIGHT_SKY)


## Die Beine haben zwei Säulen mit je drei Voxel.
func test_legs_two_columns() -> void:
	var model: VoxelModel = DogParts.legs(_profile(CitizenProfile.Ears.UP))
	assert_eq(model.count_solid(), 6)
	for y: int in range(0, 3):
		assert_true(model.is_solid(Vector3i(1, y, 0)), "Linke Säule solide.")
		assert_true(model.is_solid(Vector3i(3, y, 0)), "Rechte Säule solide.")
		assert_false(model.is_solid(Vector3i(2, y, 0)), "Mitte leer.")


## Beide Modelle bauen ein Mesh mit mindestens einer Fläche.
func test_meshes_build() -> void:
	var profile: CitizenProfile = _profile(CitizenProfile.Ears.FLOPPY)
	var body_mesh: ArrayMesh = VoxelMeshBuilder.build(DogParts.body(profile))
	var leg_mesh: ArrayMesh = VoxelMeshBuilder.build(DogParts.legs(profile))
	assert_true(body_mesh.get_surface_count() > 0, "Körper ohne Fläche.")
	assert_true(leg_mesh.get_surface_count() > 0, "Beine ohne Fläche.")


## Das Ziel liegt voraus und seitlich rechts vom Besitzer.
func test_goal_is_ahead_and_beside() -> void:
	var target: Vector2 = DogMotion.goal(Vector2(0.0, 0.0), Vector2(0.0, 1.0))
	assert_almost_eq(target.y, 0.5, 0.001, "Ziel voraus.")
	assert_almost_eq(target.x, 0.55, 0.001, "Ziel rechts.")


## Der Hund bewegt sich höchstens Tempo × Faktor × delta.
func test_step_limited_speed() -> void:
	var pos: Vector2 = DogMotion.step(
		Vector2(0.0, 0.0), Vector2(10.0, 0.0), Vector2(0.5, 0.0), 1.0, 0.1
	)
	assert_almost_eq(pos.x, 0.14, 0.001, "Schrittweite begrenzt.")


## Die Leine zieht den Hund auf den Kreis um den Besitzer.
func test_leash_clamps_distance() -> void:
	var pos: Vector2 = DogMotion.step(
		Vector2(10.0, 0.0), Vector2(10.0, 0.0), Vector2(0.0, 0.0), 0.0, 0.1
	)
	assert_true(pos.distance_to(Vector2(0.0, 0.0)) <= DogMotion.LEASH_MAX + 0.001)


## Vorder- und Hinterbein schwingen gegenläufig.
func test_leg_angle_opposite() -> void:
	assert_eq(DogMotion.leg_angle(1.0, true), -DogMotion.leg_angle(1.0, false))
