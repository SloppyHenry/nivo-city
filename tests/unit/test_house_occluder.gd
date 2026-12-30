extends "res://tests/test_case.gd"
## Occluders of the city houses: solid cores, left out where someone looks into a house.

const KEY := "test/house"

var _nodes: Array[Node] = []


func before_each() -> void:
	HouseOccluder._open.clear()  # rooms of other tests were freed outside the tree
	BuildingAssets._cache[KEY] = {
		"cores": PackedVector3Array([Vector3(-4, 0, -3), Vector3(4, 9, 3)])
	}


func after_each() -> void:
	BuildingAssets._cache.erase(KEY)
	for n: Node in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


func _add(node: Node) -> Node:
	_nodes.append(node)
	return node


func _stack() -> HouseOccluder:
	var xfs: Array[Transform3D] = [
		Transform3D(Basis(), Vector3.ZERO), Transform3D(Basis(), Vector3(40, 2, 0))
	]
	return _add(HouseOccluder.of("a", KEY, xfs)) as HouseOccluder


func _corners(node: HouseOccluder) -> PackedVector3Array:
	if node.occluder == null:
		return PackedVector3Array()
	return (node.occluder as ArrayOccluder3D).vertices


func test_every_house_hides_what_is_behind() -> void:
	var node := _stack()
	assert_eq(_corners(node).size(), 16)
	assert_true(_corners(node).has(Vector3(44, 11, 3)))


func test_house_someone_looks_into_is_left_out() -> void:
	var node := _stack()
	var room := _add(Node3D.new())
	var area := AABB(Vector3(-2, 0, -2), Vector3(4, 4, 4))
	HouseOccluder.open(room, area)
	HouseOccluder.open(room, area)
	assert_eq(_corners(node).size(), 8)
	assert_false(_corners(node).has(Vector3(4, 9, 3)))
	assert_eq(_corners(_stack()).size(), 8, "a rebuilt stack knows the open house")
	HouseOccluder.close(room)
	assert_eq(_corners(node).size(), 16)


func test_whoever_is_gone_keeps_no_house_open() -> void:
	var room := Node3D.new()  # never in the tree, so it does not leave it either
	HouseOccluder.open(room, AABB(Vector3(-2, 0, -2), Vector3(4, 4, 4)))
	assert_eq(_corners(_stack()).size(), 8)
	room.free()
	assert_eq(_corners(_stack()).size(), 16)


func test_all_open_leaves_nothing() -> void:
	var node := _stack()
	var who := RefCounted.new()
	HouseOccluder.open(who, AABB(Vector3(-50, 0, -50), Vector3(200, 20, 100)))
	assert_true(node.occluder == null)
	HouseOccluder.close(who)
	assert_eq(_corners(node).size(), 16)


func test_no_cores_no_occluder() -> void:
	BuildingAssets._cache[KEY] = {}
	assert_true(HouseOccluder.of("a", KEY, [] as Array[Transform3D]) == null)


func test_cores_of_real_houses_stay_inside() -> void:
	var with := 0
	var houses := 0
	for key: String in BuildingMeta.keys():
		var box := BuildingAssets.aabb(key)
		if minf(box.size.x, minf(box.size.y, box.size.z)) < 6.0 or BuildingBatch.is_plant(key):
			continue
		houses += 1
		var cores := BuildingAssets.cores(key)
		with += int(not cores.is_empty())
		var shell := BuildingAssets.near_mesh(key).get_aabb()
		for c: Vector3 in cores:
			c.y = maxf(c.y, shell.position.y)  # what lies below the ground hides nothing
			assert_true(shell.grow(0.01).has_point(c), "%s: %s outside %s" % [key, c, shell])
	print("houses with cores: %d of %d" % [with, houses])
	assert_true(with > houses / 2, "only %d of %d houses have cores" % [with, houses])


func test_small_models_get_none() -> void:
	var small := BoxMesh.new()
	small.size = Vector3(2, 12, 10)
	assert_true(HouseOccluder.bake(small, PackedVector3Array(), small).is_empty())


func test_door_leaves_close_the_shell() -> void:
	var root := _add(Node3D.new()) as Node3D
	for part: String in ["wand", "a_tuer_laden", "innen_innen"]:
		var mi := MeshInstance3D.new()
		mi.name = part
		mi.mesh = BoxMesh.new()
		mi.position = Vector3(5, 0, 0)
		root.add_child(mi)
	var got := HouseOccluder.door_corners(root, BuildingAssets.LEAVES, BuildingAssets.SKIP)
	assert_eq(got.size(), 36, "only the door leaf, two triangles per side")
	for c: Vector3 in got:
		assert_true(AABB(Vector3(4.4, -0.6, -0.6), Vector3.ONE * 1.2).has_point(c), str(c))


func test_house_hides_until_someone_is_inside() -> void:
	var node := _stack()
	var room := _add(InteriorRoom.new(true)) as InteriorRoom
	var part := MeshInstance3D.new()
	room.add_child(part)
	room.model = InteriorModel.new()
	room.model.bounds = AABB(Vector3(-5, 0, -4), Vector3(10, 10, 8))
	room.show_shell(false)
	assert_eq(_corners(node).size(), 16, "closed from outside")
	assert_true(part.ignore_occlusion_culling, "the interior shows through the door")
	room.show_shell(true)
	assert_eq(_corners(node).size(), 8, "open while someone is inside")
	room.show_shell(false)
	assert_eq(_corners(node).size(), 16)


## A wall of 4 × 3 m with material [param mat], as [method InteriorMesh.surfaces] gives it.
func _wall(mat: Material) -> Array:
	var quad := QuadMesh.new()
	quad.size = Vector2(4, 3)
	return [quad.get_mesh_arrays(), mat]


func test_room_walls_hide_but_panes_and_doors_do_not() -> void:
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var lit := StandardMaterial3D.new()
	lit.resource_name = "vx_glaslicht_ffd28a"
	var solid := [[_wall(StandardMaterial3D.new()), _wall(glass), _wall(lit)]]
	assert_eq(RoomOccluder.walls(solid, []).size(), 6, "only the wall")
	var small := QuadMesh.new()
	small.size = Vector2.ONE * 0.3
	assert_true(RoomOccluder.walls([[[small.get_mesh_arrays(), null]]], []).is_empty())
	var door := {"pos": Vector3(0.6, -1.5, 0), "richtung": Vector3.BACK}
	assert_true(RoomOccluder.walls(solid, [door]).size() < 6, "open at the door")


func test_room_walls_hide_only_from_inside() -> void:
	var room := _add(InteriorRoom.new(true)) as InteriorRoom
	room.model = InteriorModel.new()
	room.model.bounds = AABB(Vector3(-5, 0, -4), Vector3(10, 10, 8))
	room._walls = RoomOccluder.hang(PackedVector3Array(), room)
	room.show_shell(false)
	assert_false(room._walls.visible)
	room.show_shell(true)
	assert_true(room._walls.visible)


## The control room of the power plant: its wall of instruments, core picture and ceiling hide
## the windows and the city behind them.
func test_built_in_walls_hide_what_is_behind() -> void:
	var piece := InteriorPiece.new()
	var wall := _wall(null)
	piece.near = ArrayMesh.new()
	piece.near.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, wall[0] as Array)
	var there := Transform3D(Basis.IDENTITY, Vector3(9, 0, 0))
	var got := RoomOccluder.of_piece(piece, [Transform3D.IDENTITY, there])
	assert_eq(got.size(), 12, "the wall at both places")
	assert_true(got[6].is_equal_approx(got[0] + there.origin))
	for part: String in ["kw_warte_wand_a", "kw_warte_stab", "kw_warte_kern", "kw_warte_decke"]:
		var real := load(InteriorPiece.path(part)) as InteriorPiece
		var hidden := RoomOccluder.of_piece(real, [Transform3D.IDENTITY])
		assert_true(hidden.size() >= 36, "%s: %d" % [part, hidden.size()])
