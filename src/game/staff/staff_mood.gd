class_name StaffMood
extends RefCounted
## How a building with staff is doing: calm, or an alarm with its beginning and end on the server
## clock, and how the works run. Buildings of the power station follow its control room
## ([WorksState], on the server [WorksDesk]); all others are always calm.

const WORKS := "kraftwerk"
const CONTROL := "kraftwerk/kw_kontrolle"
const POWER := "leistung"
const ALARMS: Array[String] = ["notabschaltung", "sirene"]
const NORMAL := "normal"
const ALARM := "alarm"
## By the position of [constant POWER].
const BY_POWER: Array[String] = ["aus", "halb", NORMAL]
## When an alarm that is over began is not known any more: so long (s) before its end.
const LASTED := 60.0
## An alarm this long ago (s) has no effect any more.
const FORGOTTEN := 900.0

var state := NORMAL
## Seconds of the server clock, NAN without an alarm or while it still goes on.
var on := NAN
var off := NAN


## The mood at [param seconds]. [param device] tells for a machine of the control room
## [position, seconds since it got there].
static func at(seconds: float, device: Callable) -> StaffMood:
	var out := StaffMood.new()
	out.state = BY_POWER[clampi(int(device.call(POWER)[0]), 0, 2)]
	var ended := INF
	for name: String in ALARMS:
		var now: Array = device.call(name)
		var age := float(now[1])
		if int(now[0]) == 0:
			ended = minf(ended, age)
		elif is_nan(out.on) or seconds - age < out.on:
			out.on = seconds - age
	if not is_nan(out.on):
		out.state = ALARM
	elif ended < FORGOTTEN:
		out.off = seconds - ended
		out.on = out.off - LASTED
	return out


## The control room that belongs to a building [param key] at [param here]: the nearest of
## [param controls] ({id: origin}); "" if there is none or it is no part of a power station.
static func control_of(key: String, here: Vector3, controls: Dictionary) -> String:
	var best := ""
	if not key.begins_with(WORKS + "/"):
		return best
	var near := WorksMachines.SAME_WORKS
	for id: String in controls:
		var far := here.distance_to(controls[id])
		if far < near:
			near = far
			best = id
	return best
