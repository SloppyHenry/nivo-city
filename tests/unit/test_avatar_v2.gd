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


## Every head draws the atlas face on its own glass: shared screen material, no extra nodes.
func test_v2_heads_show_the_atlas_face_on_the_glass() -> void:
	var fig := Avatar.new()
	for head: String in V2Mapping.HEADS:
		var cfg := AvatarConfig.new()
		cfg.parts["kopf"] = head
		cfg.expression = "froh"
		fig.apply(cfg)
		var mi: MeshInstance3D = fig._v2_rig.head_mesh
		var screen := _surface(mi.mesh, "bildschirm")
		assert_true(screen >= 0, head + " hat einen Bildschirm")
		assert_eq(
			mi.get_surface_override_material(screen), MonitorFace.material(), head + " Gesicht"
		)
		assert_eq(mi.get_instance_shader_parameter("zelle"), MonitorFace.CELLS.find("froh"), head)
		assert_eq(mi.get_child_count(), 0, head + " ohne Hilfsflächen")
	fig.free()


## UV 0..1 of the glass is an upright, centered 4:3 area that lies fully on the glass.
func test_v2_head_screen_uvs() -> void:
	for head: String in V2Mapping.HEADS:
		var scene := (load(V2Mapping.head_glb(head)) as PackedScene).instantiate()
		var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var arrays := mi.mesh.surface_get_arrays(_surface(mi.mesh, "bildschirm"))
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var left := 0
		var right := 0
		var top := 0
		var bottom := 0
		for i: int in uvs.size():
			left = i if uvs[i].x < uvs[left].x else left
			right = i if uvs[i].x > uvs[right].x else right
			top = i if uvs[i].y < uvs[top].y else top
			bottom = i if uvs[i].y > uvs[bottom].y else bottom
		assert_true(points[right].x > points[left].x, head + " nicht gespiegelt")
		assert_true(points[top].y > points[bottom].y, head + " steht aufrecht")
		assert_true(uvs[left].x < 0.0 and uvs[right].x > 1.0, head + " passt in der Breite")
		assert_true(uvs[top].y < 0.0 and uvs[bottom].y > 1.0, head + " passt in der Höhe")
		assert_almost_eq((uvs[left].x + uvs[right].x) / 2.0, 0.5, 0.01, head + " mittig")
		assert_almost_eq((uvs[top].y + uvs[bottom].y) / 2.0, 0.5, 0.01, head + " mittig hoch")
		var width := (points[right].x - points[left].x) / (uvs[right].x - uvs[left].x)
		var up := points[top] - points[bottom]
		var height := Vector2(up.y, up.z).length() / (uvs[bottom].y - uvs[top].y)
		assert_almost_eq(width / height, 4.0 / 3.0, 0.02, head + " unverzerrt")
		scene.free()


## Headphones must not cost the head its face.
func test_face_survives_headphones() -> void:
	var fig := Avatar.new()
	var cfg := AvatarConfig.new()
	cfg.expression = "cool"
	fig.apply(cfg)
	fig.set_headphones(true)
	var mi: MeshInstance3D = fig._v2_rig.head_mesh
	assert_eq(fig.face._mesh, mi, "Gesicht am Kopf")
	assert_eq(mi.get_instance_shader_parameter("zelle"), MonitorFace.CELLS.find("cool"))
	fig.free()


static func _surface(mesh: Mesh, wanted: String) -> int:
	for i: int in mesh.get_surface_count():
		if V2Materials._surface_name(mesh, i) == wanted:
			return i
	return -1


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
	var head: MeshInstance3D = body._v2._head
	assert_eq(
		head.get_surface_override_material(_surface(head.mesh, "bildschirm")),
		MonitorFace.material(),
		"Passant zeigt das Atlas-Gesicht"
	)
	assert_true(float(head.get_instance_shader_parameter("lidschlag")) > 0.0, "Passant blinzelt")
	CitizenKo.show_on(body, 1.0, true)
	assert_eq(head.get_instance_shader_parameter("bild"), 0.0, "K.O. verdeckt das Gesicht")
	assert_true(head.has_node(CitizenKo.NODE_NAME), "K.O.-Anzeige sitzt am Kopf")
	CitizenKo.show_on(body, 0.0, false)
	assert_eq(head.get_instance_shader_parameter("bild"), 1.0, "Gesicht kommt zurück")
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


## Headphones for music sit on every monitor head besides the own hat ([AvatarHeadphones]).
func test_headphones_fit_every_head_and_keep_the_hat() -> void:
	for head: String in V2Mapping.anker()["koepfe"]:
		var cfg := AvatarConfig.new()
		cfg.parts["kopf"] = head
		cfg.parts["kopfbedeckung"] = "cap"
		var avatar := Avatar.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(avatar)
		avatar.apply(cfg)
		avatar.headphones.wear(true, false)
		var holder := avatar.find_child("HeadHolder", true, false)
		assert_true(holder.has_node("Headphones") and holder.has_node("Hat"), "both on " + head)
		avatar.headphones.wear(false, false)
		assert_false(holder.has_node("Headphones"), "off again on " + head)
		assert_true(holder.has_node("Hat"), "hat stays on " + head)
		avatar.queue_free()
