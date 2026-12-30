class_name MetroTrain
extends Node3D
## One train as Rust computes it for the second shown: cars with moving doors near by, a coarse
## model further away.

## From this distance on the coarse model without doors and inside is shown (m).
const NEAR := 90.0
## Way of a door leaf (m).
const SLIDE := 0.65
## Head lamps: beside the middle, above the rail and before the middle of the car (m); reach (m)
## and half angle (degrees). The rim is far out and soft, the middle bright.
const HEAD := Vector3(0.0, 1.1, 7.7)
const HEAD_REACH := 48.0
const HEAD_ANGLE := 52.0
const HEAD_RIM := 0.45
## Energy of a train that stands and of one that runs at [constant HEAD_SPEED] (m/s) or more.
## What is right in front of the train must keep its colour.
const HEAD_STANDING := 0.8
const HEAD_ENERGY := 6.0
const HEAD_SPEED := 6.0
## How the light fades on its way, and how fast its energy may change (1/s).
const HEAD_FADE := 0.9
const HEAD_CHANGE := 3.0
const END_CAR := "alt_endwagen"
const MIDDLE_CAR := "alt_mittelwagen"
## Values per train and per car from Rust.
const STATE := 9
const POSE := 5

var line: MetroLayout.Line
var index := 0
## State of the last update: doors 0..1, place of the stop it stands at (-1 = running) and
## the side of its platform (1 right of the route, -1 left).
var door := 0.0
var stop := -1
var side := 1.0
var cars: Array[Transform3D] = []
var _nodes: Array[Node3D] = []
## Shines from the first car as the train runs; +1 if that is the first of [member cars].
var _head: SpotLight3D
var _heading := 1.0
## Clock second of the last [method update].
var _clock := 0.0


static func create(p_line: MetroLayout.Line, p_index: int) -> MetroTrain:
	var out := MetroTrain.new()
	out.name = "Zug_%d_%d" % [p_line.id, p_index]
	out.line = p_line
	out.index = p_index
	out.cars.resize(p_line.cars)
	for n: int in p_line.cars:
		out._nodes.append(out._build_car(n))
	out._head = out._build_head()
	return out


## The first car stands the other way round, so both cabs look outwards.
static func is_turned(car: int) -> bool:
	return car == 0


static func file_of(car: int, count: int) -> String:
	return END_CAR if car == 0 or car == count - 1 else MIDDLE_CAR


## Moves everything to clock second [param now], seen from [param eye]; cars further away than
## [param reach] (m) are hidden and keep only their place.
func update(now: float, state: PackedFloat64Array, eye: Vector3, reach := INF) -> void:
	var at := index * STATE
	door = state[at + 3]
	stop = int(state[at + 5])
	side = state[at + 8]
	var v: PackedFloat64Array = line.native.call(&"cars", index, now)
	var before := cars[0].origin
	for n: int in cars.size():
		var k := n * POSE
		var turn := Basis.from_euler(Vector3(v[k + 4], v[k + 3], 0.0))
		cars[n] = Transform3D(turn, Vector3(v[k], v[k + 1], v[k + 2]))
		var away := eye.distance_to(cars[n].origin)
		_nodes[n].visible = away < reach
		if away < reach:
			_show_car(n, away < NEAR)
	_shine(cars[0].origin - before, now - _clock, eye)
	_clock = now


## Puts the head lamps in front of a train that has moved by [param way] in [param time] (s).
func _shine(way: Vector3, time: float, eye: Vector3) -> void:
	if way.length() > 0.01:
		var heading := signf(way.dot(-cars[0].basis.z))
		if heading != _heading:
			_heading = heading
			_head.light_energy = 0.0
	if time > 0.0:
		var speed := minf(way.length() / time / HEAD_SPEED, 1.0)
		var wanted := lerpf(HEAD_STANDING, HEAD_ENERGY, speed)
		_head.light_energy = move_toward(_head.light_energy, wanted, HEAD_CHANGE * time)
	var first := cars[-1] if _heading > 0.0 else cars[0]
	var turn := Basis.IDENTITY if _heading > 0.0 else Basis(Vector3.UP, PI)
	_head.transform = first * Transform3D(turn, turn * Vector3(HEAD.x, HEAD.y, -HEAD.z))
	_head.visible = eye.distance_to(first.origin) < NEAR + 2.0 * HEAD_REACH


func _build_head() -> SpotLight3D:
	var out := SpotLight3D.new()
	out.light_color = NeonPalette.LAMP_WARM
	out.light_energy = HEAD_STANDING
	out.spot_range = HEAD_REACH
	out.spot_angle = HEAD_ANGLE
	out.spot_angle_attenuation = HEAD_RIM
	out.spot_attenuation = HEAD_FADE
	out.shadow_enabled = false
	# Far away it fades out before it is switched off.
	out.distance_fade_enabled = true
	out.distance_fade_begin = NEAR
	out.distance_fade_length = HEAD_REACH
	add_child(out)
	return out


func _show_car(n: int, near: bool) -> void:
	var node := _nodes[n]
	node.transform = cars[n]
	if is_turned(n):
		node.transform.basis = cars[n].basis * Basis(Vector3.UP, PI)
	(node.get_child(0) as Node3D).visible = near
	(node.get_child(1) as Node3D).visible = not near
	if not near:
		return
	for i: int in 4:
		var right := i >= 2
		var opens := door if (side > 0.0) == (right != is_turned(n)) else 0.0
		var leaf := node.get_child(0).get_child(1 + i) as Node3D
		leaf.position.z = SLIDE * opens * (1.0 if i % 2 == 0 else -1.0)


func _build_car(n: int) -> Node3D:
	var file := file_of(n, line.cars)
	var out := Node3D.new()
	add_child(out)
	var near := Node3D.new()
	out.add_child(near)
	var skip: Array[String] = [MetroKit.DOOR, MetroKit.FAR, MetroKit.GRIPS]
	_add(near, MetroKit.mesh(file, line.color, "", skip))
	for s: String in ["l", "r"]:
		for leaf: String in ["a", "b"]:
			_add(near, MetroKit.door_leaves(file, s, leaf, line.color))
	_add(near, MetroKit.mesh(file, line.color, MetroKit.GRIPS)).material_override = MetroKit.grips()
	_add(out, MetroKit.mesh(file, line.color, MetroKit.FAR))
	return out


func _add(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
