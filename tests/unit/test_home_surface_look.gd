extends "res://tests/test_case.gd"
## Pixel textures of wallpapers and floors, and the editor's wall cut in a bought apartment,
## whose furnishing hangs on a node of its own at the room centre.


func test_every_look_belongs_to_a_preset_and_has_its_textures() -> void:
	for id: String in HomeSurfaceLook.LOOKS:
		assert_true(HomeFurnishing.SURFACES.has(id), "%s is a preset" % id)
		assert_true(HomeSurfaceLook.texture(id) != null, "%s has a texture" % id)
		var sm := HomeSurfaceLook.floor_material(id, 0.8)
		assert_true(sm.get_shader_parameter("surf_normal") is Texture2D, "%s has relief" % id)
		assert_true(float(sm.get_shader_parameter("surf_tile")) > 0.0, "%s has a tile size" % id)


func test_plain_rug_is_woven_in_its_own_colour() -> void:
	for id: String in HomeSurfaceLook.RUGS:
		var node := HomeFurnishing.instantiate_piece(id)
		var woven := 0
		for n: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			for s: int in mi.mesh.get_surface_count():
				var sm := mi.get_active_material(s) as ShaderMaterial
				if sm != null:
					woven += 1
					var tint: Color = sm.get_shader_parameter("surf_tint")
					assert_true(tint.b > tint.r, "stays blue-grey")
		assert_eq(woven, 1, id)
		node.free()


func test_wall_cut_reaches_outer_and_own_walls_of_a_bought_flat() -> void:
	var room := InteriorRoom.new()
	var floor_node := Node3D.new()
	room.add_child(floor_node)
	room._floor_node = floor_node
	var outer := _wall(floor_node)
	var frame := Node3D.new()
	frame.position = Vector3(4.0, 0.0, 3.0)
	room.add_child(frame)
	var holder := Node3D.new()
	holder.name = "Einrichtung"
	frame.add_child(holder)
	var own := _wall(holder)
	assert_true(HomeFurnishing.holder_of(room) == holder, "found below the frame")
	HomeWallCut.apply(room, Vector2(1.0, 0.0), Vector2(4.0, 3.0), true, frame)
	assert_true(bool(outer.get_shader_parameter("auto_cut")), "outer walls go down")
	assert_eq(outer.get_shader_parameter("cut_half"), Vector2(3.4, 2.4))
	assert_true(bool(own.get_shader_parameter("auto_cut")), "own walls go down too")
	assert_eq(own.get_shader_parameter("cut_half"), Vector2.ONE * HomeWallCut.INNER_REACH)
	HomeFurnishing.apply_wall_cut(room, 0.5, 2.6)
	assert_true(float(own.get_shader_parameter("cut_y")) < 2.0, "manual cut reaches own walls")
	room.free()


static func _wall(parent: Node3D) -> ShaderMaterial:
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	var sm := ShaderMaterial.new()
	sm.shader = HomeWallCut.SHADER
	mi.material_override = sm
	parent.add_child(mi)
	return sm
