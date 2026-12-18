extends "res://tests/test_case.gd"
## Terrain bar without hover (Steam Deck): the brush name is visible, the focused brush shows
## its name and description, − / + change size and strength once per press, every control
## is a gamepad button.


func _bar() -> TerrainBar:
	var bar := TerrainBar.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(bar)
	if not bar.is_node_ready():  # the unit run may have no running tree (test_build_houses)
		bar._ready()
		bar._mode._ready()
	bar.visible = true
	return bar


func _mode_button(bar: TerrainBar, i: int) -> Button:
	return bar.find_child("Modus%d" % i, true, false) as Button


func test_name_of_chosen_and_focused_brush() -> void:
	var bar := _bar()
	bar.select_mode(TerrainBrush.Mode.PLATEAU)
	bar._mode._build()  # normally deferred
	assert_eq(bar.shown_name(), "Plateau")
	var hang := _mode_button(bar, TerrainBrush.Mode.HANG)
	hang.focus_entered.emit()
	assert_eq(bar.shown_name(), "Hang", "focused brush is named")
	assert_true(bar._status.text.begins_with("Hang:"), "description in the status")
	hang.focus_exited.emit()
	assert_eq(bar.shown_name(), "Plateau", "back to the chosen brush")
	bar.set_status("bereit")
	assert_eq(bar._status.text, "bereit")
	bar.free()


## The "+" right of the slider of [param key].
func _plus(bar: TerrainBar, key: String) -> Button:
	var row := (bar._sliders[key] as HSlider).get_parent()
	return row.get_child(row.get_child_count() - 1) as Button


func test_steppers_change_size_and_strength() -> void:
	var bar := _bar()
	var got: Array = []
	bar.brush_changed.connect(
		func(_m: int, r: float, s: float, _soil: int) -> void: got.append(Vector2(r, s))
	)
	var plus: Array = [_plus(bar, "radius"), _plus(bar, "staerke")]
	(plus[0] as Button).pressed.emit()
	(plus[0] as Button).pressed.emit()  # gamepad A: BuildPad and ui_accept right after
	assert_eq(got.size(), 1, "one press per A")
	bar._press_ms = -100000
	(plus[1] as Button).pressed.emit()
	assert_eq(got.size(), 2)
	assert_almost_eq((got[1] as Vector2).x, 44.0, 0.01, "size + 4")
	assert_almost_eq((got[1] as Vector2).y, 1.1, 0.01, "strength + 0.1")
	assert_almost_eq(float((bar._sliders["radius"] as HSlider).value), 44.0, 0.01, "slider follows")
	bar.free()


func test_every_control_is_a_pad_button() -> void:
	var bar := _bar()
	for i: int in TerrainBrush.NAMES.size():
		assert_true(_mode_button(bar, i) != null, "brush %d is a button" % i)
	var gen := bar.find_child("Generator", true, false) as Button
	assert_true(gen != null and gen.tooltip_text != "", "generator toggle has a name")
	var minus := bar.find_children("*", "Button", true, false).filter(
		func(b: Button) -> bool: return b.text == "−"
	)
	assert_eq(minus.size(), 2, "size and strength have − for the gamepad")
	bar.free()
