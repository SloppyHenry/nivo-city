extends SceneTree
## Night life in the running game (single player): goes to several bars and clubs at night,
## counts who stands in front, queues and smokes, and takes a picture of each; then somebody
## on the way home drunk. Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/start.gd -- res://tools/dev/bilder/nachtleben_shot.gd [hour] [venues]
## Result: `.tmp/shots/nacht_<n>_<kind>.png` and "NACHT …" lines.

const START := 300
## Codes of the simulation (`Kind`, `CitizenReact`).
const BAR := 2
const PUB_DOOR := 16
const CLUB := 17
const DRUNK := 15
const SMOKE := 16
## State values per person: reaction code.
const ACT := 25
## Time (s) at a venue before the picture, and the distance (m) between two of them.
const SETTLE := 30.0
const APART := 60.0

var _f := 0
var _cam := Camera3D.new()
var _city: Node
var _crowd: Object
var _switch: Node


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_f += 1
	if _f == 1:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		DisplayServer.window_move_to_foreground()
	if _f == START:
		_run()
	return false


func _run() -> void:
	_city = current_scene.find_child("CityLife", true, false)
	_crowd = _city.get("citizens").get("crowd")
	_switch = current_scene.get_node("PlayerModeSwitch")
	_city.add_child(_cam)
	var args := OS.get_cmdline_user_args().slice(1)
	var clock: Object = current_scene.get_node("GameHost").call("server_core").get("clock")
	var hour := float(args[0]) if args.size() > 0 else 23.5
	clock.set("seconds", fposmod(hour - 21.0, 24.0) * 60.0)
	var w: Dictionary = (clock.get("weather") as Dictionary).duplicate(true)
	w["manuell"] = {"lage": "klar", "ab": 0.0, "bis": -1.0}  # nobody stands outside in the snow
	clock.set("weather", w)
	var list := _venues(int(args[1]) if args.size() > 1 else 4)
	for i: int in list.size():
		await _venue(i, list[i])
	if list.is_empty():  # only somebody drunk: wait where the pubs are
		var v: Array = _venues(2)[1]
		_switch.call("put", v[2], 0.0, PlayerModeSwitch.Mode.FUSS)
		_cam.position = Vector3(v[2].x, 30.0, v[2].y)
		_cam.make_current()
	await _drunk()
	print("NACHT fertig")
	quit()


## [kind, door, first and second spot in front] of up to [param most] venues, the clubs first.
func _venues(most: int) -> Array[Array]:
	var spots: PackedFloat32Array = _crowd.call("place_spots")
	var out: Array[Array] = []
	for kind: int in [CLUB, BAR]:
		var few := 0
		for k: int in range(0, spots.size() - 8, 3):
			if int(spots[k]) != kind or int(spots[k + 6]) != PUB_DOOR:
				continue
			var door := Vector2(spots[k + 1], spots[k + 2])
			var near := func(v: Array) -> bool: return door.distance_to(v[1]) < APART
			if out.any(near) or few >= ceili(most / 2.0):
				continue
			few += 1
			var a := Vector2(spots[k + 4], spots[k + 5])
			out.append([kind, door, a, Vector2(spots[k + 7], spots[k + 8])])
	return out


func _venue(i: int, v: Array) -> void:
	var door: Vector2 = v[1]
	var along := ((v[3] as Vector2) - (v[2] as Vector2)).normalized()
	var out: Vector2 = (v[2] as Vector2) - door
	out = (out - along * out.dot(along)).normalized()
	# The camera looks away meanwhile: people only appear out of sight.
	_cam.position = Vector3(door.x + out.x * 45.0, 30.0, door.y + out.y * 45.0)
	_cam.rotation = Vector3(1.2, 0.0, 0.0)
	_cam.make_current()
	_switch.call("put", door + out * 4.0 + along * 14.0, 0.0, PlayerModeSwitch.Mode.FUSS)
	await create_timer(3.0).timeout
	var y: float = (_switch.get("avatar") as Node3D).global_position.y
	await create_timer(SETTLE).timeout
	var label := "club" if int(v[0]) == CLUB else "bar"
	print("NACHT %s bei %s: %s" % [label, door.round(), _count(door)])
	var at := Vector3(door.x, y + 1.1, door.y)
	var o := Vector3(out.x, 0.0, out.y)
	var s := Vector3(along.x, 0.0, along.y)
	var sheet := Image.create(1280, 1440, false, Image.FORMAT_RGBA8)
	var eyes: Array[Vector3] = [
		at + o * 2.4 + s * 9.0 + Vector3.UP * 1.6, at + o * 6.0 - s * 6.0 + Vector3.UP * 2.0
	]
	for k: int in eyes.size():
		_cam.make_current()
		_cam.look_at_from_position(eyes[k], at + o * 0.8)
		sheet.blit_rect(await _image(), Rect2i(0, 0, 1280, 720), Vector2i(0, 720 * k))
	sheet.save_png("res://.tmp/shots/nacht_%d_%s.png" % [i, label])


func _image() -> Image:
	for _n: int in 14:
		await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(1280, 720)
	return img


## People outside within 12 m of [param door], and how many of them smoke or sway.
func _count(door: Vector2) -> String:
	var people: Array = _city.get("citizens").get("citizens")
	var st: PackedFloat32Array = _crowd.call("state")
	var n := st.size() / people.size()
	var near := 0
	var smoke := 0
	for i: int in people.size():
		var c: Node3D = people[i]
		var at := Vector2(c.global_position.x, c.global_position.z)
		if c.visible and at.distance_to(door) < 12.0:
			near += 1
			smoke += int(int(st[i * n + ACT]) == SMOKE)
	return "%d draußen, %d rauchen" % [near, smoke]


## Waits for somebody drunk nearby and takes a picture from close up.
func _drunk() -> void:
	var people: Array = _city.get("citizens").get("citizens")
	for _t: int in 120:
		await create_timer(1.0).timeout
		var st: PackedFloat32Array = _crowd.call("state")
		var n := st.size() / people.size()
		for i: int in people.size():
			var c: Node3D = people[i]
			if int(st[i * n + ACT]) != DRUNK or not c.visible:
				continue
			var f := Vector3(sin(c.rotation.y), 0.0, cos(c.rotation.y))
			var eye := c.global_position + f * 4.5 + Vector3(f.z, 1.2, -f.x)
			_cam.look_at_from_position(eye, c.global_position + Vector3.UP * 0.9)
			_cam.make_current()
			(await _image()).save_png("res://.tmp/shots/nacht_betrunken.png")
			print("NACHT betrunken: Person %d" % i)
			return
	print("NACHT betrunken: niemand")
