extends "res://tests/test_case.gd"
## Pets in the home value and on the floor: a cared-for pet at home adds points (through the
## real server's value), a hungry one gives a tip, and the spots of pets keep clear of furniture.

const KEY := "innen/wohnen/einzimmer"
const NOW := 1_800_000_000


static func _pets(mood_hunger: float, love: float) -> Dictionary:
	return {
		"liste":
		[
			{
				"id": "t1",
				"art": "hund",
				"name": "Bello",
				"fell": 0,
				"ort": "daheim",
				"hunger": mood_hunger,
				"zuneigung": love,
				"stand": NOW,
				"seit": NOW
			}
		],
		"naechste": 2
	}


static func _core(pets: Dictionary) -> ServerCore:
	var core := ServerCore.new()
	core.wall_clock = func() -> int: return NOW
	core.handle(GameMessage.hello(1, "anna", "Anna"))
	core.record("anna").tiere = PetRules.sanitize(pets, NOW)
	core.handle(HomeMessage.fetch(10, "anna", "anna", KEY))
	return core


func test_a_happy_pet_at_home_adds_points_and_a_hungry_one_a_tip() -> void:
	if not HomeRules.available() or not PetRules.available():
		return
	var none := HomeValueDesk.value_of(_core({}), "anna", "anna")
	var happy := HomeValueDesk.value_of(_core(_pets(0.0, 95.0)), "anna", "anna")
	assert_eq(int(happy["gesamt"]), int(none["gesamt"]) + 2, "a happy pet: +2")
	var hungry := HomeValueDesk.value_of(_core(_pets(90.0, 95.0)), "anna", "anna")
	assert_eq(int(hungry["gesamt"]), int(none["gesamt"]), "hungry: nothing")
	assert_true(
		(hungry["tipps"] as Array).any(func(t: Variant) -> bool: return str(t).contains("Füttere"))
	)


func test_spots_for_pets_stay_off_the_furniture() -> void:
	if not HomeRules.available() or not ClassDB.class_has_method(HomeRules.NATIVE, &"pet_spots"):
		return
	var stand := HomeRules.view({}, "lokal", KEY)
	var spots := HomeRules.pet_spots(stand, 3)
	assert_eq(spots.size(), 3)
	for p: Array in spots:
		for m: Dictionary in stand["moebel"]:
			var def := (
				HomeRules.catalog()["moebel"].filter(func(d: Dictionary) -> bool: return d["id"] == m["teil"])[0]
				as Dictionary
			)
			if str(m.get("wand", "")).is_empty() and str(m.get("auf", "")).is_empty():
				var near := (
					absf(float(p[0]) - float(m["x"])) < float(def["breite"]) * 0.5
					and absf(float(p[1]) - float(m["z"])) < float(def["tiefe"]) * 0.5
				)
				assert_true(not near, "a spot inside %s" % m["teil"])
