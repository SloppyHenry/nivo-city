extends "res://tests/test_case.gd"
## One scheme for all map editor tools: keys ([ToolKeys]), values ([ToolStepper]), modes
## ([ToolModes]), hints ([BuildHelp]) and the picture cards of the green tool.


func _key(code: Key, shift := false, ctrl := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	e.shift_pressed = shift
	e.ctrl_pressed = ctrl
	return e


func test_keys_are_actions() -> void:
	var want := {
		KEY_ENTER: [&"finish", 0],
		KEY_BACKSPACE: [&"back", 0],
		KEY_R: [&"turn", 0],
		KEY_DELETE: [&"delete", 0],
		KEY_N: [&"reroll", 0],
		KEY_F: [&"all", 0],
		KEY_PLUS: [&"size", 1],
		KEY_PAGEDOWN: [&"size", -1],
	}
	for code: Key in want:
		assert_eq(ToolKeys.action(_key(code)), want[code], OS.get_keycode_string(code))
	assert_eq(ToolKeys.action(_key(KEY_R, true)), [&"turn", 1], "fine turn")
	assert_eq(ToolKeys.action(_key(KEY_3, true)), [&"mode", 2])
	assert_eq(ToolKeys.action(_key(KEY_3)), [], "a plain digit chooses the tool")
	assert_eq(ToolKeys.action(_key(KEY_Z, false, true)), [], "Ctrl stays with undo and save")


func test_right_click_finishes() -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = true
	assert_eq(ToolKeys.action(e), [&"finish", 0])
	e.pressed = false
	assert_eq(ToolKeys.action(e), [])


func test_stepper_steps_and_clamps() -> void:
	var s := ToolStepper.new("Radius", 3.0, 5.0, 1.0, 4.0, " m")
	var seen: Array[float] = []
	s.changed.connect(func(v: float) -> void: seen.append(v))
	s.nudge(1)
	s.nudge(1)
	s.nudge(-1)
	assert_eq(seen, [5.0, 5.0, 4.0] as Array[float])
	s.set_value(3.0)
	assert_eq(seen.size(), 3, "set_value stays silent")
	assert_eq(ToolStepper.of(s.slider), s)
	s.free()


func test_modes_pick_one() -> void:
	var m := ToolModes.new(["A", "B", "C"] as Array[String])
	var seen: Array[int] = []
	m.picked.connect(func(i: int) -> void: seen.append(i))
	m.pick(2)
	m.select(1)
	assert_eq(m.mode, 1)
	assert_eq(seen, [2] as Array[int])
	m.free()


func test_every_tool_has_the_same_kind_of_hint() -> void:
	for t: Array in BuildDock.TOOLS:
		var id: StringName = t[0]
		assert_true(BuildHelp.PAD_ACTION.has(id), "%s: gamepad" % id)
		for mode: int in (BuildHelp.STEPS[id] as Array).size():
			var text := BuildHelp.text_of(id, mode)
			assert_true(not text.is_empty(), "%s: keyboard" % id)
			if id != &"select":
				assert_true(text.ends_with("Esc: zurück"), "%s: Esc closes the line" % id)


func test_hints_know_every_mode() -> void:
	var counts := {
		&"street": RoadBar.MODES.size(),
		&"house": HouseBar.HOUSE_MODES.size(),
		&"green": HouseBar.GREEN_MODES.size(),
		&"water": BuildWater.NAMES.size(),
		&"zones": ZoneTool.MODE_NAMES.size(),
		&"metro": MetroBar.NAMES.size(),
		&"demolish": BuildDemolish.NAMES.size(),
	}
	for id: StringName in counts:
		assert_eq((BuildHelp.STEPS[id] as Array).size(), counts[id], str(id))
	assert_eq(int(BuildHelp.MODE_COUNT[&"terrain"]), TerrainModeRow.KEYS.size())


func test_demolish_modes_have_finders() -> void:
	assert_eq(BuildDemolish.FINDERS.size(), BuildDemolish.NAMES.size())
	var targets := DemolishTargets.new()
	for list: Array in BuildDemolish.FINDERS:
		for finder: StringName in list:
			assert_true(targets.has_method("_" + finder), str(finder))


func test_green_cards_have_pictures() -> void:
	var items := BuildDockItems.green_items(true, true)
	var cards := {}
	for key: String in GreeneryCatalog.all_keys():
		var form := ModelForms.form_of(key)
		cards[key if form.is_empty() else form] = true  # one card per form of trees and boards
	assert_eq(items.size(), BuildDockItems.MIX_LABELS.size() + cards.size())
	for it: Dictionary in items:
		assert_true(BuildDockItems.tex(it) != null, "picture for %s" % it["key"])
	for it: Dictionary in BuildDockItems.green_items(true, false):
		assert_true(str(it["key"]).begins_with(BuildDockItems.MIX))
	for it: Dictionary in BuildDockItems.green_items(false, true):
		assert_false(str(it["key"]).begins_with(BuildDockItems.MIX))


## One card per tree form; the row below offers its versions and the card follows the choice.
func test_tree_versions() -> void:
	var row := TreeStyleRow.new()
	var picked: Array[String] = []
	row.style_chosen.connect(func(key: String) -> void: picked.append(key))
	assert_false(row.show_for("baeume/turmbaum_gruen"), "Karte bleibt grün")
	assert_true(row.visible, "Versionen sichtbar")
	var cards := row.find_children("*", "Button", true, false)
	assert_eq(cards.size(), BlockTrees.STYLES.size(), "alle Versionen")
	(cards[-1] as Button).pressed.emit()
	assert_eq(picked, ["baeume/turmbaum_neon_holz"] as Array[String])
	assert_true(row.show_for(picked[0]), "Karte wechselt")
	var trees := BuildDockItems.green_items(false, true, row.chosen).filter(
		func(it: Dictionary) -> bool: return it["kind"] == "Bäume"
	)
	assert_eq(trees.size(), 25, "eine Karte je Form")
	var tower := trees.filter(func(it: Dictionary) -> bool: return it["name"] == "Turmbaum")
	assert_eq(tower.size(), 1)
	for form: String in BlockTrees.NAMES:
		assert_true(BuildingAssets.exists(BlockTrees.first_of(form)), form)
	assert_eq(tower[0]["key"], picked[0], "Karte zeigt die gewählte Version")
	assert_eq(
		BlockTrees.versions("baeume/palme_glatt_hoch").size(), 4, "Palmen nur grün/Schnee/Neon"
	)
	row.show_for("buesche/kugelbusch_s0")
	assert_false(row.visible, "nur bei Bäumen")
	row.free()


func test_every_plant_tab_is_a_chip_and_shows_all_cards() -> void:
	var bar := BuildContextBar.new()
	bar.show_tool(&"green", true, true)
	for tab: String in GreeneryCatalog.tabs():
		assert_true(bar._kinds().has(tab), "%s als Knopf" % tab)
	bar._on_kind("Deko")
	var shown := bar._cards.get_children().filter(
		func(n: Node) -> bool: return not n.is_queued_for_deletion()
	)
	assert_eq(shown.size(), (GreeneryCatalog.tabs()["Deko"] as Array).size(), "alle Deko-Karten")
	bar.free()
