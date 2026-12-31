extends "res://tests/test_case.gd"
## The wind turbine: the model has every part the game moves, one can get from the door up to the
## roof by hoist and ladders, and the way out of a ladder turns with the nacelle.

const KEY := WindTurbine.KEY


func test_the_model_has_all_parts() -> void:
	var root := (load(BuildingAssets.path(KEY)) as PackedScene).instantiate()
	for part: String in WindTurbine.part_names(KEY):
		assert_eq(root.find_children("*" + part, "MeshInstance3D", true, false).size(), 1, part)
	root.free()


func test_previews_show_it_with_its_rotor() -> void:
	var box := WindTurbineParts.whole(KEY).get_aabb()
	assert_almost_eq(box.end.y, 120.0, 0.5, "bis zur Flügelspitze")
	assert_true(BuildingAssets.near_mesh(KEY).get_aabb().end.y < 80.0, "Turm bleibt für sich")


func test_it_can_be_entered() -> void:
	var entry := InteriorCatalog.load_file().entry(KEY)
	assert_true(bool(entry.get("ganz", false)), "ganz")
	assert_eq((entry.get("tueren", []) as Array).size(), 1, "Tür")
	assert_true(InteriorSites.BY_MAP.has(KEY), "begehbar")


func test_the_ladders_lead_from_the_foot_to_the_roof() -> void:
	var at := 0.25
	for plan: Dictionary in WorksState.layouts()[KEY]["leitern"]:
		var stops: Array = plan["halte"]
		assert_almost_eq(float(stops[0]), at, 0.001, "Leiter beginnt, wo die vorige endet")
		at = float(stops[-1])
	assert_almost_eq(at, WindTurbine.ROOF, 0.001, "bis aufs Dach")


func test_the_top_is_solid_and_takes_a_figure_along() -> void:
	var holder := Node3D.new()
	var p := GlbPlacement.new()
	p.group = "arbeit"
	p.model = "windkraftanlage"
	WindTurbine.hang(holder, [p] as Array[GlbPlacement])
	assert_eq(holder.get_child_count(), 1, "ein Windrad")
	var bodies := holder.find_children("*", "AnimatableBody3D", true, false)
	assert_eq(bodies.size(), 1, "begehbare Gondel")
	assert_eq(bodies[0].get_child_count(), 1, "mit Wänden")
	holder.free()
	assert_true(WindTurbine.ABOARD.has_point(Vector3(1.0, 78.5, 4.0)), "in der Gondel")
	assert_true(WindTurbine.ABOARD.has_point(Vector3(0.0, 82.0, 5.0)), "auf dem Dach")
	assert_false(WindTurbine.ABOARD.has_point(Vector3(0.0, 0.3, 0.0)), "nicht am Fuß")
	assert_false(WindTurbine.ABOARD.has_point(Vector3(4.0, 79.0, 0.0)), "nicht daneben")


## Rain and snow stay out while somebody is inside; the lid itself is never seen.
func test_the_nacelle_has_a_lid_against_rain() -> void:
	var holder := Node3D.new()
	var p := GlbPlacement.new()
	p.group = "arbeit"
	p.model = "windkraftanlage"
	WindTurbine.hang(holder, [p] as Array[GlbPlacement])
	var lids := holder.find_children("Wetterdach", "MeshInstance3D", true, false)
	assert_eq(lids.size(), 1, "ein Wetterdach")
	var lid := lids[0] as MeshInstance3D
	assert_eq(lid.layers, 1 << (SnowShelter.PASS_LAYER - 1), "nur für die Wetterkarte")
	assert_false(lid.visible, "aus, solange niemand drin ist")
	var box := AABB(WindTurbine.LID_AT - WindTurbine.LID * 0.5, WindTurbine.LID)
	var room := WindTurbine.ABOARD
	assert_true(box.position.x < room.position.x and box.end.x > room.end.x, "breit genug")
	assert_true(box.position.z < room.position.z and box.end.z > room.end.z, "lang genug")
	assert_true(box.position.y > WindTurbine.ROOF + SnowShelter.ROOM_LIFT, "über der Decke")
	holder.free()


## The cabinet shows what the levers and the display say.
func test_cabinet_follows_the_turbine() -> void:
	var foot := Node3D.new()
	var top := Node3D.new()
	var screens := WindTurbineScreens.new(foot, top)
	screens.show_cabinet(
		PackedFloat64Array([15.0, 1.25, 7.5]), 0.95, PackedInt32Array([1, 1, 0, 2])
	)
	var look: ShaderMaterial = null
	for n: Node in top.get_children():
		var one := (n as MeshInstance3D).material_override as ShaderMaterial
		if one != null and one.shader == WindTurbineScreens.CABINET:
			look = one
	assert_true(look != null, "cabinet hangs in the nacelle")
	assert_eq(look.get_shader_parameter(&"values"), Vector3(0.5, 0.5, 0.5), "hands")
	assert_eq(look.get_shader_parameter(&"lamps"), Vector4(1, 0, 1, 1), "lamps")
	assert_eq(look.get_shader_parameter(&"knobs"), Vector3(1, 0, 1), "knobs")
	foot.free()
	top.free()
