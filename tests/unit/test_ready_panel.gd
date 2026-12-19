extends "res://tests/test_case.gd"
## "Ready to play?" panel with defect list, jump buttons and budget line.


func _map() -> MapData:
	var m := MapTemplates.create(&"hauptachsen", 1, 11, "Prüfung")
	m.buildings_placed = []
	for i: int in 25:
		m.buildings_placed.append({"key": "haeuser/test", "x": float(i * 4), "z": 20.0, "rot": 0.0})
	return m


func _panel(map: MapData) -> ReadyPanel:
	var p := ReadyPanel.new()
	var s := MapSession.new(map)
	p.session = s
	p.generated_count = 0
	add_child_autofree(p)
	return p


var _root: Node
## For _ready to run, the panel must be in the tree (Node.hold suffices without a scene).
var _hold: Array[Node] = []


func add_child_autofree(p: Node) -> void:
	_root = Node.new()
	_root.name = "TestRoot"
	_hold.append(_root)
	_root.add_child(p)
	# Without a SceneTree _ready doesn't run; but the nodes must exist for tests.
	if p.get_child_count() == 0:
		p.call("_ready")


func test_broken_map_builds_one_control_per_issue() -> void:
	var m := _map()
	m.player_start = {"x": 100.0, "z": 100.0, "rot": 0.0}
	m.nodes.append({"id": 100, "x": 2500.0, "z": 2500.0, "y": 0.0})
	m.nodes.append({"id": 101, "x": 2540.0, "z": 2500.0, "y": 0.0})
	m.segments.append(
		{
			"id": 999,
			"a": 100,
			"b": 101,
			"class": "MAIN",
			"kind": "strasse",
			"name": "Insel",
			"points": []
		}
	)
	var p := _panel(m)
	p.refresh()
	var list := p.get_node("Inhalt/ScrollMaengel/ListeMaengel") as VBoxContainer
	var expected := MapCheck.run(m, 0)
	assert_eq(list.get_child_count(), expected.size())
	assert_true(list.get_child(0).name.begins_with("EintragMangel_"))
	assert_true(p.last_check_ms >= 0.0)


func test_errors_never_block_play() -> void:
	var m := _map()
	m.player_start = {"x": 100.0, "z": 100.0, "rot": 0.0}
	var p := _panel(m)
	p.refresh()
	var btn := p.get_node("Inhalt/BtnZeile/BtnSpielen") as Button
	assert_false(p.playable)
	assert_false(btn.disabled)
	assert_eq(btn.text, "Trotzdem spielen")


func test_choosing_a_finding_marks_it() -> void:
	var m := _map()
	m.player_start = {"x": 100.0, "z": 100.0, "rot": 0.0}
	var p := _panel(m)
	p.refresh()
	var at := -1
	for i: int in p.issues.size():
		if is_finite((p.issues[i]["where"] as Vector2).x):
			at = i
	assert_true(at >= 0)
	var row := p.get_node("Inhalt/ScrollMaengel/ListeMaengel/EintragMangel_%d" % at) as Button
	row.pressed.emit()
	assert_eq(p.selected, at)


func test_clean_map_enables_play_and_shows_budget() -> void:
	var p := _panel(_map())
	p.refresh()
	var btn := p.get_node("Inhalt/BtnZeile/BtnSpielen") as Button
	assert_true(p.playable)
	assert_false(btn.disabled)
	assert_true(str(p.get_node("Inhalt/Budget").text).begins_with("Budget "))
