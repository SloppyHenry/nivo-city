extends SceneTree
## Every map editor tool with real input: choosing, placing, cancelling, undo, size and turn on
## mouse and keyboard (part `bauen`), the one demolish tool for everything (`abriss`), the
## gamepad (`pad`) and the power station with its canals and forest (`werk`). Without an
## argument all parts run; after each one everything is undone.
## Pictures into .tmp/shots/werkzeug_*.png.
##   godot --path . --script tools/dev/start.gd -- \
##     res://tools/dev/abnahme/werkzeug_eingabe_test.gd [bauen|abriss|pad|werk …]
## Output "WERKZEUG ok|FEHLER <Name>", final line "WERKZEUG ERGEBNIS n/m". Untyped (--script).

const PARTS := {
	"bauen": "res://tools/dev/abnahme/werkzeug_bauen_part.gd",
	"abriss": "res://tools/dev/abnahme/werkzeug_abriss_part.gd",
	"pad": "res://tools/dev/abnahme/werkzeug_pad_part.gd",
	"werk": "res://tools/dev/abnahme/werkzeug_werk_part.gd",
}

var bm: Node = null
var dock: Object = null
var map: Object = null
var input: Object = null
## Free ground near the middle of the map: no house, no street, no water.
var spot := Vector2.ZERO
var _ok := 0
var _total := 0


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	await frames(200)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	bm = current_scene.get_node("BuildMode")
	dock = bm.dock
	map = bm.map
	input = bm.input_handler
	var args := OS.get_cmdline_user_args().slice(1)
	var parts: Array = args if not args.is_empty() else PARTS.keys()
	TestKarte.setup(bm, "werkzeug_" + "_".join(parts))
	while not bm.roads.store.is_ready():
		await process_frame
	bm.houses.blocks.poll(true)
	bm.houses.actions.band_cache.get_bands(true)
	spot = _free_spot()
	check("freie Stelle", spot != Vector2.INF, str(spot))
	for part: String in parts:
		await load(PARTS[part]).run(self)
		await _tidy(part)
	TestKarte.cleanup()
	print("WERKZEUG ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## All parts work at [member spot]: each finds it empty and nothing chosen.
func _tidy(part: String) -> void:
	for i: int in 4:
		if tool() != "select":
			await key(KEY_ESCAPE)
	while bm.history.can_undo():
		await undo()
	check("%s: alles rückgängig" % part, tool() == "select", tool())


func _free_spot() -> Vector2:
	var f: HeightField = bm.terrain.field
	for ring: int in range(0, 40):
		for i: int in 24:
			var p := Vector2.from_angle(TAU * i / 24.0) * ring * 40.0
			var s := MapGeometry.nearest_street(map, p)
			if not map.bounds.grow(-120.0).has_point(p) or s.is_empty():
				continue
			if (s["pos"] as Vector2).distance_to(p) < 130.0 or f.is_water_at(p.x, p.y):
				continue
			if bm.houses.cells.houses_near(p, 110.0).is_empty():
				return p
	return Vector2.INF


func check(name: String, cond: bool, info: Variant = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("WERKZEUG %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func frames(n: int) -> void:
	for i: int in n:
		await process_frame


## Waits for terrain, streets and houses to settle.
func idle() -> void:
	await frames(3)
	var n := 0
	while (
		(
			bm.terrain.is_busy()
			or bm.terrain.view.is_busy()
			or bm.roads.editor.is_busy()
			or bm.houses.actions.is_busy()
			or not bm.houses.blocks.is_ready()
		)
		and n < 900
	):
		await process_frame
		n += 1


## Brings ground point [param w] to the middle of the picture; returns its window position.
func aim(w: Vector2, above: float = 120.0) -> Vector2:
	WasserPfad.look(bm.cam, bm.terrain.field, w, above)
	await frames(3)
	var k := Vector2(bm.get("_sv").size) / root.get_visible_rect().size
	var y: float = bm.terrain.field.height_at(w.x, w.y)
	return bm.cam.unproject_position(Vector3(w.x, y, w.y)) / k


func _mouse(e: InputEventMouse, p: Vector2) -> void:
	e.position = p * Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size
	e.global_position = e.position
	Input.parse_input_event(e)


func move(p: Vector2) -> void:
	_mouse(InputEventMouseMotion.new(), p)
	await frames(2)


func button(p: Vector2, down: bool, index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.pressed = down
	_mouse(e, p)
	await frames(2)


## Mouse click at ground point [param w].
func click(w: Vector2, index: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var p := await aim(w)
	await move(p)
	await button(p, true, index)
	await button(p, false, index)


## Mouse click on a control of the frame.
func press(c: Control) -> void:
	if c == null or not c.is_visible_in_tree():
		check("Knopf sichtbar", false, c)
		return
	var p := c.get_global_rect().get_center()
	await move(p)
	await button(p, true)
	await button(p, false)
	await frames(3)


## Visible button of the context bar by name or text.
func bar_button(text: String) -> Button:
	for b: Node in dock.context.find_children("*", "Button", true, false):
		var hit: bool = b.name == text or b.text == text or b.tooltip_text == text
		if hit and b.is_visible_in_tree():
			return b
	return null


func key(code: Key, shift: bool = false, ctrl: bool = false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		root.push_input(e)
	await frames(3)


func undo() -> void:
	await key(KEY_Z, false, true)
	await idle()


func tool() -> String:
	return str(dock.current_tool())


## Clicks tool [param id] in the rail.
func choose(id: String) -> void:
	await press(dock.get_tool_button(StringName(id)))
	check("%s: Klick in der Schiene" % id, tool() == id, tool())


func shot(name: String) -> void:
	await frames(3)
	root.get_texture().get_image().save_png("res://.tmp/shots/werkzeug_%s.png" % name)
