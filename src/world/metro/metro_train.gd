class_name MetroTrain
extends Node3D
## One train as Rust computes it for the second shown: cars with moving doors near by, a coarse
## model further away.

## From this distance on the coarse model without doors and inside is shown (m).
const NEAR := 90.0
const END_CAR := MetroStock.END
const MIDDLE_CAR := MetroStock.MIDDLE
## Screens are painted for a train nearer than this (m) and looked at this often (s).
const SIGNS_NEAR := 60.0
const SIGNS_EVERY := 0.25
## A window tilts within this time (s).
const TILT_S := 0.5
## The next picture of the LED ceiling comes up within this time (s).
const FADE_S := 3.0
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
var _nodes: Array[MetroCar] = []
## Picture of the LED ceiling, the one before it and how far the change is (0 to 1).
var mood := 0
var mood_before := 0
var fade := 1.0
var _signs: MetroSigns = null
var _look := 0.0
## How far the windows of each car are open.
var _sashes: Array[PackedFloat32Array] = []


static func create(p_line: MetroLayout.Line, p_index: int) -> MetroTrain:
	var out := MetroTrain.new()
	out.name = "Zug_%d_%d" % [p_line.id, p_index]
	out.line = p_line
	out.index = p_index
	out.cars.resize(p_line.cars)
	for n: int in p_line.cars:
		out._nodes.append(out._build_car(n))
		var closed := PackedFloat32Array()
		closed.resize(MetroCar.SASHES)
		out._sashes.append(closed)
	return out


## The first car stands the other way round, so both cabs look outwards.
static func is_turned(car: int) -> bool:
	return car == 0


static func file_of(car: int, count: int) -> String:
	return END_CAR if car == 0 or car == count - 1 else MIDDLE_CAR


## Moves everything to clock second [param now], seen from [param eye].
func update(now: float, state: PackedFloat64Array, eye: Vector3) -> void:
	var at := index * STATE
	door = state[at + 3]
	stop = int(state[at + 5])
	side = state[at + 8]
	var v: PackedFloat64Array = line.native.call(&"cars", index, now)
	for n: int in cars.size():
		var k := n * POSE
		var turn := Basis.from_euler(Vector3(v[k + 4], v[k + 3], 0.0))
		cars[n] = Transform3D(turn, Vector3(v[k], v[k + 1], v[k + 2]))
		_show_car(n, eye)


func _show_car(n: int, eye: Vector3) -> void:
	var node := _nodes[n]
	node.transform = cars[n]
	if is_turned(n):
		node.transform.basis = cars[n].basis * Basis(Vector3.UP, PI)
	node.show_for(eye.distance_to(cars[n].origin))
	var right := (side > 0.0) != is_turned(n)
	node.set_doors(0.0 if right else door, door if right else 0.0)


## What only counts close to [param eye]: bellows, windows and screens at second [param now].
func dress(now: float, delta: float, eye: Vector3, layout: MetroLayout) -> void:
	var nearest := INF
	for n: int in cars.size():
		var away := eye.distance_to(cars[n].origin)
		nearest = minf(nearest, away)
		if away > MetroCar.NEAR_TO:
			continue
		if n + 1 < cars.size():
			var there := (
				cars[n + 1] * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, MetroCar.COUPLING))
			)
			var end := 1.0 if is_turned(n) else -1.0
			_nodes[n].set_bellows(end, _nodes[n].transform.affine_inverse() * there)
		_tilt(n, delta)
	if fade < 1.0:
		fade = minf(fade + delta / FADE_S, 1.0)
		_show_mood()
	_look -= delta
	if _look > 0.0:
		return
	_look = SIGNS_EVERY
	if nearest < SIGNS_NEAR:
		_paint(now, layout)


func _tilt(n: int, delta: float) -> void:
	var mask := MetroCabin.mask(line.id, index, n)
	var changed := false
	for i: int in MetroCar.SASHES:
		var goal := float((mask >> i) & 1)
		if _sashes[n][i] != goal:
			_sashes[n][i] = move_toward(_sashes[n][i], goal, delta / TILT_S)
			changed = true
	if changed:
		_nodes[n].set_sashes(_sashes[n])


func _paint(now: float, layout: MetroLayout) -> void:
	var first := _signs == null
	if first:
		_signs = MetroSigns.create(line, layout)
		add_child(_signs)
		for node: MetroCar in _nodes:
			node.set_signs(_signs.material)
	var board: PackedInt32Array = line.native.call(&"board", line.id, index, now)
	_signs.show_board(board)
	if MetroSigns.mood(board) != mood:
		mood_before = mood
		mood = MetroSigns.mood(board)
		fade = 1.0 if first else 0.0
		_show_mood()


func _show_mood() -> void:
	for node: MetroCar in _nodes:
		node.set_mood(mood, mood_before, fade)


func _build_car(n: int) -> MetroCar:
	var out := MetroCar.create(line.kind, file_of(n, line.cars), null, line.color)
	add_child(out)
	return out
