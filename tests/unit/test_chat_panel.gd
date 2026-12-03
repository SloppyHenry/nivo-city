extends "res://tests/test_case.gd"
## G1e D3: Chat-Anzeige und Eingabe im Spiel.

var _panel: ChatPanel


func before_each() -> void:
	_panel = ChatPanel.new()
	_tree().root.add_child(_panel)


func after_each() -> void:
	_panel.free()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func test_lines_are_limited_and_removable() -> void:
	for i in ChatPanel.MAX_LINES + 3:
		_panel.add_line(i, "Anna", "Hallo %d" % i)
	var lines := _panel.get_child(0)
	assert_eq(lines.get_child_count(), ChatPanel.MAX_LINES)
	_panel.remove_line(ChatPanel.MAX_LINES + 2)
	assert_eq(lines.get_child_count(), ChatPanel.MAX_LINES - 1)


func test_submit_sends_clean_text_and_closes() -> void:
	var got: Array[String] = []
	_panel.submitted.connect(func(t: String) -> void: got.append(t))
	_panel.open()
	assert_true(_panel.is_typing())
	_panel._on_submit("  Hi\tdu  ")
	assert_false(_panel.is_typing())
	assert_eq(got, ["Hidu"] as Array[String])
	_panel._on_submit("   ")
	assert_eq(got.size(), 1)


func test_open_input_counts_as_menu() -> void:
	var edit := _panel.get_child(1) as LineEdit
	assert_true(edit.is_in_group(MouseCapture.OVERLAY_GROUP))
	_panel.open()
	assert_true(edit.visible)
	_panel.close()
	assert_false(edit.visible)
