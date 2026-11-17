extends "res://tests/test_case.gd"
## Tests für PlantMotion und PlantMaterial (A2.1) sowie die globalen
## Shader-Parameter in project.godot.

## Toleranz beim Radius-Vergleich.
const EPS: float = 0.01


## plant_wind und plant_touch_0..7 sind als shader_globals deklariert.
func test_shader_globals_declared() -> void:
	assert_true(ProjectSettings.has_setting("shader_globals/plant_wind"), "plant_wind deklariert")
	for i: int in PlantMotion.MAX_TOUCHERS:
		var key: String = "shader_globals/plant_touch_%d" % i
		assert_true(ProjectSettings.has_setting(key), "%s deklariert" % key)


## Es gibt weiterhin genau drei Autoloads (kein neuer für die Pflanzen).
func test_no_new_autoload() -> void:
	var autoloads: Array[String] = []
	for prop: Dictionary in ProjectSettings.get_property_list():
		var name: String = prop.get("name", "")
		if name.begins_with("autoload/"):
			autoloads.append(name.trim_prefix("autoload/"))
	autoloads.sort()
	assert_eq(autoloads, ["EventBus", "SceneRouter", "Settings"], "genau drei Autoloads")


## Berührer füllen die Slots bis acht und werden darüber ignoriert.
func test_touch_slots_fill_and_empty() -> void:
	var motion := PlantMotion.new()
	motion._ready()
	var bodies: Array[Node3D] = []
	for i: int in PlantMotion.MAX_TOUCHERS + 2:
		var b := Node3D.new()
		b.position = Vector3(float(i), 0.0, 0.0)
		bodies.append(b)
		motion.register(b, 1.2)
	assert_eq(motion.toucher_count(), PlantMotion.MAX_TOUCHERS, "höchstens acht Berührer")
	for b: Node3D in bodies:
		motion.unregister(b)
	assert_eq(motion.toucher_count(), 0, "alle abgemeldet")
	bodies[0].free()
	for b: Node3D in bodies:
		if is_instance_valid(b):
			b.free()


## Die Spur folgt dem Körper und federt nach dem Abmelden auf 0 zurück.
func test_trail_follows_and_springs_back() -> void:
	var motion := PlantMotion.new()
	motion._ready()
	var b := Node3D.new()
	b.position = Vector3(5.0, 0.0, 7.0)
	motion.register(b, 1.2)
	for i: int in 10:
		motion._process(0.1)
	var t: Vector4 = motion.trail(0)
	assert_almost_eq(t.x, 5.0, EPS, "Spur-x folgt dem Körper")
	assert_almost_eq(t.z, 7.0, EPS, "Spur-z folgt dem Körper")
	assert_almost_eq(t.w, 1.2, EPS, "Spur-Radius = angemeldeter Radius")
	motion.unregister(b)
	for i: int in 10:
		motion._process(0.1)
	assert_almost_eq(motion.trail(0).w, 0.0, EPS, "Radius nach 0.6 s zurückgefedert")
	motion.free()
	b.free()


## PlantMaterial.apply übernimmt Albedo und Emission in den Wind-Shader.
func test_apply_keeps_emission() -> void:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.name = "tuft_gras"
	var box := BoxMesh.new()
	mi.mesh = box
	var old := StandardMaterial3D.new()
	old.albedo_color = NeonPalette.GRASS
	old.emission_enabled = true
	old.emission = NeonPalette.WINDOW_MAGENTA
	old.emission_energy_multiplier = 2.0
	box.surface_set_material(0, old)
	root.add_child(mi)
	PlantMaterial.apply(root)
	var mat: Material = mi.get_surface_override_material(0)
	assert_true(mat is ShaderMaterial, "Override ist ShaderMaterial")
	var sm: ShaderMaterial = mat as ShaderMaterial
	assert_eq(sm.shader, PlantMaterial.SHADER, "Wind-Shader gesetzt")
	assert_eq(
		sm.get_shader_parameter(&"emission"), NeonPalette.WINDOW_MAGENTA, "Emission übernommen"
	)
	assert_eq(sm.get_shader_parameter(&"emission_energy"), 2.0, "Emissionsenergie übernommen")
	assert_eq(sm.get_shader_parameter(&"albedo"), NeonPalette.GRASS, "Albedo übernommen")
	assert_eq(sm.get_shader_parameter(&"wind_factor"), 1.0, "Wind-Faktor für _gras")
	root.free()


## Nicht biegsame Meshes bleiben unverändert; extras liefern biege_hoehe_m.
func test_apply_uses_extras_and_skips_rigid() -> void:
	var root := Node3D.new()
	var trunk := MeshInstance3D.new()
	trunk.name = "stamm"
	trunk.mesh = BoxMesh.new()
	root.add_child(trunk)
	var crown := MeshInstance3D.new()
	crown.name = "tree_krone"
	crown.mesh = BoxMesh.new()
	crown.set_meta("extras", {"biege_hoehe_m": 2.5, "steifheit": 0.5})
	root.add_child(crown)
	PlantMaterial.apply(root)
	assert_true(trunk.get_surface_override_material(0) == null, "Stamm bleibt ohne Override")
	var sm: ShaderMaterial = crown.get_surface_override_material(0) as ShaderMaterial
	assert_true(sm != null, "Krone bekommt Wind-Shader")
	assert_eq(sm.get_shader_parameter(&"bend_height"), 2.5, "biege_hoehe_m aus extras")
	assert_eq(sm.get_shader_parameter(&"stiffness"), 0.5, "steifheit aus extras")
	assert_eq(sm.get_shader_parameter(&"wind_factor"), 0.3, "Krone gedämpft")
	root.free()
