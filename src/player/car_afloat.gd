class_name CarAfloat
extends Node
## A car without a driver in deep water (child of the car's node): floats on, sinks and stays on
## the bed. For the cars of the other players; the own one has [CarWater].

## Left behind and never claimed by a parked car, it goes after this long (s).
const GONE_AFTER := 90.0
## A parked car takes over one drifting this close to its spot (m).
const SAME := 40.0

## Player id -> drifting car they just got out of.
static var _left: Dictionary[String, CarAfloat] = {}
## Player id -> their parked car that was on the bed before the drifting one was left.
static var _parked: Dictionary[String, CarAfloat] = {}

var plunge: CarPlunge
var _lit := true
var _id := ""
var _bubbles: CarBubbles


## Lets [param car] drift on with [param p]; [param id] set: [method claim] may take it over.
static func attach(car: Node3D, p: CarPlunge, id := "") -> CarAfloat:
	var a := CarAfloat.new()
	a.name = "Treibt"
	a.plunge = p
	a._id = id
	a._lit = p.lit
	car.add_child(a)
	car.set_meta(WaveSources.CAR_META, true)
	p.show_on(car)
	if not id.is_empty():
		_left[id] = a
	return a


## A car of player [param id] parked on the bed; the one they are still sitting in takes its place.
static func park(car: Node3D, p: CarPlunge, id: String) -> void:
	_parked[id] = attach(car, p)


## The driver [param id] leaves the drifting [param car]: a parked one goes on with [param p].
static func leave(car: Node3D, p: CarPlunge, id: String) -> void:
	var a: CarAfloat = _parked.get(id) if is_instance_valid(_parked.get(id)) else null
	if a == null or a.plunge.position.distance_to(p.position) > SAME:
		attach(car, p, id)
		return
	a.plunge = p
	a.set_physics_process(true)
	car.queue_free()


## State of the car player [param id] got out of near [param at]; its node goes. null: none.
static func claim(id: String, at: Vector2) -> CarPlunge:
	var a: CarAfloat = _left.get(id) if is_instance_valid(_left.get(id)) else null
	if a == null or Vector2(a.plunge.position.x, a.plunge.position.z).distance_to(at) > SAME:
		return null
	_left.erase(id)
	a.get_parent().queue_free()
	return a.plunge


func _exit_tree() -> void:
	if _left.get(_id) == self:
		_left.erase(_id)


func _physics_process(delta: float) -> void:
	if plunge.rests() and _id.is_empty():
		set_physics_process(false)
		return
	plunge.step(delta)
	var car := get_parent() as Node3D
	plunge.show_on(car)
	plunge.report(car)
	if _bubbles == null:
		_bubbles = CarBubbles.attach(car)
	_bubbles.show_for(plunge)
	if plunge.lit != _lit:
		_lit = plunge.lit
		CarPlunge.light(car, _lit)
	if not _id.is_empty() and plunge.time > GONE_AFTER:
		car.queue_free()
