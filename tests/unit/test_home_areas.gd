extends "res://tests/test_case.gd"
## Floors and ceilings of single rooms and wallpapers of single walls in a bought apartment.

const ADDRESS := "altstadt/haus_a@10,20#2.1"
const MIN_SIZE := Vector2(14.0, 11.0)

var _room: InteriorRoom
var _frame: Node3D
var _furnishing: HomeFurnishing


func before_each() -> void:
	if not HomeRules.available():
		return
	InteriorGeneratedModel.prepare()
	var entry := InteriorFlatModel.entry_for(ADDRESS, MIN_SIZE)
	var model := InteriorFlatModel.for_flat("probe", entry)
	_room = InteriorRoom.new()
	_room.show_floor(model, model.floor_data(0, false))
	var size: Vector3 = model.plan["size"]
	_frame = Node3D.new()
	_frame.position = Vector3(size.x * 0.5, FlatHome.RAISE, size.z * 0.5)
	_room.add_child(_frame)
	_furnishing = HomeFurnishing.new()


func after_each() -> void:
	if _room != null:
		_room.free()
	_room = null


func _state(areas: Dictionary, ceiling: String = "decke_putz") -> Dictionary:
	return {
		"typ": FlatHome.model_of(ADDRESS, MIN_SIZE),
		"wand": "wand_spilunke",
		"boden": "boden_spilunke",
		"decke": ceiling,
		"flaechen": areas,
		"moebel": [],
		"waende":
		[{"uid": "w1", "x0": 0.0, "z0": 1.0, "x1": 2.0, "z1": 1.0, "art": "voll", "tuer": ""}],
	}


static func _sheets(parent: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for n: Node in parent.get_children():
		if n.has_meta(HomeAreas.SHEET):
			out.append(n as MeshInstance3D)
	return out


func test_plain_home_gets_no_sheets() -> void:
	if _room == null:
		return
	_furnishing.apply(_room, _state({}), _frame)
	assert_eq(_sheets(_room.floor_node()).size(), 0)
	assert_eq(_sheets(_room.ceiling_node()).size(), 0)


func test_a_floor_sheet_lies_on_its_room_only() -> void:
	if _room == null:
		return
	var state := _state({"boden:r1": "boden_parkett"})
	_furnishing.apply(_room, state, _frame)
	var sheets := _sheets(_room.floor_node())
	assert_eq(sheets.size(), 1, "one floor")
	var plan := (_room.model as InteriorFlatModel).plan
	var rect: Rect2 = plan["rooms"][1]["rect"]
	var box := sheets[0].mesh.get_aabb()
	assert_true(absf(box.position.y - 0.25) < 0.02, "just above the floor")
	assert_true(rect.grow(0.01).has_point(Vector2(box.position.x, box.position.z)), "inside")
	assert_true(absf(box.size.x * box.size.z - rect.get_area()) < 0.1, "the whole room")
	HomeFurnishing.preview_surfaces(_room, _state({}))
	assert_eq(_sheets(_room.floor_node()).size(), 0, "a preview can take it away")


func test_walls_and_ceilings_get_their_own_sheets() -> void:
	if _room == null:
		return
	var state := _state({"wand:r1:-x": "wand_ziegel", "decke:r0": "decke_putz"}, "decke_holz")
	_furnishing.apply(_room, state, _frame)
	var walls := _sheets(_room.floor_node())
	assert_eq(walls.size(), 1, "one wall")
	assert_true(walls[0].mesh.get_aabb().size.x < 0.01, "flat along x")
	var sm := walls[0].get_surface_override_material(0) as ShaderMaterial
	assert_true(sm.shader == HomeWallCut.SHADER, "goes down with the wall")
	assert_eq(_sheets(_room.ceiling_node()).size(), 1, "one ceiling texture")


func test_both_sides_of_an_own_wall() -> void:
	if _room == null:
		return
	_furnishing.apply(_room, _state({"wand:w1:a": "wand_ziegel", "wand:w1:b": "wand_holz"}), _frame)
	var wall := _furnishing._holder.get_node("Wand_w1")
	var papers := _sheets(wall)
	assert_eq(papers.size(), 2)
	assert_true(papers[0].mesh.get_aabb().position.z < 0.0, "a looks towards -z")
	assert_true(papers[1].mesh.get_aabb().position.z > 0.0, "b towards +z")


func test_pointer_over_the_floor_finds_room_and_nearest_wall() -> void:
	if _room == null:
		return
	var areas := HomeRules.surface_areas(_state({}))
	var rect: Array = areas["raeume"][1]["rects"][0]
	var x := float(rect[0]) + 0.3
	var spot := Vector3(x, 0.05, (float(rect[1]) + float(rect[3])) * 0.5)
	assert_eq(int(HomeAreaPick.room_at(areas, spot)["nr"]), 1)
	assert_eq(str(HomeAreaPick._nearest_wall(areas, spot)["key"]), "wand:r1:-x")
	assert_true(HomeAreaPick.room_at(areas, Vector3(99.0, 0.0, 0.0)).is_empty())
	assert_eq(HomeToolSurface.kind_of("decke_holz"), "decke")
