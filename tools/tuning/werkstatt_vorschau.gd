extends SceneTree
## Opens the workshop without a game, walks through a few choices and saves screenshots.
## Usage: godot --path . -s res://tools/tuning/werkstatt_vorschau.gd -- <output folder>

var _ui: WorkshopUi
var _out := "user://werkstatt_vorschau"
var _frame := 0
## Frame -> action and screenshot name.
var _steps: Dictionary = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(640, 360)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_ui = WorkshopUi.new()
	layer.add_child(_ui)
	_ui.open(
		{"lack": "#e23b4f", "kennzeichen": "NC HR 42", "zoll": 1, "hoehe": 4}, Color.RED, 48500
	)
	_steps = {
		30: [func() -> void: pass, "1_fahrzeug"],
		40: [func() -> void: _ui.enter(), ""],
		70: [func() -> void: _ui.step_carousel(2), "2_gruppen"],
		80: [func() -> void: _ui.enter(), ""],
		120: [func() -> void: _ui.pick(4), "3_spoiler"],
		130: [func() -> void: _ui.step_carousel(1), ""],
		170: [func() -> void: _ui.pick(2), "4_bumper_vorn"],
		180: [func() -> void: _ui.back(), ""],
		181: [func() -> void: _ui.step_carousel(-1), ""],
		182: [func() -> void: _ui.enter(), ""],
		183: [func() -> void: _ui.pick(3), ""],
		184: [func() -> void: _ui.step_carousel(2), ""],
		220: [func() -> void: _ui.pick(4), "5_felgen_zoll"],
		230: [func() -> void: _ui.back(), ""],
		231: [func() -> void: _ui.step_carousel(5), ""],
		232: [func() -> void: _ui.enter(), ""],
		233: [func() -> void: _ui.step_carousel(1), ""],
		270: [func() -> void: _ui.pick(0), "6_hoehe"],
	}


func _process(_delta: float) -> bool:
	_frame += 1
	if _steps.has(_frame - 10):
		var name: String = _steps[_frame - 10][1]
		if not name.is_empty():
			root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	if _steps.has(_frame):
		(_steps[_frame][0] as Callable).call()
	return _frame > 300
