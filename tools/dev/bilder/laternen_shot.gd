extends SceneTree
## Street lamps in the running game: one lamp of every type by day, at night and with snow,
## near and from the street. Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/start.gd -- res://tools/dev/bilder/laternen_shot.gd
## Result: `.tmp/shots/laternen_<name>.png` and "LATERNEN …" lines.

const START := 300
## Distance of the camera (m): close to the lantern and down the street.
const NEAR := 5.0
const FAR := 26.0

var _f := 0
var _cam := Camera3D.new()
var _city: Node
var _host: Node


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
	_host = current_scene.get_node("GameHost")
	_city.add_child(_cam)
	_set_clock(13.0, "klar", "sommer")
	await _shoot("tag")
	_set_clock(23.0, "klar", "sommer")
	await _shoot("nacht")
	_set_clock(23.0, "schnee", "winter")
	await create_timer(25.0).timeout
	await _shoot("schnee")
	print("LATERNEN fertig")
	quit()


func _set_clock(hour: float, weather: String, season: String) -> void:
	var clock: Object = _host.call("server_core").get("clock")
	clock.set("seconds", fposmod(hour - 21.0, 24.0) * 60.0)
	var w: Dictionary = (clock.get("weather") as Dictionary).duplicate(true)
	w["jahreszeit"] = season
	w["manuell"] = {"lage": weather, "ab": 0.0, "bis": -1.0}
	if season == "winter":
		w["schneedecke"] = 1.0
	clock.set("weather", w)


## Lamp of [param kind] in the middle of the list, so it stands inside the city.
func _lamp(kind: int) -> int:
	var kinds: Array = _city.get("lamps").get("layout").get("kinds")
	var found: Array[int] = []
	for i: int in kinds.size():
		if kinds[i] == kind:
			found.append(i)
	return found[found.size() / 2] if not found.is_empty() else -1


## Four lamp types above, the same four from further away below.
func _shoot(name: String) -> void:
	var switch: Node = current_scene.get_node("PlayerModeSwitch")
	var layout: Object = _city.get("lamps").get("layout")
	var sheet := Image.create(1920, 1080, false, Image.FORMAT_RGBA8)
	for kind: int in 4:
		var i := _lamp(kind)
		if i < 0:
			print("LATERNEN Art %d kommt nicht vor" % kind)
			continue
		var foot: Vector3 = layout.get("positions")[i]
		var facing: Vector3 = layout.get("facings")[i]
		var side := facing.cross(Vector3.UP).normalized()
		var stand := foot + facing * 3.0
		switch.call("put", Vector2(stand.x, stand.z), 0.0, 0)
		await create_timer(4.0).timeout
		var light: Vector3 = StreetLampAssets.light_offsets(kind)[0]
		var head: Vector3 = StreetLampAssets.glb_placement(foot, facing) * light
		var views: Array[Vector3] = [
			head + side * NEAR * 0.8 + facing * NEAR * 0.35 + Vector3.DOWN * 1.2,
			foot + side * FAR * 0.9 + facing * FAR * 0.3 + Vector3.UP * 2.6
		]
		for v: int in 2:
			var target := head if v == 0 else foot.lerp(head, 0.6)
			_cam.look_at_from_position(views[v], target)
			_cam.make_current()
			for _n: int in 30:
				await process_frame
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(960, 540)
			var part := Rect2i(240, 0, 480, 540)
			sheet.blit_rect(img, part, Vector2i(kind * 480, v * 540))
	sheet.save_png("res://.tmp/shots/laternen_%s.png" % name)
	print("LATERNEN Bild %s" % name)
