class_name CitizenBrain
extends RefCounted
## Verhalten einer Person: reine Logik ohne Nodes.
##
## Die Person läuft auf dem [SidewalkGraph]; Straßen werden nur über Überwege
## gequert, und nur wenn der Ampel-Controller das Queren erlaubt ([method
## TrafficLightController.can_pedestrian_start]). Das Gehirn kennt nur den
## Graphen und den Controller als Schnittstelle.

## Ein Knoten gilt als erreicht, wenn die Distanz unter diesem Wert fällt.
const ARRIVE_EPSILON: float = 0.001
## Wahrscheinlichkeit für eine Pause nach dem Erreichen eines Knotens.
const PAUSE_CHANCE: float = 0.12
## Min- und Max-Dauer einer Pause in Sekunden.
const PAUSE_TIME := Vector2(1.0, 3.5)
## Zustand: läuft eine Kante des Graphen.
const STATE_WALK: StringName = &"walk"
## Zustand: wartet vor einem Überweg auf Grün.
const STATE_WAIT: StringName = &"wait"
## Zustand: quert einen Überweg.
const STATE_CROSS: StringName = &"cross"
## Zustand: steht kurz still.
const STATE_PAUSE: StringName = &"pause"

## Position der Person in der xz-Ebene.
var position: Vector2 = Vector2.ZERO
## Blickrichtung, normiert.
var heading: Vector2 = Vector2(0.0, 1.0)
## True nur beim Laufen oder Queren; false beim Warten oder Pausieren.
var moving: bool = false
## Laufgeschwindigkeit in m/s.
var speed: float = 1.0
## Die Zustandsmaschine des Verhaltens.
var machine: StateMachine
## Knoten, auf dem die Person gerade steht.
var current_node: int = 0
## Knoten, auf den die Person läuft.
var target_node: int = 0
## Vorher besuchter Knoten (-1 am Start).
var previous_node: int = -1
## Überweg-Index der aktuellen Etappe (-1 ohne Überweg).
var pending_crossing: int = -1
## Kennnummer dieser Person.
var walker_id: int = 0

## Quert gerade (nur ohne Zustandsmaschine gesetzt: Person rechnet in Rust).
var native_crossing := false

## Der Gehweg-Graph.
var _graph: SidewalkGraph
## Der Ampel-Controller.
var _traffic: TrafficLightController
## Der Zufallsgenerator dieser Person.
var _rng: RandomNumberGenerator


## Setzt Felder, baut die Maschine und startet die erste Etappe.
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


## Quert die Person gerade eine Straße?
func is_crossing() -> bool:
	if machine == null:
		return native_crossing
	return machine.current_name == STATE_CROSS


## Übergibt die Framezeit an die Maschine.
func update(delta: float) -> void:
	machine.update(delta)


## Baut die Maschine ab, damit das Referenzzyklus Maschine↔Zustanden aufgelöst wird.
func teardown() -> void:
	if machine != null:
		machine.detach()
		machine = null
	_graph = null
	_traffic = null
	_rng = null


## Wählt den nächsten Knoten und merkt den Überweg der neuen Etappe.
func _choose_next() -> void:
	var next: int = _graph.pick_next(current_node, previous_node, _rng)
	target_node = next
	pending_crossing = _graph.crossing_between(current_node, next)


## Startet eine neue Etappe und liefert deren Folgezustand.
func begin_leg() -> StringName:
	_choose_next()
	if pending_crossing >= 0:
		return STATE_WAIT
	return STATE_WALK


## Bewegt die Position höchstens speed * delta zum Zielknoten.
## Liefert true, wenn das Ziel erreicht ist.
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


## Blickrichtung zum aktuellen Zielknoten.
func face_target() -> void:
	var dir: Vector2 = _graph.nodes[target_node] - position
	if dir.length() > ARRIVE_EPSILON:
		heading = dir.normalized()


## Markiert die Ankunft: der Zielknoten wird der aktuelle Knoten.
func arrive() -> void:
	previous_node = current_node
	current_node = target_node


## Sekunden, die das Queren der aktuellen Kante dauern würde.
func needed_seconds() -> float:
	return _graph.edge_length(current_node, target_node) / speed


## Darf die Person den an der Etappe geplanten Überweg jetzt betreten?
func may_start_crossing() -> bool:
	return _traffic.can_pedestrian_start(pending_crossing, needed_seconds())


## Der Überweg der aktuellen Etappe.
func crosswalk() -> Crosswalk:
	return _traffic.crosswalks[pending_crossing]


## Der Überweg mit einer festen Überweg-Num.
func crosswalk_at(crossing_id: int) -> Crosswalk:
	return _traffic.crosswalks[crossing_id]


## Dauer einer zufälligen Pause.
func random_pause() -> float:
	return _rng.randf_range(PAUSE_TIME.x, PAUSE_TIME.y)


## Soll die Person nach einer erreichten Kante kurz pausieren?
func wants_pause() -> bool:
	return _rng.randf() < PAUSE_CHANCE


## Zustand: läuft die aktuelle Kante bis zum Zielknoten.
class WalkState:
	extends State
	var brain: CitizenBrain

	## Zustand mit Referenz auf das Gehirn.
	func _init(b: CitizenBrain) -> void:
		brain = b

	## Beim Betreten läuft die Person.
	func enter() -> void:
		brain.moving = true

	## Bewegt und meldet nach der Ankunft den Folgezustand.
	func update(delta: float) -> void:
		if not brain.step_toward(delta):
			return
		brain.arrive()
		var next: StringName = brain.begin_leg()
		if brain.wants_pause():
			finished.emit(STATE_PAUSE)
		else:
			finished.emit(next)


## Zustand: steht kurz still und wählt danach die neue Etappe.
class PauseState:
	extends State
	var brain: CitizenBrain
	## Restzeit der Pause in Sekunden.
	var left: float = 0.0

	## Zustand mit Referenz auf das Gehirn.
	func _init(b: CitizenBrain) -> void:
		brain = b

	## Beim Betreten steht die Person still.
	func enter() -> void:
		brain.moving = false
		left = brain.random_pause()

	## Zählt die Pause herunter und wählt danach die neue Etappe.
	func update(delta: float) -> void:
		left -= delta
		if left <= 0.0:
			var next: StringName = brain.begin_leg()
			finished.emit(next)


## Zustand: wartet vor einem Überweg auf ein Quersignal.
class WaitState:
	extends State
	var brain: CitizenBrain

	## Zustand mit Referenz auf das Gehirn.
	func _init(b: CitizenBrain) -> void:
		brain = b

	## Beim Betreten steht die Person still und blickt zum Ziel.
	func enter() -> void:
		brain.moving = false
		brain.face_target()

	## Wechselt zum Queren, sobald die Ampel das Queren erlaubt.
	func update(_delta: float) -> void:
		if brain.may_start_crossing():
			finished.emit(STATE_CROSS)


## Zustand: quert den Überweg der aktuellen Etappe.
class CrossState:
	extends State
	var brain: CitizenBrain
	## Überweg-Num, die dieser Zustand betreten hat.
	var cw_id: int = -1

	## Zustand mit Referenz auf das Gehirn.
	func _init(b: CitizenBrain) -> void:
		brain = b

	## Beim Betreten wird der gemerkte Überweg betreten.
	func enter() -> void:
		brain.moving = true
		cw_id = brain.pending_crossing
		brain.crosswalk().enter(brain.walker_id)

	## Quert und meldet nach der Ankunft den Folgezustand.
	func update(delta: float) -> void:
		if not brain.step_toward(delta):
			return
		brain.crosswalk().leave(brain.walker_id)
		brain.arrive()
		var next: StringName = brain.begin_leg()
		finished.emit(next)

	## Verlässt den gemerkten Überweg sicher; leave darf mehrfach sein.
	func exit() -> void:
		if cw_id >= 0:
			brain.crosswalk_at(cw_id).leave(brain.walker_id)
