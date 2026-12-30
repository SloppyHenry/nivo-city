extends "res://tests/test_case.gd"
## Entrances of the houses at night: door leaves ([DoorLeaf]), lamps ([EntranceLamps]), rooms
## behind shop panes ([ShopRooms]).

const SHOP := "altstadt/haus_erker"
const HOME := "altstadt/haus_erker_wohnen"
const BAR := "altstadt/haus_bar"


func test_leaves_get_the_look_of_their_house() -> void:
	for pair: Array in [[SHOP, "wares"], [HOME, "wood"], [BAR, "guests"]]:
		var styles := []
		for part: Dictionary in EntranceDoors.parts(pair[0]):
			if part.has("style"):
				styles.append(part["style"])
				assert_eq((part["mesh"] as Mesh).get_surface_count(), 1)
		assert_true(not styles.is_empty(), "%s: no leaf" % pair[0])
		for style: String in styles:
			assert_eq(style, pair[1], pair[0])


func test_leaf_stands_in_its_doorway() -> void:
	var entrance := BuildingAssets.entrances(HOME)[0]
	for part: Dictionary in EntranceDoors.parts(HOME):
		if not part.has("style"):
			continue
		var xf: Transform3D = part["xf"]
		var off := xf.origin - (entrance["pos"] as Vector3)
		assert_true(off.length() < 1.2, "leaf %s off its entrance" % off)
		assert_true(xf.basis.z.dot(Vector3(entrance["dir"].x, 0.0, entrance["dir"].y)) > 0.99)


func test_every_entrance_has_a_lamp_in_front() -> void:
	var lamps := EntranceLamps.of(SHOP)
	var pos: Vector3 = BuildingAssets.entrances(SHOP)[0]["pos"]
	assert_true(Vector2(lamps.r, lamps.g).distance_to(Vector2(pos.x, pos.z)) < 0.6)
	assert_eq(EntranceLamps.places([]), EntranceLamps.NONE)


func test_only_shops_have_a_room_behind_their_panes() -> void:
	assert_true(_shop_panes(SHOP) > 0, "shop without display")
	assert_eq(_shop_panes(HOME), 0, "home with a display")


func _shop_panes(key: String) -> int:
	var arrays := BuildingAssets.near_mesh(key).surface_get_arrays(0)
	var pane := SurfaceMerger.SHOP_ENERGY / SurfaceMerger.ENERGY_SCALE
	var count := 0
	for c: Color in arrays[Mesh.ARRAY_COLOR] as PackedColorArray:
		count += int(absf(c.a - pane) < 0.004)
	return count
