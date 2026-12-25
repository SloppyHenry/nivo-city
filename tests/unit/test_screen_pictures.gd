extends "res://tests/test_case.gd"
## Screens show a programme of their own and go dark when switched off.

const SETS: Array[String] = ["fernseher_billig", "fernseher_solide", "fernseher_luxus"]


func test_a_set_without_a_screen_part_goes_dark() -> void:
	for teil: String in SETS:
		var node := HomeFurnishing.instantiate_piece(teil)
		HomeUseLook.show(node, "fernseher", false)
		assert_eq(_shown(node, true), 1, teil + " is dark")
		HomeUseLook.show(node, "fernseher", true)
		assert_eq(_shown(node, false), 1, teil + " shows its programme")
		assert_true(node.get_node_or_null(HomeUseLook.SCREEN) == null, "no plain glowing plate")
		node.free()


func test_houses_show_the_same_programme() -> void:
	for teil: String in ["fernseher_wand_luxus", "pc_monitor_standard"]:
		var piece := load(InteriorPiece.path(teil)) as InteriorPiece
		var found := false
		for mesh: ArrayMesh in piece.extras:
			var mat := mesh.surface_get_material(0)
			found = found or mat.resource_name.begins_with(HomeUseLook.PROGRAMME)
		assert_true(found, teil)


## Screens of [param node] that are dark ([param dark]) or show their picture.
static func _shown(node: Node, dark: bool) -> int:
	var count := 0
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s: int in mi.mesh.get_surface_count():
			var own := mi.mesh.surface_get_material(s)
			if own != null and own.resource_name.begins_with(HomeUseLook.PROGRAMME):
				count += int((mi.get_surface_override_material(s) != null) == dark)
	return count
