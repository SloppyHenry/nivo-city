extends "res://tests/test_case.gd"
## Posters, signs and stickers on street furniture ([StreetPrints]).


func test_every_printed_model_exists() -> void:
	for model: String in StreetPrints.FACES:
		for key: String in ["props/" + model, "props/%s_neon" % model]:
			assert_true(BuildingAssets.exists(key), key)
			assert_eq(StreetPrints.model_of(key), model, key)
	assert_eq(StreetPrints.model_of("props/hydrant_neon"), "", "Hydrant ohne Druck")
	assert_eq(StreetPrints.model_of("strasse/litfasssaeule"), "", "altes Modell ohne Druck")


## Every face lies just outside its model: not hidden in it, not floating in front of it.
func test_faces_lie_on_the_model() -> void:
	for model: String in StreetPrints.FACES:
		var body := StreetFurniture._mesh("props/%s_neon" % model).get_aabb().grow(0.05)
		var prints := StreetPrints.mesh_of(model).get_aabb()
		assert_true(body.encloses(prints), "%s: %s in %s" % [model, prints, body])


## The cells of all motifs stay on their sheet.
func test_motifs_stay_on_the_sheet() -> void:
	for kind: int in StreetPrints.LOOK:
		var look: Array = StreetPrints.LOOK[kind]
		var first: Rect2 = look[0]
		var rows := ceili(float(look[2]) / float(look[1]))
		var all := Rect2(first.position, first.size * Vector2(look[1], rows))
		var poster := kind == StreetPrints.Kind.POSTER
		var sheet := StreetPrints.POSTERS if poster else StreetPrints.SIGNS
		var size := StreetPrints.POSTER_SHEET if poster else StreetPrints.SIGN_SHEET
		assert_eq((load(sheet) as Texture2D).get_size(), size, "Bogengröße")
		assert_true(Rect2(Vector2.ZERO, size).encloses(all), "Art %d: %s" % [kind, all])


## The motif follows from the spot alone; neighbours usually differ.
func test_pick_is_stable_and_varies() -> void:
	assert_eq(StreetPrints.pick(Vector3(3, 0, 4)), StreetPrints.pick(Vector3(3, 9, 4)))
	var seen := {}
	for i: int in 60:
		var c := StreetPrints.pick(Vector3(i * 37.0, 0.0, i * 11.0))
		assert_true(c.r >= 0.0 and c.r < 1.0 and c.g >= 0.0 and c.g < 1.0, str(c))
		seen[int(c.r * 15.0)] = true
	assert_true(seen.size() >= 12, "nur %d von 15 Plakaten" % seen.size())
