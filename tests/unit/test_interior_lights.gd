extends "res://tests/test_case.gd"
## Lights of the houses: which are lit ([InteriorLights], [InteriorLightPicker]), how far and
## how strong.

const HOUSE := "altstadt/haus_hoch"
const HIGH := 3.0


func _room(storey: int, x: float, wide := 4.0) -> Dictionary:
	return {
		"typ": "zimmer",
		"etage": storey,
		"x": [x, x + wide],
		"y": [0.0, 4.0],
		"boden_z": storey * HIGH + 0.25
	}


## Rooms side by side on each of [param storeys], every one with a lamp but the last.
func _house(storeys: int, wide: int) -> Array[Dictionary]:
	var rooms := []
	var lamps: Array[Dictionary] = []
	for i: int in storeys * wide:
		var room := _room(i / wide, (i % wide) * 4.2)
		rooms.append(room)
		if i < storeys * wide - 1:
			var at := InteriorLights.room_center(room) + Vector3(0, i / wide * HIGH + 2.5, 0)
			lamps.append({"pos": at, "farbe": Color.WHITE})
	return InteriorLights.plan(lamps, rooms, -1, HIGH)


func _boxes(lights: Array[Dictionary]) -> Array[AABB]:
	var out: Array[AABB] = []
	for l: Dictionary in lights:
		out.append(l[InteriorLights.ROOM])
	return out


func test_every_room_has_its_light_equally_bright_on_all_storeys() -> void:
	var lights := _house(3, 12)
	assert_eq(lights.size(), 36, "a lamp each, a fill light only where there is none")
	assert_true(lights[-1].has(InteriorLights.FILL))
	for l: Dictionary in lights:
		var got := 0.0
		var gives := InteriorLights._shining_in(lights, l[InteriorLights.ROOM])
		for i: int in gives:
			got += gives[i]
		assert_almost_eq(got, InteriorLights.EVEN, 0.1, "own light and that from next door")
		assert_almost_eq(l["weite"], lights[0]["weite"], 0.001)
	assert_eq(InteriorLights.most(lights), 28, "no more lit than before")


func test_the_own_storey_comes_first() -> void:
	var boxes := _boxes(_house(3, 12))
	for storey: int in 3:
		var feet := Vector3(2.0, storey * HIGH + 0.25, -2.0)
		var lit := InteriorLights.nearest(boxes, feet, 12)
		assert_eq(lit[0], storey * 12, "the room of the figure")
		for i: int in lit:
			assert_eq(i / 12, storey, "storey %d" % storey)


func test_lit_lights_stay_until_another_is_clearly_nearer() -> void:
	var boxes := _boxes(_house(1, 4))
	var middle := Vector3(8.3, 0.25, -2.0)
	assert_eq(InteriorLights.nearest(boxes, middle + Vector3.LEFT * 0.4, 1, [2])[0], 2)
	assert_eq(InteriorLights.nearest(boxes, middle + Vector3.RIGHT * 0.4, 1, [1])[0], 1)
	assert_eq(InteriorLights.nearest(boxes, middle + Vector3.LEFT * 1.5, 1, [2])[0], 1)


func test_reach_follows_the_size_of_the_room() -> void:
	var bath := InteriorLights.reach(Vector3(2.5, 3.0, 2.0), 1)
	var hall := InteriorLights.reach(Vector3(26.0, 10.0, 26.0), 4)
	var corridor := InteriorLights.reach(Vector3(24.0, 3.0, 2.0), 2)
	assert_true(bath < 4.5, "a bath does not light the rooms next door")
	assert_true(hall > 10.0, "from the ceiling of a high hall to its floor")
	assert_true(corridor > 6.0, "lamps far apart meet")
	var size := Vector3(4.0, 3.0, 4.0)
	var one := InteriorLights.energy(size, 1, InteriorLights.reach(size, 1))
	var five := InteriorLights.energy(size, 5, InteriorLights.reach(size, 5))
	assert_true(five * 5.0 < one * 2.0, "many lamps in a small room do not blow it out")


func test_apartments_and_venues_keep_their_strength() -> void:
	var lamp: Array[Dictionary] = [{"pos": Vector3(1, 2.5, -1), "farbe": Color.WHITE}]
	var flat := {"etage": 0, "x": [0.0, 4.0], "y": [0.0, 4.0], "boden_z": 0.05}
	var plain := InteriorLights.plan(lamp, [flat], -1, HIGH)
	assert_eq(plain.size(), 2, "lamp and fill light")
	assert_eq(plain[0]["energie"], InteriorLights.LIGHT_ENERGY)
	var venue := InteriorLights.plan(lamp, [_room(0, 0.0, 10.0), _room(1, 0.0)], -1, HIGH, true)
	assert_eq(venue[0]["energie"], InteriorLights.LIGHT_ENERGY)
	assert_eq(venue.size(), 3)


func test_homes_are_marked_for_softer_light() -> void:
	var rooms := [_room(0, 0.0), _room(0, 5.0)]
	rooms[0]["typ"] = "wohnen"
	var lights := InteriorLights.plan([], rooms, -1, HIGH)
	assert_eq(InteriorLights.share(lights[0], true), InteriorLights.HOMELY)
	assert_eq(InteriorLights.share(lights[1], true), InteriorLights.FURNISHED)
	assert_eq(InteriorLights.share(lights[0], false), InteriorLights.EMPTY)
	assert_eq(InteriorLights.share({}, true), 1.0, "lights without a room stay")
	rooms[1]["licht"] = 0.5
	var dimmed := InteriorLights.plan([], rooms, -1, HIGH)
	assert_eq(InteriorLights.share(dimmed[1], true), InteriorLights.FURNISHED * 0.5)


func test_lights_fade_and_never_more_than_allowed() -> void:
	var parent := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(parent)
	var lights: Array[OmniLight3D] = []
	for l: Dictionary in _house(2, 12):
		var light := OmniLight3D.new()
		light.light_energy = 0.8
		parent.add_child(light)
		lights.append(light)
	var picker := InteriorLightPicker.hang(lights, _boxes(_house(2, 12)), 12, parent)
	picker.figure = Vector3(2.0, 0.25, -2.0)
	picker._process(0.016)
	assert_almost_eq(lights[0].light_energy, 0.8, 0.001, "lit at once on arrival")
	assert_false(lights[12].visible)
	picker.figure.y += HIGH
	var last := 0.8
	for i: int in 100:
		picker._process(0.016)
		var lit := lights.filter(func(l: OmniLight3D) -> bool: return l.visible).size()
		assert_true(lit <= 12, "never more than allowed")
		assert_true(absf(lights[0].light_energy - last) < 0.05, "no jump")
		last = lights[0].light_energy
	assert_false(lights[0].visible)
	assert_almost_eq(lights[12].light_energy, 0.8, 0.001)
	assert_true(InteriorLightPicker.hang(lights, _boxes(_house(2, 12)), 24, parent) == null)
	parent.free()


func test_a_house_of_the_city() -> void:
	var scene := load(BuildingAssets.path(HOUSE)) as PackedScene
	var m := InteriorModel.from_scene(HOUSE, scene, InteriorCatalog.load_file().entry(HOUSE))
	var lights: Array = m.floor_data(0, false)["lichter"]
	var boxes: Array[AABB] = []
	for r: Dictionary in m._rooms:
		var box := InteriorLights.room_box(r, m.floor_height)
		boxes.append(box)
		var own := lights.filter(func(l: Dictionary) -> bool: return box.has_point(l["pos"]))
		assert_true(own.size() >= 1, "light in every room")
	assert_true(InteriorLights.most(lights) <= 28)
	var places := lights.map(func(l: Dictionary) -> Vector3: return l["pos"])
	var signs := m._lights.filter(func(l: Dictionary) -> bool: return "_neon" in str(l["name"]))
	assert_true(signs.size() > 0)
	for l: Dictionary in signs:
		assert_false(places.has(l["pos"]), "a sign at the front does not shine inside")
