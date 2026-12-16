extends "res://tests/test_case.gd"
## Avatar: data, generator and profiles (taken over from the editor subproject).

const PATH := "user://test_avatar.json"


func after_each() -> void:
	AvatarStore.path = AvatarStore.PATH
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func test_seed_is_reproducible() -> void:
	var a := JSON.stringify(AvatarProfile.generate(42).to_dict())
	assert_eq(JSON.stringify(AvatarProfile.generate(42).to_dict()), a, "gleicher Seed")
	assert_true(JSON.stringify(AvatarProfile.generate(43).to_dict()) != a, "anderer Seed")


func test_generated_avatars_pass_the_check() -> void:
	for seed_value: int in 200:
		var data := AvatarProfile.generate(seed_value).to_dict()
		assert_eq(AvatarCheck.problem(data), "", "Seed %d" % seed_value)


func test_json_roundtrip_keeps_the_profile() -> void:
	var data := AvatarProfile.generate(7).to_dict()
	var back: Dictionary = JSON.parse_string(JSON.stringify(data, "", false, true))
	assert_eq(AvatarCheck.clean(back), data)


func test_old_hair_ids_are_converted() -> void:
	var cases := {
		"kurz_cap": ["kurz", "cap"],
		"space_buns_keine": ["space_buns", "keine"],
		"glatze_keine": ["glatze", "keine"],
	}
	for old: String in cases:
		var c := AvatarConfig.from_dict({"teile": {"haare": old}})
		assert_eq([c.parts["frisur"], c.parts["kopfbedeckung"]], cases[old], old)


func test_check_rejects_bad_profiles() -> void:
	var good := AvatarProfile.generate(1).to_dict()
	var bad: Array[Dictionary] = []
	for change: Array in [
		["teile", "kopf", "toaster"],
		["farben", "haut", 99],
		["farben", "haut", -1],
		["farben", "haut", 1.5],
		["farben", "schmuck", 0],
	]:
		var d := good.duplicate(true)
		d[change[0]][change[1]] = change[2]
		bad.append(d)
	for change: Array in [
		["groesse", 3.0],
		["ausdruck", "grinsen"],
		["accessoires", ["jetpack"]],
		["accessoires", ["handy", "handy"]],
		["version", 2],
		["seed", "x"],
		["teile", []],
		["extra", 1],
		["ausdruck", "x".repeat(AvatarCheck.MAX_LENGTH)],
	]:
		var d := good.duplicate(true)
		d[change[0]] = change[1]
		bad.append(d)
	var missing := good.duplicate(true)
	missing.erase("farben")
	bad.append(missing)
	bad.append({})
	bad.append({"seed": 1.5})
	for d: Dictionary in bad:
		assert_true(AvatarCheck.clean(d).is_empty(), str(d).left(160))
	assert_eq(AvatarCheck.clean({"seed": 5.0}), {"seed": 5}, "Kurzform")
	assert_true(AvatarCheck.clean("avatar").is_empty(), "kein Dictionary")


func test_profile_from_seed_and_fallback() -> void:
	var by_seed := AvatarProfile.config({"seed": 9}).to_dict()
	assert_eq(by_seed, AvatarProfile.generate(9).to_dict())
	var broken := AvatarProfile.config({"teile": 1}).to_dict()
	assert_eq(broken, AvatarProfile.generate(ServerSections.DEFAULT_AVATAR_SEED).to_dict())
	assert_eq(AvatarCheck.problem(AvatarProfile.fallback("anna")), "")


func test_store_keeps_only_valid_entries() -> void:
	AvatarStore.path = PATH
	assert_eq(AvatarStore.player_name(), "")
	var data := AvatarProfile.generate(3).to_dict()
	assert_true(AvatarStore.save("Mira", data))
	assert_eq(AvatarStore.player_name(), "Mira")
	assert_eq(AvatarStore.avatar(), data)
	AvatarStore.save("x", {"teile": 1})
	assert_eq(AvatarStore.player_name(), "")
	assert_true(AvatarStore.avatar().is_empty())


## A rolled profile survives JSON unchanged (server, save game, multiplayer).
func test_generated_profile_survives_json() -> void:
	for i: int in 50:
		var a := AvatarProfile.generate(i * 331).to_dict()
		var parsed: Dictionary = JSON.parse_string(JSON.stringify(a))
		assert_eq(AvatarConfig.from_dict(parsed).to_dict(), a, "Seed %d" % i)


## Work clothes can be chosen, randomness never picks them.
func test_work_clothes_not_random() -> void:
	var catalog := AvatarCheck.catalog()
	for slot: String in ["jacke", "hose", "accessoires"]:
		for id: String in AvatarCatalog.WORK[slot]:
			assert_true(catalog.options(slot).has(id), slot + "/" + id)
	for hat: String in AvatarCatalog.WORK_HATS:
		assert_true(catalog.options("kopfbedeckung").has(hat), hat)
		assert_false(catalog.head_specs("crt", "kurz", hat).is_empty(), hat)
	for i: int in 200:
		var c := AvatarProfile.generate(i)
		for slot: String in ["jacke", "hose", "kopfbedeckung"]:
			assert_false(AvatarCatalog.is_work(slot, str(c.parts[slot])), "Seed %d %s" % [i, slot])
		for a: String in c.accessories:
			assert_false(AvatarCatalog.is_work("accessoires", a), "Seed %d %s" % [i, a])


## Saved avatars name parts by name; the numbers of the test sheets may change.
func test_parts_by_name_not_number() -> void:
	var catalog := AvatarCheck.catalog()
	var cases: Dictionary = {
		"jacke": "bomber", "oberteil": "hoodie", "hose": "cargo", "schuhe": "stiefel"
	}
	for slot: String in cases:
		var spec: Dictionary = catalog.spec(slot, cases[slot])
		assert_true(
			str(spec.get("file", "")).ends_with("_" + str(cases[slot])) or slot == "schuhe", slot
		)
		assert_false(spec.is_empty(), slot)
	var old := AvatarConfig.from_dict({"teile": {"jacke": "bomber", "hose": "overall"}})
	assert_eq(str(old.parts["jacke"]), "bomber")
	assert_false(catalog.spec("hose", str(old.parts["hose"])).is_empty())


## Style catalog: styles without work clothes, colors from the palette.
func test_styles() -> void:
	var styles: Array[String] = AvatarStyles.names()
	assert_true(styles.has("streetwear"), "streetwear")
	assert_false(styles.has("workwear"), "workwear ist Berufskleidung")
	var c := AvatarConfig.new()
	AvatarStyles.apply(c, "business", 0)
	assert_eq(str(c.parts["oberteil"]), "hemd")
	assert_true(str(c.parts["jacke"]) != "sakko", "kein Sakko")
	var styled := 0
	for i: int in 100:
		var g := AvatarProfile.generate(i)
		styled += int(str(g.parts["hose"]) == "cargo" and str(g.parts["schuhe"]) == "hightop")
	assert_true(styled > 0, "Zufall nutzt Stile")
