extends "res://tests/test_case.gd"
## Pet models and screens: every kind builds a body with legs, furs map onto the palette,
## the pet along is found in the section, the pet screen lists and adopts.

const KINDS: Array[String] = ["hund", "katze", "maus", "esel", "igel"]


func test_every_kind_builds_a_body_and_legs() -> void:
	for kind: String in KINDS:
		var body := PetBody.new()
		body.setup(kind, "grau", true, "")
		assert_true(body.body.mesh != null, kind)
		assert_true(body.front_legs.get_child_count() == 1, "legs of %s" % kind)
		assert_true(body.leash != null, "leash of %s" % kind)
		assert_true(body.body.position.y > 0.0, "%s stands on its legs" % kind)
		body.free()


func test_shapes_fit_their_grids() -> void:
	for kind: String in PetParts.SHAPES:
		var model := PetParts.body(kind, NeonPalette.DOG_FUR[0])
		assert_true(model.count_solid() > 10, kind)
		var legs := PetParts.legs(kind, NeonPalette.DOG_FUR[0])
		assert_eq(legs.size.y, int(PetParts.SHAPES[kind]["legs"]), kind)


func test_donkey_is_bigger_than_a_mouse() -> void:
	var donkey := PetParts.body("esel", NeonPalette.DOG_FUR[4])
	var mouse := PetParts.body("maus", NeonPalette.DOG_FUR[2])
	assert_true(donkey.size.y * donkey.voxel_size > 5.0 * mouse.size.y * mouse.voxel_size)
	assert_true(PetParts.leg_length("esel") > PetParts.leg_length("maus"))


func test_fur_names_come_from_the_palette() -> void:
	assert_eq(PetParts.fur("schwarz"), NeonPalette.DOG_FUR[1])
	assert_eq(PetParts.fur("rot"), NeonPalette.PET_FUR_GINGER)
	assert_eq(PetParts.fur("lila"), NeonPalette.DOG_FUR[0], "unknown names give brown")


func test_every_sound_exists() -> void:
	for voice: String in PetSounds.PATHS:
		assert_true(ResourceLoader.exists(str(PetSounds.PATHS[voice])), voice)
	assert_true(ResourceLoader.exists(PetSounds.PURR))


func test_the_pet_along_is_found() -> void:
	if not PetRules.available():
		return
	var pets := {
		"liste":
		[
			{"id": "t1", "art": "katze", "name": "Mia", "fell": 1, "ort": "daheim"},
			{"id": "t2", "art": "esel", "name": "Grauchen", "fell": 0, "ort": "dabei"},
		]
	}
	var along := PetCompanion.along_of(pets)
	assert_eq(str(along["name"]), "Grauchen")
	assert_eq(str(along["fell"]), "grau")
	assert_eq(PetCompanion.along_of({}), {})


func test_panel_lists_pets_and_asks_for_an_adoption() -> void:
	if not PetRules.available():
		return
	var panel := PetPanel.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(panel)
	var state := ClientState.new()
	state.cash = 1000
	state.pets = {"liste": [{"id": "t1", "art": "igel", "name": "Stachel", "ort": "daheim"}]}
	panel.show_state(state)
	panel.open("t1")
	assert_true(panel.visible)
	var texts: Array[String] = []
	for node: Node in panel.find_children("*", "Button", true, false):
		texts.append((node as Button).text)
	assert_true(texts.any(func(t: String) -> bool: return t.begins_with("Stachel")), "pet listed")
	assert_true("Streicheln" in texts, "actions of the chosen pet")
	assert_true("Adoptieren" in texts, "room for more pets")
	var asked: Array[Dictionary] = []
	panel.requested.connect(func(build: Callable) -> void: asked.append(build.call(7, "lokal")))
	for node: Node in panel.find_children("*", "Button", true, false):
		if (node as Button).text == "Streicheln":
			(node as Button).pressed.emit()
	assert_eq(asked.size(), 1)
	assert_eq(str(asked[0]["aktion"]), "streicheln")
	assert_eq(GameMessage.problem(asked[0]), "")
	panel.close()
	assert_true(not panel.visible)
	panel.queue_free()
