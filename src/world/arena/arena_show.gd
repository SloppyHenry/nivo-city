class_name ArenaShow
extends Node
## Runs an [ArenaHall] by the clock: tonight's bands on the LED walls and the audience. The
## rules are in Rust (`arena`), so every player sees the same.

const NATIVE := &"ArenaNative"
const TICK_S := 0.5

var hall: ArenaHall
## Seconds of the server clock and hours ([method Arena.hours]).
var clock: Callable = func() -> float: return 0.0
var hours: Callable = func() -> float: return 0.0
## What goes on now (`ArenaNative.moment`).
var moment: Dictionary = {}
var audience: ArenaAudience
var _rules: RefCounted
var _until := 0.0


static func of(p_hall: ArenaHall) -> ArenaShow:
	var out := ArenaShow.new()
	out.name = "Programm"
	out.hall = p_hall
	if p_hall.is_built():
		out._start()
	else:
		p_hall.built.connect(out._start)
	return out


## The same number for the same place on every computer.
static func seed_of(xf: Transform3D) -> int:
	return roundi(xf.origin.x) * 73856093 ^ roundi(xf.origin.z) * 19349663


func _start() -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	var number := seed_of(hall.transform)
	_rules = ClassDB.class_call_static(
		NATIVE, &"create", number, hall.seats, ArenaAudience.colors()
	)
	audience = ArenaAudience.new()
	audience.name = "Publikum"
	audience.hall = hall
	audience.rules = _rules
	hall.add_child(audience)


func _process(delta: float) -> void:
	if _rules == null:
		return
	_until -= delta
	if _until <= 0.0:
		_until = TICK_S
		refresh()
	var cam := get_viewport().get_camera_3d()
	var inside := cam != null and hall.is_inside(cam.global_position)
	if inside:
		audience.seconds = clock.call()
		audience.hours = hours.call()
		audience.advance(delta, hall.local(cam.global_position), moment["energie"])
	elif audience.visible:
		audience.clear()
	audience.visible = inside


## Tonight's bands as of now on all walls.
func refresh() -> void:
	var first := moment.is_empty()
	moment = _rules.call(&"moment", hours.call())
	hall.light.follow(moment["energie"], first)
	for wall: BandWall in hall.walls:
		var label := String(wall.node.name)
		var outside := label.begins_with("led_aussen") or label.begins_with("led_platz")
		wall.show_band(moment["aussen" if outside else "buehne"])
