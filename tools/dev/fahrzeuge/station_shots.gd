extends SceneTree
## Pictures of a building with bays in the real city: gates shut, a call comes in, the car
## leaves, comes back and parks. Prints where the cars are. Dynamically typed (autoloads).
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/fahrzeuge/station_shots.gd [bau=oeffentlich/feuerwache] [dienst=1]
## `dienst`: 2 police, 1 ambulance, 3 fire brigade. Output: .tmp/shots/wache_<name>.png

const WARM := 700
## Seconds after the call -> picture.
const AFTER: Array[float] = [1.5, 3.5, 5.5, 8.0, 12.0]
const LIMIT_S := 300.0

var _key := "oeffentlich/feuerwache"
var _service := 1.0
var _frame := 0
var _clock := -1.0
var _shot := 0
var _cam: Camera3D
var _traffic: Node
var _car: Node3D
var _home := Vector3.ZERO
## All matching cars of the building -> their bay; the one that answers is followed.
var _cars := {}
var _was_away := false
var _at_scene := 0.0
var _over := false
var _stau := false
var _last := Vector3.ZERO
var _next_print := 0.0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var kv := arg.split("=")
		if kv.size() == 2 and kv[0] == "bau":
			_key = kv[1]
		elif kv.size() == 2 and kv[0] == "dienst":
			_service = float(kv[1])
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	change_scene_to_file("res://src/world/world.tscn")


func _process(delta: float) -> bool:
	_frame += 1
	if _frame < WARM:
		return false
	if _frame == WARM:
		return not _setup()
	if _frame < WARM + 120:
		return false
	if _frame == WARM + 120:
		_save("0_ruhe")
		_inside()
		return false
	if _frame < WARM + 180:
		return false
	if _clock < 0.0:
		_save("0_halle")
		_outside()
		_call()
		_clock = 0.0
	_clock += delta
	return _follow()


func _setup() -> bool:
	_traffic = current_scene.find_child("Vehicles", true, false)
	var stations: Array = _traffic.sim.call(&"stations")
	print("WACHEN ", stations)
	var gates: Node = _traffic.get_node_or_null("StationGates")
	if gates == null:
		print("WACHE fehlt")
		return false
	var building: Node = current_scene.find_child("Buildings", true, false)
	print("WACHE Gebäudeknoten ", building)
	for v: Node3D in _traffic.vehicles:
		if StationCars.is_bay_car(v):
			print("WACHE Wagen ", v.typ, " ", v.position)
	var sites := str(_traffic.get_meta(&"stations", "")).split("|")
	for b: Dictionary in stations:
		if not sites[int(b["building"])].begins_with(_key + " "):
			continue
		for v: Node3D in _traffic.vehicles:
			if TrafficFeed.car_id(v) == int(b["car"]) and _fits(v):
				_car = v
				_cars[v] = v.position
	if _car == null:
		print("WACHE ohne passenden Wagen")
		return false
	_home = _car.position
	_cam = Camera3D.new()
	_cam.fov = 70.0
	current_scene.find_child("Scene3D", true, false).add_child(_cam)
	(current_scene.find_child("Hud", true, false) as CanvasLayer).visible = false
	current_scene.get_node("PlayerModeSwitch").put(_ahead(16.0, 12.0), 0.0, 1)
	_outside()
	return true


func _fits(v: Node3D) -> bool:
	var police := ["emg_police_patrol", "emg_swat_van"]
	var wanted := {2.0: police, 1.0: ["emg_ambulance"], 3.0: ["emg_fire_truck"]}
	return String(v.typ) in wanted[_service]


## Spot [param out] metres in front of the parked car and [param side] beside it.
func _ahead(out: float, side: float) -> Vector2:
	var f := _car.basis.z.normalized()
	var at := _home + f * out + f.cross(Vector3.UP) * side
	return Vector2(at.x, at.z)


func _outside() -> void:
	var at := _ahead(15.0, -10.0)
	_cam.position = Vector3(at.x, _home.y + 3.6, at.y)
	_cam.look_at(_home + _car.basis.z * 3.0 + Vector3.UP * 1.4)
	_cam.make_current()


func _inside() -> void:
	var at := _ahead(-3.4, 2.6)
	_cam.position = Vector3(at.x, _home.y + 2.6, at.y)
	_cam.look_at(_home + _car.basis.z * 4.0 - _car.basis.x * 3.0 + Vector3.UP * 1.4)


func _call() -> void:
	# The street desk would replace this call by those of the crowd at once.
	for n: Node in root.find_children("*", "Node", true, false):
		if n is GameHost:
			n.set("_street", null)
	var far := _ahead(60.0, 150.0)
	print("WACHE Ruf ", far)
	_traffic.sim.call(&"emergency", PackedFloat32Array([_service, far.x, far.y]))


func _follow() -> bool:
	for v: Node3D in _cars:
		if _car.position == _home and v.position.distance_to(_cars[v]) > 0.2:
			_car = v
			_home = _cars[v]
			_outside()
	if _clock >= _next_print:
		_next_print += 2.0
		var way := _car.position.distance_to(_home)
		print("WACHE t=%.0f Abstand=%.1f Ort=%s" % [_clock, way, _car.position])
	if _shot < AFTER.size() and _clock >= AFTER[_shot]:
		_save("1_aus_%d" % _shot)
		_shot += 1
	var away := _car.position.distance_to(_home)
	_at_scene = (
		_at_scene + get_root().get_process_delta_time() if away > 45.0 and _stands() else 0.0
	)
	if _at_scene > 8.0 and not _over:
		_over = true
		print("WACHE Einsatz vorbei nach %.0f s" % _clock)
		_traffic.sim.call(&"emergency", PackedFloat32Array())
	if _at_scene > 25.0 and not _stau:
		_stau = true
		_jam()
	_was_away = _was_away or away > 45.0
	if _was_away and _shot >= AFTER.size() and _shot < 100 and away < 14.0:
		_save("2_heim")
		_shot = 100
	if _shot == 100 and away < 6.0:
		_save("2_tor")
		_shot = 101
	if _shot == 101 and away < 0.4:
		_save("3_geparkt")
		print("WACHE geparkt nach %.0f s" % _clock)
		return true
	if _clock > LIMIT_S:
		_save("9_zeit")
		print("WACHE nicht zurück nach %.0f s" % _clock)
		return true
	return false


## What stands around the car when it does not get on.
func _jam() -> void:
	var at := _car.position
	for v: Node3D in _traffic.vehicles:
		if v.position.distance_to(at) < 40.0:
			var d := (v.position - at).round()
			print(
				"WACHE Stau ",
				v.typ,
				" ",
				d,
				" vorn ",
				v.basis.z.round(),
				" wrack ",
				v.get("wrecked")
			)
	_cam.position = at + Vector3(0.0, 32.0, 14.0)
	_cam.look_at(at)
	await create_timer(1.0).timeout
	_save("8_stau")
	_outside()


func _stands() -> bool:
	var moved := _car.position.distance_to(_last)
	_last = _car.position
	return moved < 0.001


func _save(name: String) -> void:
	var file := "res://.tmp/shots/wache_%s_%s.png" % [_key.get_file(), name]
	root.get_texture().get_image().save_png(file)
	print("SHOT ", file)
