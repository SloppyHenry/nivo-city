extends "res://tests/test_case.gd"
## Avatar: Daten, Generator, Teilebau und Figur (aus dem Editor-Unterprojekt übernommen).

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


func test_every_part_has_geometry() -> void:
	Avatar.ensure_shared()
	var base: Dictionary = Avatar.extractor.donor(Avatar.BASE_FILE)
	for slot: String in AvatarCatalog.PART_SLOTS + ["accessoires"]:
		assert_false(Avatar.catalog.options(slot).is_empty(), slot)
		for id: String in Avatar.catalog.options(slot):
			var spec: Dictionary = Avatar.catalog.spec(slot, id)
			if str(spec.get("file", "")) != "":
				assert_true(_triangles(Avatar.extractor.part(spec, base)) > 0, slot + "/" + id)


## Alle Gehäuse liefern Kopfteil-Dateien; eine Stichprobe wird wirklich gebaut.
func test_head_parts_exist_and_build() -> void:
	Avatar.ensure_shared()
	var base: Dictionary = Avatar.extractor.donor(Avatar.BASE_FILE)
	var hats := Avatar.catalog.options("kopfbedeckung")
	for housing: String in AvatarCatalog.MONITORS:
		for hair: String in Avatar.catalog.options("frisur"):
			for hat: String in hats:
				var specs := Avatar.catalog.head_specs(housing, hair, hat)
				var expected := 1 if hat != "keine" or hair != "glatze" else 0
				if hair != "stoppel" and hair != "glatze":
					assert_true(specs.size() >= expected, "%s %s %s" % [housing, hair, hat])
				if housing != "crt":
					continue
				for spec: Dictionary in specs:
					var mesh := Avatar.extractor.part(spec, base)
					assert_true(_triangles(mesh) > 0, str(spec["file"]))


func test_figure_has_clips_and_parts() -> void:
	var figure := Avatar.new()
	var cfg := AvatarProfile.generate(7)
	figure.apply(cfg)
	for clip: String in ["stehen", "gehen", "rennen", "jubeln", "nicken"]:
		assert_true(figure.player.has_animation(clip), clip)
	assert_eq(figure.skeleton.get_bone_count(), 19)
	assert_true(figure.skeleton.get_node_or_null("kopf") != null, "Kopf hängt am Skelett")
	assert_eq(figure.face.expression, cfg.expression)
	figure.free()


func test_gait_follows_speed() -> void:
	assert_eq(AvatarMotion.gait(AvatarController.WALK_SPEED), AvatarMotion.WALK)
	assert_eq(AvatarMotion.gait(-AvatarController.WALK_SPEED), AvatarMotion.WALK)
	assert_eq(AvatarMotion.gait(AvatarController.RUN_SPEED), AvatarMotion.RUN)


static func _triangles(mesh: ArrayMesh) -> int:
	var out := 0
	for s: int in mesh.get_surface_count():
		out += mesh.surface_get_array_index_len(s) / 3
	return out


## Beim Vorschwingen ist der Fuß im Mittel höher als im Standbein (sonst tappt die Figur).
func test_gait_lifts_the_swinging_foot() -> void:
	var avatar := Avatar.new()
	var skeleton := avatar.skeleton
	var foot := skeleton.find_bone("LeftFoot")
	for clip: String in [AvatarMotion.WALK, AvatarMotion.RUN]:
		var anim := avatar.player.get_animation_library("").get_animation(clip)
		var heights := [0.0, 0.0]
		var counts := [0, 0]
		var before := Vector3.ZERO
		for i: int in 49:
			var now := _at(skeleton, anim, foot, anim.length * i / 48.0)
			if i > 0:
				var side := 1 if now.z > before.z else 0
				heights[side] += now.y
				counts[side] += 1
			before = now
		assert_true(heights[1] / counts[1] > heights[0] / counts[0] + 0.02, clip)
	avatar.free()


## Lage des Knochens im Skelett, selbst gerechnet (ohne Szenenbaum aktualisiert Godot nicht).
func _at(skeleton: Skeleton3D, anim: Animation, bone: int, time: float) -> Vector3:
	var out := Transform3D.IDENTITY
	while bone >= 0:
		var local := skeleton.get_bone_rest(bone)
		var path := NodePath("Skeleton3D:" + skeleton.get_bone_name(bone))
		var track := anim.find_track(path, Animation.TYPE_ROTATION_3D)
		if track >= 0:
			local.basis = Basis(anim.rotation_track_interpolate(track, time))
		out = local * out
		bone = skeleton.get_bone_parent(bone)
	return out.origin


## Ein gewürfeltes Profil übersteht JSON unverändert (Server, Spielstand, Mehrspieler).
func test_generated_profile_survives_json() -> void:
	for i: int in 50:
		var a := AvatarProfile.generate(i * 331).to_dict()
		var parsed: Dictionary = JSON.parse_string(JSON.stringify(a))
		assert_eq(AvatarConfig.from_dict(parsed).to_dict(), a, "Seed %d" % i)


## B58–B66: Berufskleidung ist wählbar, der Zufall nimmt sie nie; die neuen Clips sind da.
func test_work_clothes_and_new_clips() -> void:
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
	var figure := Avatar.new()
	for clip: String in ["fegen", "haende_hoch", "ko_fallen", "schwimmen"]:
		assert_true(figure.player.has_animation(clip), clip)
	figure.free()


## Gespeicherte Avatare nennen Teile beim Namen; die Nummern der Testbögen dürfen wechseln.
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


## Kopfteile werden auf den Kopf des Monitors skaliert und sitzen oben am Gehäuse (G2.10).
func test_head_parts_sit_on_monitor() -> void:
	var figure := Avatar.new()
	var c := AvatarConfig.new()
	for m: String in ["crt", "handy", "tv", "laptop"]:
		c.parts["kopf"] = m
		c.parts["frisur"] = "kurz"
		c.parts["kopfbedeckung"] = "keine"
		figure.apply(c)
		var head: AABB = _box(
			(figure._meshes["kopf"] as MeshInstance3D).mesh, ["kabel", "neon", "metall"]
		)
		var hair: AABB = _box((figure._meshes["kopfteil_0"] as MeshInstance3D).mesh, [])
		assert_true(hair.intersects(head.grow(0.03)), m)
		assert_true(hair.size.x < head.size.x * 1.4, m + " Breite")
		assert_true(hair.end.y > head.position.y + head.size.y * 0.7, m + " oben")
	figure.free()


static func _box(mesh: ArrayMesh, skip: Array) -> AABB:
	var out := AABB()
	var first := true
	for s: int in mesh.get_surface_count():
		if mesh.surface_get_name(s) in skip:
			continue
		var arrays: Array = mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			out = AABB(pos[i], Vector3.ZERO) if first else out.expand(pos[i])
			first = false
	return out


## Stilkatalog: Stile ohne Berufskleidung, Farben aus der Palette; Rollstuhl tauscht die Clips.
func test_styles_and_wheelchair() -> void:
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
	var figure := Avatar.new()
	c.accessories.assign(["rollstuhl"])
	figure.apply(c)
	assert_true(figure._meshes.has("acc_rollstuhl"), "Rollstuhl sichtbar")
	assert_true(figure.player.has_animation("gehen"), "Schieben statt Gehen")
	assert_false(figure.player.has_animation("springen"), "Rollstuhl-Clips aktiv")
	c.accessories.clear()
	figure.apply(c)
	assert_true(figure.player.has_animation("springen"), "zurück zu den normalen Clips")
	figure.free()
