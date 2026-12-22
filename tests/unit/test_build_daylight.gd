extends "res://tests/test_case.gd"
## Working light of the map editor: switching and the complete way back to the game light.


func _material(gain: Variant) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/world/terrain/terrain.gdshader") as Shader
	if gain != null:
		mat.set_shader_parameter(&"gain", gain)
	return mat


func test_tweaks_restore_values_and_unset_ones() -> void:
	var set_one := _material(1.5)
	var unset := _material(null)
	var tweaks := ShaderTweaks.new()
	tweaks.add(set_one, &"gain", 9.0)
	tweaks.add(unset, &"gain", 9.0)
	tweaks.apply(true)
	tweaks.apply(true)
	assert_eq(set_one.get_shader_parameter(&"gain"), 9.0)
	assert_eq(unset.get_shader_parameter(&"gain"), 9.0)
	tweaks.apply(false)
	assert_eq(set_one.get_shader_parameter(&"gain"), 1.5)
	assert_true(unset.get_shader_parameter(&"gain") == null, "back to the shader default")


func test_light_switches_camera_sun_and_ground_and_back() -> void:
	var was := BuildDaylight.work_light
	var cam := Camera3D.new()
	var scene := Node3D.new()
	var visuals := BuildVisuals.new()
	visuals.far_streets = FarStreets.new()
	visuals.overlay = GroundOverlay.new()
	visuals.overlay.material_override = ShaderMaterial.new()
	var view := TerrainView.new()
	var light := BuildDaylight.new()
	light.setup(cam, scene)
	light.add_ground(view, null, visuals)
	var sun := scene.get_node("Arbeitslicht") as DirectionalLight3D
	assert_false(sun.visible)
	BuildDaylight.work_light = true
	light.set_on(true)
	assert_true(cam.environment != null and sun.visible)
	assert_true(view.materials()[0].get_shader_parameter(&"gain") != null)
	light.toggle()
	assert_false(BuildDaylight.work_light)
	assert_true(cam.environment == null and not sun.visible and not light.on)
	assert_true(view.materials()[0].get_shader_parameter(&"gain") == null)
	light.toggle()
	assert_true(light.on and cam.environment != null)
	BuildDaylight.work_light = was
	for n: Node in [cam, scene, visuals.overlay, visuals.far_streets, view]:
		n.free()


func test_empty_map_gets_all_street_materials() -> void:
	var own := StandardMaterial3D.new()
	var have := {"Gehweg": own}
	RoadLooks.fill(have)
	assert_true(have["Gehweg"] == own, "materials of the city stay")
	for label: String in ["Asphalt", "Pflaster", "Kantstein", "MarkierungWeiss", "Gleis_rail"]:
		assert_true(have.get(label) is Material, label)


func test_lift_curve_brightens_ground_and_spares_facades() -> void:
	var tex := BuildDaylight.lift_curve() as GradientTexture1D
	assert_true(tex.gradient.sample(0.1).r > 0.25)
	assert_true(tex.gradient.sample(0.7).r < 0.8)
	assert_almost_eq(tex.gradient.sample(0.0).r, 0.0, 0.001)
