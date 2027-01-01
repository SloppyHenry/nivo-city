class_name WaterOccupants
extends RefCounted
## Everything that is in the water right now (figures, cars, pets), reported each physics
## frame by its owner. Splashes, waves and sounds hang themselves on the signals.

## [param body] went into the water at [param pos] with [param velocity].
signal entered(body: Object, pos: Vector3, velocity: Vector3)
## [param body] left the water.
signal left(body: Object, pos: Vector3)
## [param body] went under ([param under] true) or came up again.
signal dived(body: Object, under: bool, pos: Vector3)
## A hand or foot of [param body] hit the surface at [param pos], [param strength] 0..1.
signal stroked(body: Object, pos: Vector3, strength: float)

## A report older than this many physics steps counts as out of the water (the owner was freed or
## stopped). Not by the clock: when one picture takes long, nobody can report meanwhile, and the
## water would stand in the boats.
const STALE_STEPS := 30


## One body in the water.
class Entry:
	extends RefCounted
	var body: Object
	var pos := Vector3.ZERO
	var velocity := Vector3.ZERO
	## How deep the reference point lies below the surface (m).
	var immersion := 0.0
	## Water level at the body.
	var level := 0.0
	var under := false
	## Reports its strokes itself ([method WaterOccupants.stroke]).
	var strokes := false
	var seen_step := 0


## Instance id -> [Entry].
var _list := {}


## Called by the owner every physics frame: [param immersion] <= 0 means out of the water.
## [param under] is true while the whole body is below the surface.
func report(
	body: Object, pos: Vector3, velocity: Vector3, immersion: float, level: float, under := false
) -> void:
	var id := body.get_instance_id()
	var e: Entry = _list.get(id)
	if immersion <= 0.0:
		if e != null:
			_list.erase(id)
			left.emit(body, pos)
		return
	if e == null:
		e = Entry.new()
		e.body = body
		_list[id] = e
		entered.emit(body, pos, velocity)
	if e.under != under:
		dived.emit(body, under, pos)
	e.pos = pos
	e.velocity = velocity
	e.immersion = immersion
	e.level = level
	e.under = under
	e.seen_step = Engine.get_physics_frames()


## The [param strokes] ([member SwimMotion.strokes]) of [param body] facing [param yaw] this frame.
func stroke(body: Object, yaw: float, strokes: Array[Vector4]) -> void:
	var e: Entry = _list.get(body.get_instance_id())
	if e == null:
		return
	e.strokes = true
	for s: Vector4 in strokes:
		var off := Vector3(s.y, 0.0, s.z).rotated(Vector3.UP, yaw)
		stroked.emit(body, Vector3(e.pos.x, e.level, e.pos.z) + off, s.w)


## The bodies in the water now (reports of freed or silent owners drop out).
func entries() -> Array[Entry]:
	var out: Array[Entry] = []
	var now := Engine.get_physics_frames()
	for id: int in _list.keys():
		var e: Entry = _list[id]
		if not is_instance_valid(e.body) or now - e.seen_step > STALE_STEPS:
			_list.erase(id)
			continue
		out.append(e)
	return out


func count() -> int:
	return entries().size()


func clear() -> void:
	_list.clear()
