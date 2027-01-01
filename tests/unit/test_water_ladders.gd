extends "res://tests/test_case.gd"
## Ladders on quay walls ([WaterLadders]): placing, saving, removing, climbing ([WorksLadder]).

const KRONE := 5.0

var tree := Engine.get_main_loop() as SceneTree


func after_each() -> void:
	WaterQuery.reset()


## Flat land at 2 m with sea from x = 104 on behind a quay wall of [constant KRONE].
func _harbour() -> HeightField:
	var f := HeightField.create(Rect2(0, 0, 256, 256))
	for r: int in f.rows:
		for c: int in f.cols:
			var sea := f.center_of(c, r).x > 104.0
			f.heights[f.idx(c, r)] = -6.0 if sea else 2.0
			f.water[f.idx(c, r)] = 1 if sea else 0
	var line := PackedVector2Array([Vector2(104, 20), Vector2(104, 230)])
	f.waters.add_work(WorksBuild.wall(f, "kai", line, KRONE))
	WaterQuery.use_field(f)
	return f


func test_finds_the_edge_and_faces_the_water() -> void:
	_harbour()
	for p: Vector2 in [Vector2(101, 120), Vector2(107, 120)]:
		var l := WaterLadders.place(p)
		assert_false(l.is_empty(), "Kante bei %s" % p)
		if l.is_empty():
			return
		assert_almost_eq(l["at"].x, 104.0, 0.6, "an der Kante")
		assert_almost_eq(l["at"].y, 120.0, 0.6, "gerade voraus")
		assert_almost_eq(sin(l["yaw"]), 1.0, 0.05, "schaut zum Wasser")
		assert_almost_eq(l["krone"] - l["pegel"], KRONE, 0.6, "so hoch wie die Mauer")
	assert_true(WaterLadders.place(Vector2(40, 120)).is_empty(), "mitten an Land")


func test_saved_loaded_and_removed() -> void:
	var f := _harbour()
	f.waters.add_ladder(WaterLadders.place(Vector2(101, 120)))
	var data := TerrainCodec.encode(f)
	var g := TerrainCodec.decode(JSON.parse_string(JSON.stringify(data)))
	assert_eq(g.waters.works.ladders.size(), 1, "geladen")
	assert_almost_eq(g.waters.works.ladders[0]["krone"], f.waters.works.ladders[0]["krone"], 0.01)
	assert_eq(f.waters.find_near(f, Vector2(104, 121), 10.0)["name"], "Leiter")
	assert_true(f.waters.remove_near(f, Vector2(104, 121), 10.0))
	assert_eq(f.waters.works.ladders.size(), 0)
	assert_eq(f.waters.works.list.size(), 1, "die Mauer bleibt")
	assert_false(TerrainCodec.encode(f)["wasserbau"].has("leitern"), "ohne Leitern kein Schlüssel")
	data["wasserbau"]["leitern"] = [[1, 2, 3]]
	assert_true(TerrainCodec.decode(data) == null, "kaputte Leiter abgelehnt")


func test_shown_and_known_as_a_way_out() -> void:
	var f := _harbour()
	var before := WaterQuery.ways_out().size()
	f.waters.add_ladder(WaterLadders.place(Vector2(101, 60)))
	WaterQuery.native()
	assert_eq(WaterQuery.ways_out().size(), before + 1, "Ausstieg fuer Passanten")
	var bars := WaterLadderMesh.bars(f.waters.works.ladders)
	var box := bars[0].commit().get_aabb()
	assert_true(box.position.y < WaterQuery.at(Vector2(107, 60)).level - 1.0, "reicht ins Wasser")
	assert_true(box.end.y > KRONE, "Griffe ueber der Kante")


func test_climbs_out_of_the_water_and_back() -> void:
	var f := _harbour()
	f.waters.add_ladder(WaterLadders.place(Vector2(101, 120)))
	WaterQuery.native()
	var modes := PlayerModeSwitch.new()
	modes.mode = PlayerModeSwitch.Mode.FUSS
	var avatar := AvatarController.new()
	tree.root.add_child(avatar)
	avatar.set_physics_process(false)
	modes.avatar = avatar
	var level := WaterQuery.at(Vector2(107, 120)).level
	var ladder := WorksLadder.new()
	ladder.modes = modes
	tree.root.add_child(ladder)
	ladder.set_physics_process(false)
	avatar.global_position = Vector3(104.7, level - AvatarSwim.FLOAT, 120)
	ladder._physics_process(0.2)
	assert_eq(ladder.verb(), "Leiter hochsteigen", "aus dem Wasser")
	ladder.take_hold()
	assert_true(avatar.swim.held and not avatar.swim.in_water())
	Input.action_press("move_forward")
	for i: int in 600:
		ladder._physics_process(1.0 / 60.0)
		if not ladder._climbing:
			break
	Input.action_release("move_forward")
	assert_false(ladder._climbing, "oben losgelassen")
	assert_false(avatar.swim.held)
	assert_almost_eq(avatar.global_position.y, KRONE, 0.6, "steht oben")
	assert_false(WaterQuery.at(avatar.global_position).wet(), "auf dem Kai")
	ladder._physics_process(0.2)
	assert_eq(ladder.verb(), "Auf die Leiter steigen", "von oben")
	ladder.take_hold()
	Input.action_press("move_back")
	for i: int in 600:
		ladder._physics_process(1.0 / 60.0)
		if not ladder._climbing:
			break
	Input.action_release("move_back")
	assert_true(avatar.swim.is_swimming(), "schwimmt wieder")
	assert_almost_eq(avatar.global_position.y, level - AvatarSwim.FLOAT, 0.1)
	ladder.free()
	avatar.free()
	modes.free()
