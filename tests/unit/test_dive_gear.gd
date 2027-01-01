extends "res://tests/test_case.gd"
## Diving gear on the figure ([DiveGear]): what is worn where, what gives way to it, which water
## clips lamp and scooter play and how fast the scooter pulls.

const DT := 1.0 / 60.0
const P := AvatarSwim.Posture


static func _figure(worn: Array, head := "crt", outfit := "bade_shorts") -> Avatar:
	var cfg := AvatarConfig.new()
	cfg.parts["kopf"] = head
	cfg.parts["kopfbedeckung"] = "cap"
	cfg.v2_outfit = outfit
	cfg.accessories.assign(worn)
	var a := Avatar.new()
	a.apply(cfg)
	return a


static func _mesh(a: Avatar, part: String) -> Node3D:
	return a.skeleton.find_child(part, true, false) as Node3D


func test_every_head_has_its_mask_snorkel_and_regulator() -> void:
	for head: String in V2Mapping.HEADS:
		var a := _figure([DiveGear.MASK, DiveGear.SNORKEL], head)
		var holder := a.skeleton.find_child("HeadHolder", true, false)
		assert_true(holder.find_child("maske_*", true, false) != null, head + " Maske")
		assert_true(holder.find_child("schnorchel_*", true, false) != null, head + " Schnorchel")
		assert_true(holder.get_node_or_null("Hat") == null, head + " ohne Hut")
		a.config.accessories.assign([DiveGear.SNORKEL, DiveGear.TANK, "rucksack"])
		a.apply(a.config)
		assert_true(_mesh(a, "schnorchel_*") == null, head + " Regler statt Schnorchel")
		assert_true(_mesh(a, "Acc_rucksack") == null, head + " Flasche statt Rucksack")
		for part: String in ["tauchflasche", "atemregler_*"]:
			var m := _mesh(a, part) as MeshInstance3D
			assert_true(m != null and m.skin != null, "%s %s" % [head, part])
			assert_eq(m.get_node(m.skeleton), a.skeleton, "%s %s am Skelett" % [head, part])
		assert_true(holder.get_node_or_null("Hat") != null, head + " Hut wieder da")
		a.free()


func test_fins_replace_the_shoes_only_in_the_water() -> void:
	var a := _figure([DiveGear.FINS], "crt", "casual_m")
	var fin := _mesh(a, "flosse_l")
	var shoe := _mesh(a, "Schuh_Foot_L")
	assert_true(shoe.visible and not fin.visible, "an Land Schuhe")
	a.motion.swim(SwimClips.CRAWL, 1.0)
	a.dive._process(DT)
	assert_true(fin.visible and not shoe.visible, "im Wasser Flossen")
	a.config.accessories.clear()
	a.apply(a.config)
	assert_true(shoe.visible and _mesh(a, "flosse_l") == null, "ausgezogen")
	a.free()


func test_gear_moves_to_the_next_body() -> void:
	var a := _figure(DiveGear.IDS, "tv", "casual_m")
	for outfit: String in ["neopren_lang", "bikini_sport", "casual_f"]:
		a.config.v2_outfit = outfit
		a.apply(a.config)
		var n := 0
		for part: String in ["flosse_l", "flosse_r", "tauchflasche"]:
			n += a.skeleton.find_children(part, "MeshInstance3D", true, false).size()
		assert_eq(n, 3, outfit + ": jedes Teil einmal")
		assert_true(_mesh(a, "unterwasser_scooter") != null, outfit + " Scooter")
	a.free()


func test_scooter_is_held_lit_and_turns() -> void:
	var a := _figure([DiveGear.LAMP, DiveGear.SCOOTER])
	assert_eq(a.motion.water_tool, DiveGear.SCOOTER, "Scooter vor Lampe")
	var item := _mesh(a, "unterwasser_scooter")
	assert_true(item != null and _mesh(a, "tauchlampe") == null, "nur der Scooter in der Hand")
	assert_true(item.find_child("Strahl", true, false) is SpotLight3D, "Licht")
	assert_false((a.dive._in_hand as Node3D).visible, "an Land verstaut")
	a.motion.swim(SwimClips.SCOOTER_DIVE, 1.0)
	var before := a.dive._propeller.transform.basis
	a.dive._process(DT)
	assert_true(a.dive._in_hand.visible, "im Wasser in der Hand")
	assert_false(before.is_equal_approx(a.dive._propeller.transform.basis), "Propeller dreht")
	a.dive.always = true
	a.motion.swim(&"", 1.0)
	a.dive._process(DT)
	assert_true(a.dive._in_hand.visible, "auf der Bühne immer zu sehen")
	a.free()


func test_clips_with_scooter_and_lamp() -> void:
	var a := _figure([DiveGear.SCOOTER])
	var m := SwimMotion.new()
	m.update(a.motion, P.SWIM, 0.0, 3.0, false, DT)
	assert_eq(m.clip, SwimClips.SCOOTER_IDLE)
	m.update(a.motion, P.SWIM, 2.8, 3.0, false, DT)
	assert_eq(m.clip, SwimClips.SCOOTER_SURFACE)
	m.update(a.motion, P.DIVE, 2.8, 3.0, false, DT)
	assert_eq(m.clip, SwimClips.SCOOTER_DIVE, "ohne Übergangsclip")
	assert_eq(String(a.player.assigned_animation), String(SwimClips.SCOOTER_DIVE))
	a.config.accessories.assign([DiveGear.LAMP])
	a.apply(a.config)
	m = SwimMotion.new()
	m.update(a.motion, P.SWIM, 1.2, 3.0, false, DT)
	assert_eq(m.clip, SwimClips.BREAST)
	for i: int in 90:
		m.update(a.motion, P.DIVE, 1.0, 3.0, false, DT)
	assert_eq(m.clip, SwimClips.LAMP_DIVE)
	a.free()


func test_the_server_allows_the_scooter_speed_only_with_one() -> void:
	if not AvatarSwim.available():
		return
	var plain := SwimRules.max_speed(1, P.DIVE)
	var towed := SwimRules.max_speed(1, P.DIVE, true)
	assert_true(towed > plain, "%.1f > %.1f" % [towed, plain])
	assert_eq(SwimRules.max_speed(1, P.DRY, true), SwimRules.max_speed(1, P.DRY), "an Land gleich")
	assert_true(DiveGear.tows({"accessoires": [DiveGear.SCOOTER]}))
	assert_false(DiveGear.tows({"seed": 4}))
	var s := AvatarSwim.new()
	s.posture = P.SWIM
	var slow := s.speed(1.8, true)
	s.scooter = true
	assert_true(s.speed(1.8, true) > slow, "zieht schneller")
	assert_almost_eq(s.speed(1.8, true), towed, 0.001, "gleich wie am Server")


func test_the_movement_check_knows_the_scooter() -> void:
	if not AvatarSwim.available():
		return
	var far := 0.0
	for worn: Array in [[], [DiveGear.SCOOTER]]:
		var p := PlayerRecord.new()
		p.avatar = {"accessoires": worn}
		p.mode = PlayerModeSwitch.Mode.FUSS
		p.posture = P.DIVE
		MovementCheck.join(p, 0.0)
		var at := Vector2.ZERO
		var t := 0.0
		while t < 20.0 and MovementCheck.allow(p, at + Vector2(1.05, 0), p.mode, t + 0.25, P.DIVE):
			at.x += 1.05  # 4.2 m/s
			t += 0.25
			p.move_to(at, 0.0, p.mode, t)
		if worn.is_empty():
			far = at.x
		else:
			assert_true(at.x > 80.0 and far < 60.0, "mit %.0f m, ohne %.0f m" % [at.x, far])


func test_profiles_with_gear_and_swimwear_are_accepted() -> void:
	for id: String in V2Mapping.OUTFITS:
		var cfg := AvatarConfig.new()
		cfg.v2_outfit = id
		cfg.accessories.assign(DiveGear.IDS)
		assert_eq(AvatarCheck.problem(cfg.to_dict()), "", id)
