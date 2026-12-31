class_name BigWheel
extends Node3D
## A big wheel on the map: the wheel in three stages, cabins that hang level, doors, gates and
## barriers, its sound, and the ride itself: who stands in a cabin goes along.

## Stages (m to the middle of the wheel); the whole cabins only this close to the camera.
const NEAR_M := 130.0
const FAR_M := 420.0
const CABIN_M := 45.0
const CABINS := 6
const BOOTH_M := 70.0
## A door of the booth and the flaps of the exit open for somebody this close (m).
const OPEN_M := 2.4
const OPEN_S := 0.6
const FRICTION := "reibrad_"
const FRICTION_R := 0.55
const EXITS: Array[String] = ["schranke_05", "schranke_06", "schranke_07", "kanzel_tuer"]
const ENTRY := "schranke_0"
const EDGE: Array[String] = ["steigtor", "klappsteg"]

var site := ""
var plan: Dictionary = {}
var desk := WheelDesk.new()
var ground: RideGround
var _look := WheelLook.new()
var _spin: Array[Node3D] = []
var _cabins: Array[MultiMeshInstance3D] = []
var _close: Array[RideCabin] = []
var _parts: Dictionary[String, RidePart] = {}
var _shares: Dictionary[String, float] = {}
var _edge: Array[CollisionShape3D] = []
var _bar: CollisionShape3D
var _sound := WheelSound.new()
var _rider := -1
var _angle := 0.0
var _buffer := PackedFloat32Array()


static func of(key: String, at: Transform3D) -> BigWheel:
	var model := RideModel.open(key)
	if model == null:
		return null
	var out := BigWheel.new()
	out.name = key.get_file()
	out.transform = at
	out.site = WorksState.id_of(key, at.origin)
	out.plan = RideModel.plans()[key]
	out._build(key, model)
	model.free()
	return out


func _build(key: String, model: Node3D) -> void:
	var ways := {}
	for w: Dictionary in GlbMeta.json_extra(model, &"fahrgeschaeft_json")["beweglich"]:
		ways[str(w["teil"])] = w
	ground = RideGround.of(key, model)
	ground.also = func(at: Vector3) -> bool: return RideState.cabin_at(site, at) >= 0
	add_child(ground)
	add_child(RidePlaza.of(model))
	desk.build(site, plan, model.find_child("mondrad_bedienung", true, false) as Node3D, ways)
	add_child(desk)
	_build_wheel(model)
	for i: int in CABINS:
		var copy := model.find_child("traeger_%02d" % (i + 1), true, false) as Node3D
		var cabin := RideCabin.new()
		cabin.build(_named(copy, "traeger_%02d" % (i + 1), "traeger_01"), ways)
		add_child(cabin)
		_close.append(cabin)
	_build_parts(model.find_child(RideModel.BOOTHS, true, false) as Node3D, ways)
	_build_stops()
	add_child(_sound)


## Every cabin of the file is the same: [param part] with the names of the first one.
static func _named(part: Node3D, old: String, new: String) -> Node3D:
	for c: Node in part.get_children():
		c.name = String(c.name).replace(old, new)
	return part


func _build_wheel(model: Node3D) -> void:
	var stages: Array = [
		["antrieb_01", "", 0.0, NEAR_M],
		["antrieb_01_mitte", "_mitte_huelle", NEAR_M, FAR_M],
		# Only the neon of the rim: thin tubes would go out from here on.
		["antrieb_01_fern", "_fern", NEAR_M, 0.0],
	]
	for s: Array in stages:
		var root := model.find_child(s[0], true, false) as Node3D
		var hub := Node3D.new()
		hub.position = RideModel.vec(plan["hub"])
		add_child(hub)
		_spin.append(hub)
		var skip := PackedStringArray()
		for i: int in int(plan["cabins"]):
			for end: String in ["", "_mitte", "_fern"]:
				skip.append("traeger_%02d%s" % [i + 1, end])
		var rim := MeshInstance3D.new()
		rim.mesh = _look.merged(root, skip)
		_range(rim, s[2], s[3])
		hub.add_child(rim)
	_add_cabins(model, "traeger_01_mitte", 0.0, FAR_M)
	_add_cabins(model, "traeger_01_fern", FAR_M, 0.0)


func _add_cabins(model: Node3D, part: String, from: float, to: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var node := model.find_child(part, true, false) as Node3D
	mm.mesh = _look.merged(node)
	mm.instance_count = int(plan["cabins"])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var r := float(plan["radius_m"]) + 5.0
	mi.custom_aabb = AABB(Vector3(-r, -r, -5.0), Vector3(r, r, 5.0) * 2.0)
	mi.position = RideModel.vec(plan["hub"])
	_range(mi, from, to)
	add_child(mi)
	_cabins.append(mi)


static func _range(mi: GeometryInstance3D, from: float, to: float) -> void:
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_parts(booths: Node3D, ways: Dictionary) -> void:
	for part: Node in booths.get_children():
		var mi := part as MeshInstance3D
		if mi == null or mi.name.begins_with(RideModel.ROOM_DOOR):
			continue
		booths.remove_child(mi)
		mi.owner = null
		_range(mi, 0.0, BOOTH_M)
		add_child(mi)
		var key := String(mi.name)
		var way: Dictionary = ways.get("reibrad_01 … _08" if key.begins_with(FRICTION) else key, {})
		if way.is_empty():
			way = {"art": "drehen", "achse": "z", "weg": [0, 0]}
		_parts[key] = RidePart.of(mi, way)
		_shares[key] = 0.0


## Gates at the edge of the platform and the closed barriers of the queue.
func _build_stops() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var y := float(plan["platform_y"])
	for side: float in [-1.0, 1.0]:
		_edge.append(
			InteriorHoist._box(body, Vector3(2.1, 1.4, 0.1), Vector3(0, y + 0.7, side * 3.42))
		)
		InteriorHoist._box(body, Vector3(2.1, 0.1, 1.2), Vector3(0, y - 0.05, side * 3.1))
	_bar = InteriorHoist._box(body, Vector3(5.2, 1.4, 0.1), Vector3(-0.6, y + 0.7, 14.3))


## Before the wheels move: who stands in a cabin?
func before(figure: Node3D) -> void:
	_rider = -1 if figure == null else RideState.cabin_at(site, figure.global_position)
	var pose := RideState.pose(site)
	_angle = pose[0] if not pose.is_empty() else 0.0


## After it: shows everything and takes the rider along.
func after(figure: Node3D) -> void:
	var pose := RideState.pose(site)
	if pose.is_empty():
		return
	if _rider >= 0 and pose[0] != _angle:
		figure.global_position += (
			global_basis * (cabin_at(_rider, pose[0]) - cabin_at(_rider, _angle))
		)
	var here := figure.global_position if figure != null else Vector3.INF
	if figure != null:
		ground.follow(here)
	var cam := get_viewport().get_camera_3d()
	var eye := to_local(cam.global_position) if cam != null else Vector3.INF
	_turn(pose, eye, int(pose[3]), to_local(here) if figure != null else Vector3.INF)
	var news := RideState.of(site)
	_look.run(int(news.get("licht", 0)), Time.get_ticks_msec() * 0.001)
	if eye.length() < NEAR_M:
		desk.show_state(news, pose)
		_move_parts(pose, news, to_local(here) if figure != null else Vector3.INF)
	_sound.run(pose[1], bool(news.get("durchsage", false)), eye)


## Hanging point of cabin [param i] while the wheel stands at [param angle].
func cabin_at(i: int, angle: float) -> Vector3:
	var a := angle + i * TAU / float(plan["cabins"])
	var r := float(plan["radius_m"])
	return RideModel.vec(plan["hub"]) + Vector3(sin(a), -cos(a), 0.0) * r


func _turn(pose: PackedFloat64Array, eye: Vector3, low: int, feet: Vector3) -> void:
	var turned := fposmod(pose[0], TAU)
	for s: Node3D in _spin:
		s.rotation.z = turned
	var count := int(plan["cabins"])
	var hub := RideModel.vec(plan["hub"])
	var near: Array[Vector2] = []
	for i: int in count:
		var d := eye.distance_to(cabin_at(i, turned))
		if d < CABIN_M or i == _rider:
			near.append(Vector2(d, i))
	near.sort()
	near.resize(mini(near.size(), CABINS))
	_show_close(near, turned, pose[2], low, feet)
	_buffer.resize(count * 12)
	_buffer.fill(0.0)
	var n := 0
	for i: int in count:
		if near.any(func(v: Vector2) -> bool: return int(v.y) == i):
			continue
		var p := cabin_at(i, turned) - hub
		_buffer[n * 12] = 1.0
		_buffer[n * 12 + 3] = p.x
		_buffer[n * 12 + 5] = 1.0
		_buffer[n * 12 + 7] = p.y
		_buffer[n * 12 + 10] = 1.0
		_buffer[n * 12 + 11] = p.z
		n += 1
	for mi: MultiMeshInstance3D in _cabins:
		mi.multimesh.buffer = _buffer
		mi.multimesh.visible_instance_count = n


## The cabins of [param near] whole; each keeps its number as long as it is close.
func _show_close(near: Array[Vector2], angle: float, doors: float, low: int, feet: Vector3) -> void:
	var left := near.map(func(v: Vector2) -> int: return int(v.y))
	var free: Array[RideCabin] = []
	for c: RideCabin in _close:
		if left.has(c.index):
			left.erase(c.index)
		else:
			free.append(c)
	for c: RideCabin in free:
		c.index = left.pop_back() if not left.is_empty() else -1
		c.visible = c.index >= 0
	for c: RideCabin in _close:
		if c.index < 0:
			c.set_solid(false, 0.0, 0.0)
			continue
		c.position = cabin_at(c.index, angle)
		var floor_y := float(plan["floor_y"])
		var close := (c.position + Vector3(0.0, floor_y, 0.0)).distance_to(feet) < 12.0
		c.set_solid(close, floor_y, float(plan["cabin_r"]))
		c.open(doors if c.index == low else 0.0)


func _move_parts(pose: PackedFloat64Array, news: Dictionary, feet: Vector3) -> void:
	var step := get_physics_process_delta_time() / OPEN_S
	var barriers := bool(news.get("schranken", true))
	for key: String in _parts:
		var part := _parts[key]
		if key.begins_with(FRICTION):
			part.turn(rad_to_deg(fposmod(pose[0] * float(plan["radius_m"]) / FRICTION_R, TAU)))
			continue
		var goal := 0.0
		if EDGE.any(func(e: String) -> bool: return key.begins_with(e)):
			part.put(pose[2])
			continue
		if EXITS.any(func(e: String) -> bool: return key.begins_with(e)):
			goal = float(part.node.position.distance_to(feet) < OPEN_M)
		elif key.begins_with(ENTRY):
			goal = float(barriers)
		_shares[key] = move_toward(_shares[key], goal, step)
		part.put(_shares[key])
	for e: CollisionShape3D in _edge:
		e.disabled = pose[2] > 0.9
	_bar.disabled = barriers
