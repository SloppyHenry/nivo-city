extends "res://tests/test_case.gd"
## Tests für CitizenParts (Körperteile aus CitizenProfile).


## Profil mit Standardwerten und Palette-Farben.
func _profile() -> CitizenProfile:
	var profile: CitizenProfile = CitizenProfile.new()
	profile.skin_tone = NeonPalette.SKIN_TONES[0]
	profile.top_color = NeonPalette.CLOTHING[0]
	profile.bottom_color = NeonPalette.CLOTHING[1]
	profile.hair_color = NeonPalette.HAIR_COLORS[0]
	return profile


## Das Oberkörper-Gitter hat die erwartete Größe und ist nicht leer.
func test_upper_size_and_not_empty() -> void:
	var model: VoxelModel = CitizenParts.upper(_profile())
	assert_eq(model.size, Vector3i(12, 15, 12))
	assert_true(model.count_solid() > 0, "Oberkörper enthält Voxel.")


## Torso und Kopf sind gefüllt.
func test_head_and_torso_filled() -> void:
	var model: VoxelModel = CitizenParts.upper(_profile())
	assert_true(model.is_solid(Vector3i(5, 5, 5)), "Torso-voxel ist solide.")
	assert_true(model.is_solid(Vector3i(5, 7, 5)), "Kopf-voxel ist solide.")


## Die Augen benutzen die Nachtfarbe.
func test_eyes_use_night_sky() -> void:
	var model: VoxelModel = CitizenParts.upper(_profile())
	var color: Color = model.color_of(model.get_voxel(Vector3i(5, 8, 7)))
	assert_eq(color, NeonPalette.NIGHT_SKY)


## Glatzköpfige Köpfe haben nichts über dem Kopf; kurze Haare schon.
func test_bald_has_no_hair_above_head() -> void:
	var bald: CitizenProfile = _profile()
	bald.hair_style = CitizenProfile.HairStyle.BALD
	assert_false(CitizenParts.upper(bald).is_solid(Vector3i(5, 10, 5)))
	var short: CitizenProfile = _profile()
	short.hair_style = CitizenProfile.HairStyle.SHORT
	assert_true(CitizenParts.upper(short).is_solid(Vector3i(5, 10, 5)))


## Der Schirm sitzt über der Figur; ohne Accessoire ist dort nichts.
func test_umbrella_adds_canopy() -> void:
	assert_false(CitizenParts.upper(_profile()).is_solid(Vector3i(5, 13, 5)))
	var profile: CitizenProfile = _profile()
	profile.accessory = CitizenProfile.Accessory.UMBRELLA
	assert_true(CitizenParts.upper(profile).is_solid(Vector3i(5, 13, 5)))


## Das Handy leuchtet (Energie > 0).
func test_phone_is_emissive() -> void:
	var profile: CitizenProfile = _profile()
	profile.accessory = CitizenProfile.Accessory.PHONE
	var model: VoxelModel = CitizenParts.upper(profile)
	var energy: float = model.energy_of(model.get_voxel(Vector3i(6, 3, 7)))
	assert_true(energy > 0.0, "Handy-voxel hat HDR-Energie.")


## Hose ist untere Kleidung, Rock lässt die Beine oberhalb der Haut.
func test_leg_pants_vs_skirt() -> void:
	var pants: VoxelModel = CitizenParts.leg(_profile())
	var pants_color: Color = pants.color_of(pants.get_voxel(Vector3i(1, 2, 1)))
	assert_eq(pants_color, _profile().bottom_color, "Hose in Bottom-Farbe.")
	var skirt_profile: CitizenProfile = _profile()
	skirt_profile.bottom = CitizenProfile.Bottom.SKIRT
	var skirt: VoxelModel = CitizenParts.leg(skirt_profile)
	var skin_color: Color = skirt.color_of(skirt.get_voxel(Vector3i(1, 2, 1)))
	assert_eq(skin_color, skirt_profile.skin_tone, "Rock: Haut über dem Saum.")


## Mit Jacke ist der Ärmel in Jackenfarbe.
func test_arm_sleeve_uses_jacket() -> void:
	var profile: CitizenProfile = _profile()
	profile.has_jacket = true
	profile.jacket_color = NeonPalette.CLOTHING[2]
	var arm_model: VoxelModel = CitizenParts.arm(profile)
	var sleeve: Color = arm_model.color_of(arm_model.get_voxel(Vector3i(0, 4, 0)))
	assert_eq(sleeve, profile.jacket_color)


## Alle Frisuren × Unterteile × Accessorene bauen fehlerfrei.
func test_all_combinations_build() -> void:
	for hair: int in CitizenProfile.HairStyle.values():
		for bottom: int in CitizenProfile.Bottom.values():
			for accessory: int in CitizenProfile.Accessory.values():
				var profile: CitizenProfile = _profile()
				profile.hair_style = hair
				profile.bottom = bottom
				profile.accessory = accessory
				var mesh: ArrayMesh = VoxelMeshBuilder.build(CitizenParts.upper(profile))
				assert_true(mesh.get_surface_count() > 0, "Oberkörper ohne Fläche.")

