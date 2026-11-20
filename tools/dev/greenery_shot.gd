extends SceneTree
## Spieltest des Bepflanzungs-Editors: Hauptmenü → Knopf „Bepflanzen &
## Ausstatten“ → Fläche per Mausklicks zeichnen → Vorschau → Übernehmen.
##   godot --path . -s res://tools/dev/greenery_shot.gd
## Bilder nach `.gyro_tmp/shots/greenery_*.png`. Schreibt die Override-Datei!

const OUT := ".gyro_tmp/shots/greenery_%s.png"

var _f: int = 0
var _drawn_at: int = -1


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(".gyro_tmp/shots")
	change_scene_to_file("res://src/ui/main_menu/main_menu.tscn")


func _process(_d: float) -> bool:
	_f += 1
	if _f == 60:
		_shot("menu")
		var btn := current_scene.find_child("GreeneryButton", true, false) as Button
		btn.pressed.emit()
	if (
		_drawn_at < 0
		and _f >= 600
		and current_scene != null
		and current_scene.name == "GreeneryEditor"
	):
		_draw_area()
		_drawn_at = _f
	if _drawn_at > 0 and _f == _drawn_at + 40:
		_shot("entwurf")
		_editor().call("_apply_draft")
	if _drawn_at > 0 and _f == _drawn_at + 100:
		_shot("fertig")
		print(
			"Gespeichert: ",
			FileAccess.file_exists("res://resources/city/street_plan.greenery.json")
		)
		return true
	return false


func _editor() -> Node:
	return current_scene


func _draw_area() -> void:
	var hud: Node = _editor().get("_hud")
	hud.call("set_tool", "area")
	for p: Vector2 in [Vector2(264, 145), Vector2(298, 145), Vector2(298, 225), Vector2(264, 225)]:
		_click(p)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)


func _click(at: Vector2) -> void:
	var scale := Vector2(root.size) / Vector2(640, 360)
	for pressed: bool in [true, false]:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		mb.position = at * scale
		mb.global_position = at * scale
		mb.pressed = pressed
		Input.parse_input_event(mb)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(OUT % name)
