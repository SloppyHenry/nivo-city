class_name CitizenBrain
extends RefCounted
## Behaviour of a person: pure logic without nodes.
##
## The person walks on the [SidewalkGraph]; streets are crossed only at crossings,
## and only if the light controller allows crossing ([method
## TrafficLightController.can_pedestrian_start]). The brain knows only the
## graph and the controller as interfaces.

## A node counts as reached when the distance falls below this value.
const ARRIVE_EPSILON: float = 0.001
## Probability of a pause after reaching a node.
const PAUSE_CHANCE: float = 0.12
## Minimum and maximum duration of a pause in seconds.
const PAUSE_TIME := Vector2(1.0, 3.5)
## State: walks an edge of the graph.
const STATE_WALK: StringName = &"walk"
## State: waits for green in front of a crossing.
const STATE_WAIT: StringName = &"wait"
## State: crosses a crossing.
const STATE_CROSS: StringName = &"cross"
## Zustand: steht kurz still.
const STATE_PAUSE: StringName = &"pause"

## Position of the person in the xz plane.
var position: Vector2 = Vector2.ZERO
## Heading, normalised.
var heading: Vector2 = Vector2(0.0, 1.0)
## True only while walking or crossing; false while waiting or pausing.
var moving: bool = false
## Walking speed in m/s.
var speed: float = 1.0
## The state machine of the behaviour.
var machine: StateMachine
## Node the person is standing on right now.
var current_node: int = 0
## Node the person is walking to.
var target_node: int = 0
## Vorher besuchter Knoten (-1 am Start).
var previous_node: int = -1
## Crossing index of the current leg (-1 without a crossing).
var pending_crossing: int = -1
## Kennnummer dieser Person.
var walker_id: int = 0

## Currently crossing (set only without a state machine: the person computes in Rust).
var native_crossing := false

## Der Gehweg-Graph.
var _graph: SidewalkGraph
## Der Ampel-Controller.
var _traffic: TrafficLightController
## Der Zufallsgenerator dieser Person.
var _rng: RandomNumberGenerator


## Sets fields, builds the machine and starts the first leg.
func setup(
	graph: SidewalkGraph,
	traffic: TrafficLightController,
	rng: RandomNumberGenerator,
	id: int,
	walk_speed: float,
	start_node: int
) -> void:
	_graph = graph
	_traffic = traffic
	_rng = rng
	walker_id = id
	speed = walk_speed
	position = graph.nodes[start_node]
	current_node = start_node
	previous_node = -1
	machine = StateMachine.new()
	machine.add(STATE_WALK, WalkState.new(self))
	machine.add(STATE_WAIT, WaitState.new(self))
	machine.add(STATE_CROSS, CrossState.new(self))
	machine.add(STATE_PAUSE, PauseState.new(self))
	var first: StringName = begin_leg()
	machine.start(first)


## Is the person crossing a street right now?
func is_crossing() -> bool:
	if machine == null:
		return native_crossing
	return machine.current_name == STATE_CROSS


## Passes the frame time to the machine.
func update(delta: float) -> void:
	machine.update(delta)


## Tears down the machine so the machine↔state reference cycle is broken.
func teardown() -> void:
	if machine != null:
		machine.detach()
		machine = null
	_graph = null
	_traffic = null
	_rng = null


## Picks the next node and remembers the crossing of the new leg.
func _choose_next() -> void:
	var next: int = _graph.pick_next(current_node, previous_node, _rng)
	target_node = next
	pending_crossing = _graph.crossing_between(current_node, next)


## Starts a new leg and returns its following state.
func begin_leg() -> StringName:
	_choose_next()
	if pending_crossing >= 0:
		return STATE_WAIT
	return STATE_WALK


## Moves the position at most speed * delta towards the target node.
## Returns true when the target is reached.
func step_toward(delta: float) -> bool:
	moving = true
	var dest: Vector2 = _graph.nodes[target_node]
	var dir: Vector2 = dest - position
	var dist: float = dir.length()
	if dist > ARRIVE_EPSILON:
		heading = dir.normalized()
	var travel: float = speed * delta
	if dist <= travel:
		position = dest
		return true
	position += dir.normalized() * travel
	return false


## Heading towards the current target node.
func face_target() -> void:
	var dir: Vector2 = _graph.nodes[target_node] - position
	if dir.length() > ARRIVE_EPSILON:
		heading = dir.normalized()


## Marks the arrival: the target node becomes the current node.
func arrive() -> void:
	previous_node = current_node
	current_node = target_node


## Seconds crossing the current edge would take.
func needed_seconds() -> float:
	return _graph.edge_length(current_node, target_node) / speed


## May the person enter the crossing planned for the leg now?
func may_start_crossing() -> bool:
	return _traffic.can_pedestrian_start(pending_crossing, needed_seconds())


## The crossing of the current leg.
func crosswalk() -> Crosswalk:
	return _traffic.crosswalks[pending_crossing]


## The crossing with a fixed crossing number.
func crosswalk_at(crossing_id: int) -> Crosswalk:
	return _traffic.crosswalks[crossing_id]


## Duration of a random pause.
func random_pause() -> float:
	return _rng.randf_range(PAUSE_TIME.x, PAUSE_TIME.y)


## Should the person pause briefly after reaching an edge?
func wants_pause() -> bool:
	return _rng.randf() < PAUSE_CHANCE


## State: walks the current edge to the target node.
class WalkState:
	extends State
	var brain: CitizenBrain

	## State with a reference to the brain.
	func _init(b: CitizenBrain) -> void:
		brain = b

	## On entering, the person walks.
	func enter() -> void:
		brain.moving = true

	## Moves and reports the following state after arrival.
	func update(delta: float) -> void:
		if not brain.step_toward(delta):
			return
		brain.arrive()
		var next: StringName = brain.begin_leg()
		if brain.wants_pause():
			finished.emit(STATE_PAUSE)
		else:
			finished.emit(next)


## State: stands still briefly and then picks the new leg.
class PauseState:
	extends State
	var brain: CitizenBrain
	## Remaining time of the pause in seconds.
	var left: float = 0.0

	## State with a reference to the brain.
	func _init(b: CitizenBrain) -> void:
		brain = b

	## On entering, the person stands still.
	func enter() -> void:
		brain.moving = false
		left = brain.random_pause()

	## Counts the pause down and then picks the new leg.
	func update(delta: float) -> void:
		left -= delta
		if left <= 0.0:
			var next: StringName = brain.begin_leg()
			finished.emit(next)


## State: waits in front of a crossing for a cross signal.
class WaitState:
	extends State
	var brain: CitizenBrain

	## State with a reference to the brain.
	func _init(b: CitizenBrain) -> void:
		brain = b

	## On entering, the person stands still and looks towards the target.
	func enter() -> void:
		brain.moving = false
		brain.face_target()

	## Switches to crossing as soon as the light allows crossing.
	func update(_delta: float) -> void:
		if brain.may_start_crossing():
			finished.emit(STATE_CROSS)


## State: crosses the crossing of the current leg.
class CrossState:
	extends State
	var brain: CitizenBrain
	## Crossing number this state has entered.
	var cw_id: int = -1

	## State with a reference to the brain.
	func _init(b: CitizenBrain) -> void:
		brain = b

	## On entering, the remembered crossing is entered.
	func enter() -> void:
		brain.moving = true
		cw_id = brain.pending_crossing
		brain.crosswalk().enter(brain.walker_id)

	## Crosses and reports the following state after arrival.
	func update(delta: float) -> void:
		if not brain.step_toward(delta):
			return
		brain.crosswalk().leave(brain.walker_id)
		brain.arrive()
		var next: StringName = brain.begin_leg()
		finished.emit(next)

	## Leaves the remembered crossing safely; leave may be called more than once.
	func exit() -> void:
		if cw_id >= 0:
			brain.crosswalk_at(cw_id).leave(brain.walker_id)
