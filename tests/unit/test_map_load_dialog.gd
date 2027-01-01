extends "res://tests/test_case.gd"
## The map menu loads without a question unless there are unsaved changes; the editor's start
## view offers the autosave after an unclean close as its own entry.

var _menu: MapMenu
var _loaded: Array[String] = []
var _nodes: Array[Node] = []


func before_each() -> void:
	_loaded = []
	_menu = MapMenu.new()
	_menu.session = MapSession.new(MapData.new())
	_menu.load_requested.connect(func(id: String) -> void: _loaded.append(id))
	_build(_menu)
	_menu._load._ready()


func after_each() -> void:
	for n: Node in _nodes:
		n.free()
	_nodes.clear()


func test_clean_map_loads_at_once() -> void:
	_menu._open_map(&"laden", "x")
	assert_eq(_loaded, ["x"] as Array[String])
	assert_false(_dialog().visible)


func test_dirty_map_asks_and_cancel_stays() -> void:
	_menu.session.dirty = true
	_menu._open_map(&"laden", "x")
	assert_true(_dialog().visible)
	assert_true(_loaded.is_empty())
	# Without a folder there is nothing to save into.
	assert_false(_button("BtnSpeichernOeffnen").visible)
	_button("BtnAbbrechen").pressed.emit()
	assert_false(_dialog().visible)
	assert_true(_loaded.is_empty())


func test_dirty_map_opens_without_saving() -> void:
	_menu.session.dirty = true
	_menu._open_map(&"laden", "x")
	_button("BtnOhneSpeichern").pressed.emit()
	assert_eq(_loaded, ["x"] as Array[String])


func test_start_view_offers_the_autosave_after_a_crash() -> void:
	var start := MapStartDialog.new()
	_build(start)
	var restore := start.find_child("BtnWiederherstellen", true, false) as Button
	assert_false(restore.visible)
	var dirs: Array[String] = []
	start.restore_pressed.connect(func(dir: String) -> void: dirs.append(dir))
	start.offer_recovery("user://karten/a/autosave")
	assert_true(restore.visible)
	restore.pressed.emit()
	assert_eq(dirs, ["user://karten/a/autosave"] as Array[String])


## The runner has no running tree, where nodes would build themselves.
func _build(node: Node) -> void:
	node.call(&"_ready")
	_nodes.append(node)


func _dialog() -> Control:
	return _menu.find_child("LadeDialog", false, false) as Control


func _button(node_name: String) -> Button:
	return _dialog().find_child(node_name, true, false) as Button
