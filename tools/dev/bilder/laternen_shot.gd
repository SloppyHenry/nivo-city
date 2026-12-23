extends SceneTree
## Street lamps in the running game in clear weather and with snow: a row of all four types
## at the edge of a street, below it two lamps of the city. Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/start.gd -- res://tools/dev/bilder/laternen_shot.gd
## Result: `.tmp/shots/laternen_<name>.png` and "LATERNEN …" lines.

const START := 300
## Distance of the camera to a lantern of the street (m).
const NEAR := 4.5
## The row of all types: distance in front of the lamps of the street, spacing (m).
const ROW_OUT := 3.5
const ROW_STEP := 4.4

var _f := 0
var _cam := Camera3D.new()
var _city: Node
var _row: StreetLamps


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_f += 1
	if _f == 1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if _f == START:
		_run()
	return false


func _run() -> void:
	_city = current_scene.find_child("CityLife", true, false)
	_city.add_child(_cam)
	(current_scene.find_child("Hud", true, false) as CanvasLayer).visible = false
	WeatherView.forced = "klar"
	await _shoot("nacht")
	WeatherView.forced = "schnee"
	await create_timer(20.0).timeout
	await _shoot("schnee")
	print("LATERNEN fertig")
	quit()


## Lamp of [param kind] in the middle of the list, so it stands inside the city.
func _lamp(kind: int) -> int:
	var kinds: Array = _city.get("lamps").get("layout").get("kinds")
	var found: Array[int] = []
	for i: int in kinds.size():
		if kinds[i] == kind:
			found.append(i)
	return found[found.size() / 2] if not found.is_empty() else -1


## The row of all four types above, a standard lamp and a box lamp of the street below.
func _shoot(name: String) -> void:
	var sheet := Image.create(1280, 1080, false, Image.FORMAT_RGBA8)
	var row := await _go_to(LampLayout.Kind.DOUBLE)
	var along := row[1].cross(Vector3.UP).normalized()
	var center := row[0] + row[1] * ROW_OUT + along * ROW_STEP * 2.5 + Vector3.UP * 3.4
	await _picture(sheet, center + row[1] * 10.0, center, Rect2i(0, 0, 1280, 720), 0)
	for k: int in 2:
		var kind := LampLayout.Kind.STANDARD if k == 0 else LampLayout.Kind.BOX
		var lamp := await _go_to(kind)
		var head := lamp[0] + Vector3.UP * StreetLampAssets.light_offsets(kind)[0].y
		var out := lamp[1].cross(Vector3.UP).normalized()
		var eye := head + out * NEAR + lamp[1] * 1.5 + Vector3.DOWN * 1.4
		await _picture(sheet, eye, head, Rect2i(320, 180, 640, 360), k + 1)
	sheet.save_png("res://.tmp/shots/laternen_%s.png" % name)
	print("LATERNEN Bild %s" % name)


## Moves the player to a street lamp of [param kind]: its foot and its facing.
func _go_to(kind: int) -> Array[Vector3]:
	var layout: Object = _city.get("lamps").get("layout")
	var i := _lamp(kind)
	var foot: Vector3 = layout.get("positions")[i]
	var facing: Vector3 = layout.get("facings")[i]
	var stand := foot + facing * 3.0
	current_scene.get_node("PlayerModeSwitch").call("put", Vector2(stand.x, stand.z), 0.0, 0)
	if _row == null:
		_row = _build_row(foot + facing * ROW_OUT, facing)
	await create_timer(4.0).timeout
	return [foot, facing]


## One lamp of every type in a row beside the street, built like the lamps of the city.
func _build_row(start: Vector3, facing: Vector3) -> StreetLamps:
	var layout := LampLayout.new()
	var along := facing.cross(Vector3.UP).normalized()
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		layout.add(start + along * ROW_STEP * (kind + 1), facing, kind as LampLayout.Kind)
	var row := StreetLamps.new()
	_city.add_child(row)
	row.build_layout(layout)
	return row


## Picture [param slot] of the sheet: 0 the wide one above, 1 and 2 the halves below.
func _picture(sheet: Image, eye: Vector3, target: Vector3, part: Rect2i, slot: int) -> void:
	_cam.look_at_from_position(eye, target)
	_cam.make_current()
	for _n: int in 30:
		await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(1280, 720)
	var at := Vector2i.ZERO if slot == 0 else Vector2i((slot - 1) * 640, 720)
	sheet.blit_rect(img, part, at)
