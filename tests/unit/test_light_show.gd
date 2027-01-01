extends "res://tests/test_case.gd"
## Light show of the clubs ([LightRig], [LightShow]): lamp models, instance buffers, desk and
## the setting against flashing light. The choreography itself is tested in Rust.

const CLUBS: Array[String] = ["nachtleben/techno_club", "nachtleben/grossraumdisco"]


func _title(model: String) -> String:
	var idle := MusicRules.sanitize({})
	var programme: Dictionary = MusicRules.view(idle, 1_790_000_000_000, model)["hintergrund"]
	return programme["laeuft"]["id"]


func _multimesh(rig: LightRig, part: String) -> MultiMesh:
	return (rig.get_node(part) as MultiMeshInstance3D).multimesh


func test_clubs_have_lamps_and_pubs_have_none() -> void:
	for model: String in CLUBS:
		var rig := LightRig.of(model, 1)
		assert_true(rig != null, model)
		for part: String in ["fuss", "buegel", "kopf", "linse"]:
			assert_true(rig.has_node("moving_head_beam_" + part), model + " " + part)
		rig.free()
	assert_true(LightRig.of("nachtleben/brauhaus", 1) == null)


func test_lamp_models_bring_vertex_colors_and_beam_angles() -> void:
	for kind: String in ["moving_head_beam", "moving_head_wash", "laser", "led_bar", "strobo"]:
		var root := (load(LightRig.MODEL % kind) as PackedScene).instantiate() as Node3D
		var joints := LightRig._joints(root)
		assert_true(float(joints["strahl_grad"]) > 0.0 and joints.has("linse"), kind)
		var base := GlbMeta.find_part(root, "_fuss") as MeshInstance3D
		var mat := base.mesh.surface_get_material(0) as BaseMaterial3D
		assert_true(mat.vertex_color_use_as_albedo, kind + " colored per vertex")
		root.free()


func test_show_fills_all_buffers() -> void:
	for model: String in CLUBS:
		var rig := LightRig.of(model, 1)
		var scenes := {}
		for k: int in 60:
			scenes[rig.show_moment(_title(model), k * 2500, false, 3)] = true
		assert_true(scenes.size() >= 3, "%s: %s" % [model, scenes.keys()])
		assert_true(_multimesh(rig, "Kegel").instance_count >= 14, model)
		assert_eq(_multimesh(rig, "Laser").instance_count, 36, model)
		var lamps := rig.find_children("*", "OmniLight3D", true, false)
		assert_true(lamps.size() <= 4, model + ": few real lights")
		for l: OmniLight3D in lamps:
			assert_false(l.shadow_enabled)
		rig.free()


## The mirror ball hangs in the disco only and turns the same for everybody.
func test_disco_ball_turns() -> void:
	var rig := LightRig.of(CLUBS[1], 1)
	assert_eq(rig._balls.size(), 1)
	rig.show_moment(_title(CLUBS[1]), 0, false, 3)
	var start := rig._balls[0]._ball.rotation.y
	rig.show_moment(_title(CLUBS[1]), 10_000, false, 3)
	assert_almost_eq(rig._balls[0]._ball.rotation.y - start, TAU * 0.25, 0.01)
	rig.free()
	var other := LightRig.of(CLUBS[0], 1)
	assert_eq(other._balls.size(), 0)
	other.free()


## The live stage brings its lamps in the model alone.
func test_live_stage_has_lamps() -> void:
	var rig := LightRig.of("nachtleben/livemusik", 1)
	assert_true(rig != null and rig.has_node("par_kopf"))
	var scene := rig.show_moment(_title("nachtleben/livemusik"), 20_000, false, 3)
	assert_false(scene.is_empty())
	rig.free()


func test_same_moment_looks_the_same_for_everybody() -> void:
	var a := LightRig.of(CLUBS[0], 5)
	var b := LightRig.of(CLUBS[0], 5)
	for rig: LightRig in [a, b]:
		rig.show_moment(_title(CLUBS[0]), 61_234, false, 3)
	assert_eq(_multimesh(a, "Kegel").buffer, _multimesh(b, "Kegel").buffer)
	a.free()
	b.free()


func test_low_quality_drops_spots_and_real_lights() -> void:
	var rig := LightRig.of(CLUBS[0], 1)
	rig.show_moment(_title(CLUBS[0]), 30_000, false, SettingsOptions.Quality.LOW)
	assert_false((rig.get_node("Flecken") as Node3D).visible)
	assert_eq(rig.find_children("*", "OmniLight3D", true, false).size(), 0)
	rig.free()


func test_desk_overrides_the_show() -> void:
	var rig := LightRig.of(CLUBS[0], 1)
	rig.set_desk('{"blackout": true}')
	assert_eq(rig.show_moment(_title(CLUBS[0]), 30_000, false, 3), "Blackout")
	rig.set_desk('{"szene": "drop"}')
	assert_eq(rig.show_moment(_title(CLUBS[0]), 30_000, false, 3), "Drop")
	rig.free()


func test_flashing_is_allowed_by_default_and_survives_saving() -> void:
	var data := SettingsData.new()
	assert_false(data.display.reduce_flashing)
	data.display.reduce_flashing = true
	var cfg := data.to_config()
	var other := DisplaySettings.new()
	other.read_from(cfg)
	assert_true(other.reduce_flashing)
	assert_true(data.display.duplicate_settings().reduce_flashing)


func test_led_walls_show_all_layers_and_fade_slowly() -> void:
	for picture: String in LedWall.PICTURES:
		if picture.begins_with(LedWall.FILM):
			assert_true(ResourceLoader.exists(LedWall.FILM_PATH % picture), picture)
			continue
		for layer: String in ["1_grund", "2_muster"]:
			assert_true(ResourceLoader.exists(LedWall.PATH % [picture, layer]), picture)
	for model: String in CLUBS:
		var rig := LightRig.of(model, 1)
		assert_true(rig._walls.size() >= 1, model)
		var wall := rig._walls[0]
		rig.show_moment(_title(model), 30_000, false, 0)
		assert_true(wall._bright <= 0.081, "%s: fades in, %f" % [model, wall._bright])
		assert_true(wall._mat.get_shader_parameter(&"ground") is Texture2D, model)
		rig.free()
