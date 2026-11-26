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
	if _drawn_at > 0:
		_rect_and_brush(_f - _drawn_at)
	if _drawn_at > 0 and _f == _drawn_at + 140:
		_shot("fertig")
		var store: Object = _editor().get("_store")
		print("Objekte: ", (store.get("objects") as Array).size())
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


## Rechteck aufziehen (Entwurf), dann mit Linde und Birke pinseln (je Bild ein Schritt).
func _rect_and_brush(t: int) -> void:
	var hud: Node = _editor().get("_hud")
	if t == 60:
		Input.use_accumulated_input = false
		hud.call("set_tool", "rect")
		_button(Vector2(150, 260), true)
	elif t == 62:
		_move(Vector2(230, 330))
	elif t == 64:
		_button(Vector2(230, 330), false)
	elif t == 70:
		_shot("rechteck")
		_editor().call("_discard_draft")
		var keys: Array[String] = ["baeume/linde", "baeume/birke"]
		_editor().call("_on_selection", keys)
		hud.call("set_tool", "brush")
		_button(Vector2(100, 100), true)
	elif t > 70 and t <= 110:
		_move(Vector2(100 + (t - 70) * 8, 100 + (t - 70) * 4))
	elif t == 112:
		_button(Vector2(420, 260), false)


func _button(at: Vector2, pressed: bool) -> void:
	var scale := Vector2(root.size) / Vector2(640, 360)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.position = at * scale
	mb.global_position = at * scale
	mb.pressed = pressed
	Input.parse_input_event(mb)


func _move(at: Vector2) -> void:
	var scale := Vector2(root.size) / Vector2(640, 360)
	var mm := InputEventMouseMotion.new()
	mm.position = at * scale
	mm.global_position = at * scale
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(mm)
