class_name MetroTrain
extends Node3D
## One train as Rust computes it for the second shown: cars with moving doors near by, a coarse
## model further away.

## From this distance on the coarse model without doors and inside is shown (m).
const NEAR := 90.0
## Way of a door leaf (m).
const SLIDE := 0.65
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


static func create(p_line: MetroLayout.Line, p_index: int) -> MetroTrain:
	var out := MetroTrain.new()
	out.name = "Zug_%d_%d" % [p_line.id, p_index]
	out.line = p_line
	out.index = p_index
	out.cars.resize(p_line.cars)
	for n: int in p_line.cars:
		out._nodes.append(out._build_car(n))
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
	for n: int in cars.size():
		var k := n * POSE
		var turn := Basis.from_euler(Vector3(v[k + 4], v[k + 3], 0.0))
		cars[n] = Transform3D(turn, Vector3(v[k], v[k + 1], v[k + 2]))
		var away := eye.distance_to(cars[n].origin)
		_nodes[n].visible = away < reach
		if away < reach:
			_show_car(n, away < NEAR)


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
