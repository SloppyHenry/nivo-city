extends "res://tests/test_case.gd"
## Tests for NivopixelV2 (3D-Figuren): mapping, assets, avatar, citizens, editor and new-game flow.


func test_stil_mapping_assets_all_exist() -> void:
	var m := V2Mapping.mapping()
	assert_false(m.is_empty(), "stil_mapping.json geladen")
	for key: String in m["gehaeuse"]:
		var p := V2Mapping.head_glb(key)
		assert_true(ResourceLoader.exists(p), "Kopf " + key)
	for key: String in m["frisur"]:
		if key == "hinweis" or m["frisur"][key] == null:
			continue
		for head: String in V2Mapping.HEADS:
			assert_true(
				ResourceLoader.exists(V2Mapping.hair_glb(key, head, false)),
				"Frisur %s/%s" % [head, key]
			)
			if V2Mapping.has_under_hut(key):
				assert_true(
					ResourceLoader.exists(V2Mapping.hair_glb(key, head, true)),
					"Frisur unter Hut %s/%s" % [head, key]
				)
	for key: String in m["kopfbedeckung"]:
		if key == "hinweis" or m["kopfbedeckung"][key] == null:
			continue
		assert_true(ResourceLoader.exists(V2Mapping.hat_glb(key)), "Hut " + key)
		for head: String in V2Mapping.HEADS:
			var hat := V2Mapping.hat_glb(key, head)
			assert_true(hat.get_file().begins_with("hut_%s_" % head), "Hut %s/%s" % [head, key])
	for key: String in m["beruf_outfit"]:
		var p := V2Mapping.resolve(str(m["beruf_outfit"][key]))
		assert_true(ResourceLoader.exists(p), "Beruf " + key)
	for key: String in m["zubehoer"]:
		var entry := V2Mapping.accessory_entry(key)
		assert_false(entry.is_empty(), "Zubehör " + key)
		assert_true(ResourceLoader.exists(str(entry["glb"])), "Zubehör GLB " + key)
	for id: String in V2Mapping.OUTFITS:
		var p := V2Mapping.resolve("koerper/koerper_%s.glb" % id)
		assert_true(ResourceLoader.exists(p), "Outfit " + id)


func test_head_anchors_and_hair_hat_rules() -> void:
	for head: String in V2Mapping.HEADS:
		var anchor := V2Mapping.head_anchor(head)
		assert_true(float(anchor["top_z"]) > 0.3, head + " top_z")
		var hs: float = float(anchor["hat_scale"])
		assert_true(hs > 0.5 and hs < 1.5, head + " hat_scale")
	assert_true(V2Mapping.hides_hair("cap"), "Cap versteckt Top-Haare")
	assert_true(V2Mapping.hides_hair("bauhelm"), "Bauhelm versteckt Top-Haare")
	assert_true(V2Mapping.hides_hair("kochmuetze"), "Kochmütze versteckt Top-Haare")
	assert_false(V2Mapping.hides_hair("kopfhoerer"), "Kopfhörer lassen Haare sichtbar")
	assert_false(V2Mapping.hides_hair("katzenohren"), "Katzenohren lassen Haare sichtbar")
	assert_false(V2Mapping.hides_hair("stirnband"), "Stirnband lässt Haare sichtbar")
	assert_false(V2Mapping.hides_hair("keine"), "Keine versteckt nichts")
	assert_true(
		V2Mapping.hair_glb_for("crt", "lang", "cap").ends_with("haar_crt_lang_unter_hut.glb"),
		"Langhaar unter Hut"
	)
	assert_eq(V2Mapping.hair_glb_for("crt", "kurz", "cap"), "", "Kurzhaar unter Cap ausgeblendet")
	assert_true(
		V2Mapping.hair_glb_for("crt", "kurz", "kopfhoerer").ends_with("haar_crt_kurz.glb"),
		"Kurzhaar unter Kopfhörern bleibt"
	)
	assert_eq(V2Mapping.hair_glb_for("tv", "lang", "kopftuch"), "", "Kopftuch verdeckt alle Haare")
	for frisur: String in V2Mapping.FRISUREN:
		if frisur != "glatze":
			assert_false(V2Mapping.hair_glb(frisur, "uhr").is_empty(), "V2-Frisur " + frisur)
	assert_true(V2Mapping.hair_glb("dutt", "crt").ends_with("haar_crt_dutt.glb"), "Dutt eigen")
	assert_true(V2Mapping.hat_glb("hut", "handy").ends_with("hut_handy_filzhut.glb"), "Voxel-Hut")


func test_avatar_builds_v2_figure() -> void:
	var fig := Avatar.new()
	var cfg := AvatarConfig.new()
	cfg.parts["kopf"] = "tv"
	cfg.parts["frisur"] = "afro"
	cfg.parts["kopfbedeckung"] = "kopfhoerer"
	cfg.v2_outfit = "suit_m"
	cfg.v2_form = "athletisch"
	cfg.accessories.assign(["rucksack", "aktentasche", "antenne"])
	fig.apply(cfg)
	assert_true(fig._v2_rig != null and fig._v2_rig.visible, "V2Rig aktiv")
	for clip: String in ["stehen", "gehen", "rennen", "jubeln", "nicken", "springen"]:
		assert_true(fig.player.has_animation(clip), "V2 Clip " + clip)
	assert_eq(fig.player.get_animation("gehen").loop_mode, Animation.LOOP_LINEAR, "Walk loopt")
	assert_eq(fig.player.get_animation("stehen").loop_mode, Animation.LOOP_LINEAR, "Idle loopt")
	var head_holder: Node = fig._v2_rig._head_holder
	assert_true(head_holder.get_node_or_null("HeadMesh") != null, "Kopf montiert")
	assert_true(head_holder.get_node_or_null("Hair") != null, "Haare sichtbar unter Kopfhörern")
	assert_true(head_holder.get_node_or_null("Hat") != null, "Kopfhörer montiert")
	cfg.parts["kopfbedeckung"] = "cap"
	fig.apply(cfg)
	assert_true(head_holder.get_node_or_null("Hair") == null, "Afro unter Cap versteckt")
	cfg.parts["frisur"] = "lang"
	fig.apply(cfg)
	assert_true(head_holder.get_node_or_null("Hair") != null, "Langhaar unter Cap sichtbar")
	assert_true(
		fig._v2_rig._body_scene.find_child("Schuh_Foot_L", true, false) != null,
		"Schuhe am Körper geriggt"
	)
	fig.free()


func test_v2_heads_keep_their_own_screen_material() -> void:
	var fig := Avatar.new()
	for head: String in V2Mapping.HEADS:
		var cfg := AvatarConfig.new()
		cfg.parts["kopf"] = head
		fig.apply(cfg)
		var mi: MeshInstance3D = fig._v2_rig.head_mesh
		var screens: int = 0
		for i: int in mi.mesh.get_surface_count():
			if V2Materials._surface_name(mi.mesh, i) != "bildschirm":
				continue
			screens += 1
			assert_true(
				mi.get_surface_override_material(i) is StandardMaterial3D,
				"%s: kein Atlas-Shader auf dem Bildschirm" % head
			)
		assert_true(screens > 0, head + " hat einen Bildschirm")
	fig.free()


func test_config_and_check_accept_v2_fields() -> void:
	var c := AvatarConfig.new()
	c.v2_outfit = "pommes_koch"
	c.v2_form = "gross_schlank"
	c.parts["kopfbedeckung"] = "kochmuetze"
	c.accessories.assign(["pfannenwender", "tablett"])
	var d := c.to_dict()
	assert_eq(AvatarCheck.problem(d), "", "Gültiges V2-Profil")
	var back := AvatarConfig.from_dict(AvatarCheck.clean(d))
	assert_eq(back.v2_outfit, "pommes_koch")
	assert_eq(back.v2_form, "gross_schlank")
	var bad_outfit := d.duplicate(true)
	bad_outfit["outfit"] = "raumanzug"
	assert_true(AvatarCheck.clean(bad_outfit).is_empty(), "Unbekanntes Outfit abgelehnt")
	var bad_form := d.duplicate(true)
	bad_form["form"] = "riese"
	assert_true(AvatarCheck.clean(bad_form).is_empty(), "Unbekannte Form abgelehnt")


func test_citizen_body_is_v2() -> void:
	var p := CitizenProfile.new()
	p.skin_tone = NeonPalette.SKIN_TONES[0]
	p.top_color = NeonPalette.CLOTHING[1]
	p.bottom_color = NeonPalette.CLOTHING[2]
	p.hair_color = NeonPalette.HAIR_COLORS[0]
	p.hair_style = CitizenProfile.HairStyle.SHORT
	var body := CitizenBody.new()
	body.setup(p)
	assert_true(body._v2 != null and body._v2.visible, "V2-Bürger sichtbar")
	assert_true(
		body.find_children("*", "MeshInstance3D", false, false).is_empty(), "keine Voxel-Teile"
	)
	body.animate(0.1, 0.2, true)
	body.free()


func test_editor_shows_v2_categories() -> void:
	var editor := AvatarEditor.new(AvatarConfig.new(), "Mira", false)
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor._ready()
	assert_true(editor.panel._tabs.has("outfit"), "Outfit-Kategorie")
	assert_false(editor.panel._tabs.has("oberteil"), "keine Voxel-Kategorie")
	editor._on_option("outfit", "pommes_koch")
	editor._on_option("form", "athletisch")
	assert_eq(editor.config.v2_outfit, "pommes_koch")
	assert_eq(editor.config.v2_form, "athletisch")
	editor.free()


func test_new_game_flow_starts_in_editor() -> void:
	var flow := NewGameFlow.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(flow)
	flow._ready()
	flow.editor._ready()
	assert_true(flow.editor != null and flow.editor.visible, "Editor öffnet sofort")
	flow.free()


## No body form and size makes an avatar taller than V2Rig.MAX_HEIGHT_M; small ones keep their size.
func test_height_is_capped() -> void:
	for form: String in V2Mapping.FORMS:
		var c := AvatarConfig.new()
		c.v2_form = form
		c.height = 1.15
		assert_true(V2Rig.height_m(c) <= V2Rig.MAX_HEIGHT_M + 0.001, "%s zu groß" % form)
	var small := AvatarConfig.new()
	small.height = 1.0
	assert_almost_eq(V2Rig.height_m(small), V2Rig.BASE_HEIGHT_M, 0.001)
