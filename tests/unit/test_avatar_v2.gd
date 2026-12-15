extends "res://tests/test_case.gd"
## Tests for NivopixelV2 (3D-Figuren): mapping, assets, Avatar switching,
## settings persistence, CitizenBody switching, and editor/style picker UI.


func after_each() -> void:
	Settings.data.graphics.figure_style = SettingsOptions.FigureStyle.VOXEL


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


func test_avatar_switches_between_voxel_and_smooth() -> void:
	var fig := Avatar.new()
	var cfg := AvatarConfig.new()
	cfg.parts["kopf"] = "tv"
	cfg.parts["frisur"] = "afro"
	cfg.parts["kopfbedeckung"] = "kopfhoerer"
	cfg.v2_outfit = "suit_m"
	cfg.v2_form = "athletisch"
	cfg.accessories.assign(["rucksack", "aktentasche", "antenne"])
	fig.style_override = SettingsOptions.FigureStyle.SMOOTH
	fig.apply(cfg)
	assert_true(fig._v2_rig != null and fig._v2_rig.visible, "V2Rig aktiv")
	assert_false(fig._rig.visible, "Voxel-Rig versteckt")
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
	fig.style_override = SettingsOptions.FigureStyle.VOXEL
	fig.apply(cfg)
	assert_true(fig._rig.visible, "Zurück zu Voxel")
	assert_false(fig._v2_rig.visible, "V2Rig versteckt")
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


func test_figure_style_setting_persists() -> void:
	var g := GraphicsSettings.new()
	assert_eq(g.figure_style, SettingsOptions.FigureStyle.VOXEL)
	g.figure_style = SettingsOptions.FigureStyle.SMOOTH
	var cfg := ConfigFile.new()
	g.write_to(cfg)
	var loaded := GraphicsSettings.new()
	loaded.read_from(cfg)
	assert_eq(loaded.figure_style, SettingsOptions.FigureStyle.SMOOTH)
	var copy := loaded.duplicate_settings()
	assert_eq(copy.figure_style, SettingsOptions.FigureStyle.SMOOTH)
	loaded.reset()
	assert_eq(loaded.figure_style, SettingsOptions.FigureStyle.VOXEL)
	assert_eq(SettingsOptions.figure_style_label(SettingsOptions.FigureStyle.SMOOTH), "3D-Figuren")


func test_citizen_body_switches_to_smooth() -> void:
	var p := CitizenProfile.new()
	p.skin_tone = NeonPalette.SKIN_TONES[0]
	p.top_color = NeonPalette.CLOTHING[1]
	p.bottom_color = NeonPalette.CLOTHING[2]
	p.hair_color = NeonPalette.HAIR_COLORS[0]
	p.hair_style = CitizenProfile.HairStyle.SHORT
	var body := CitizenBody.new()
	body.setup(p)
	assert_eq(body.get_child_count(), 5, "Standard: 5 Voxel-Teile")
	Settings.data.graphics.figure_style = SettingsOptions.FigureStyle.SMOOTH
	body._apply_style()
	assert_true(body._v2 != null and body._v2.visible, "V2-Bürger sichtbar")
	assert_false(body.upper.visible, "Voxel-Bürger versteckt")
	body.animate(0.1, 0.2, true)
	Settings.data.graphics.figure_style = SettingsOptions.FigureStyle.VOXEL
	body._apply_style()
	assert_true(body.upper.visible, "Voxel-Bürger wieder sichtbar")
	assert_false(body._v2.visible, "V2-Bürger wieder versteckt")
	body.free()


func test_editor_switches_categories_with_style() -> void:
	Settings.data.graphics.figure_style = SettingsOptions.FigureStyle.VOXEL
	var editor := AvatarEditor.new(AvatarConfig.new(), "Mira", false)
	(Engine.get_main_loop() as SceneTree).root.add_child(editor)
	editor._ready()
	assert_false(editor.panel.smooth_mode, "Start im Pixel-Modus")
	assert_eq(editor.preview().active_style(), SettingsOptions.FigureStyle.VOXEL)
	editor.set_figure_style(SettingsOptions.FigureStyle.SMOOTH)
	assert_true(editor.panel.smooth_mode, "Wechsel in 3D-Modus")
	assert_eq(editor.preview().active_style(), SettingsOptions.FigureStyle.SMOOTH)
	editor._on_option("outfit", "pommes_koch")
	editor._on_option("form", "athletisch")
	assert_eq(editor.config.v2_outfit, "pommes_koch")
	assert_eq(editor.config.v2_form, "athletisch")
	editor.set_figure_style(SettingsOptions.FigureStyle.VOXEL)
	assert_false(editor.panel.smooth_mode, "Zurück im Pixel-Modus")
	editor.free()


func test_new_game_flow_starts_with_dual_preview_picker() -> void:
	Settings.data.graphics.figure_style = SettingsOptions.FigureStyle.VOXEL
	var flow := NewGameFlow.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(flow)
	flow._ready()
	flow.style_picker._ready()
	assert_true(flow.style_picker != null and flow.style_picker.visible, "Stil-Wahl aktiv")
	assert_eq(
		flow.style_picker.voxel_stage.avatar.active_style(),
		SettingsOptions.FigureStyle.VOXEL,
		"Linke Vorschau zeigt Voxel"
	)
	assert_eq(
		flow.style_picker.smooth_stage.avatar.active_style(),
		SettingsOptions.FigureStyle.SMOOTH,
		"Rechte Vorschau zeigt 3D-Figur"
	)
	flow.style_picker.selected = SettingsOptions.FigureStyle.SMOOTH
	flow.style_picker.confirm()
	flow.editor._ready()
	assert_eq(Settings.data.graphics.figure_style, SettingsOptions.FigureStyle.SMOOTH)
	assert_true(flow.editor != null and flow.editor.visible, "Editor öffnet nach Stil-Wahl")
	assert_true(flow.editor.panel.smooth_mode, "Editor startet im gewählten 3D-Modus")
	flow.free()
