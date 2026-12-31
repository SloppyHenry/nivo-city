class_name Rides
extends Node3D
## All rides of the map. They stand where the houses of the plan stand and turn as [RideState] says.

const NAME := "Fahrgeschaefte"

static var _node: Rides = null

var _wheels: Array[BigWheel] = []
var _stamp := ""


## The rides among [param placed]; nothing for a server or without the library.
static func attach(life: CityLife, placed: Array[GlbPlacement]) -> void:
	if life.server or RideModel.plans().is_empty():
		return
	var node := life.get_node_or_null(NAME) as Rides
	if node == null:
		node = Rides.new()
		node.name = NAME
		node.process_physics_priority = -10  # before the figure walks
		life.add_child(node)
	node.place(placed)


static func all() -> Array[BigWheel]:
	return _node._wheels if _node != null and is_instance_valid(_node) else [] as Array[BigWheel]


func _enter_tree() -> void:
	_node = self


func _exit_tree() -> void:
	if _node == self:
		_node = null


func place(placed: Array[GlbPlacement]) -> void:
	var mine: Array[GlbPlacement] = []
	for p: GlbPlacement in placed:
		if RideModel.known(RideModel.key_of(p)):
			mine.append(p)
	var stamp := str(mine.map(func(p: GlbPlacement) -> String: return p.model + str(p.transform)))
	if stamp == _stamp:
		return
	_stamp = stamp
	for w: BigWheel in _wheels:
		w.queue_free()
	_wheels.clear()
	RideState.place(mine.map(WorksState.entry))
	for p: GlbPlacement in mine:
		var w := BigWheel.of(RideModel.key_of(p), p.transform)
		if w != null:
			_wheels.append(w)
			add_child(w)


func _physics_process(delta: float) -> void:
	if _wheels.is_empty():
		return
	var figure := InteriorHoist.figure
	if figure != null and not is_instance_valid(figure):
		figure = null
	for w: BigWheel in _wheels:
		w.before(figure)
	var people := PackedVector3Array()
	if figure != null:
		people.append(figure.global_position)
	RideState.step(delta, people)
	for w: BigWheel in _wheels:
		w.after(figure)
