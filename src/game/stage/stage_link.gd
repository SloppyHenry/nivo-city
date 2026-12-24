class_name StageLink
extends RefCounted
## What the desks in clubs and halls are set to, as the server reports it ([StageDesk]).

const LIGHT := 1
const SOUND := 2
const KEY := {LIGHT: "licht", SOUND: "ton"}

## Seconds of the server clock.
var clock: Callable = func() -> float: return 0.0
var venues: NightVenues
## {house id: {stand: {wer, stand}}}.
var _desks: Dictionary = {}
var _parsed: Dictionary[String, Dictionary] = {}


## The server's `pult_stand` ([StageMessage]).
func take(msg: Dictionary) -> void:
	if str(msg.get("typ", "")) == StageMessage.PULT_STAND:
		_desks = msg["pulte"]
		_parsed.clear()


## Settings for the lamps in [param house] (JSON); "" = the automatic show.
func light(house: String) -> String:
	var raw := _raw(house, LIGHT)
	if raw.is_empty():
		return ""
	var now := int(float(clock.call()) * 1000.0)
	return ClassDB.class_call_static(StageDesk.NATIVE, &"light", raw, now)


## Settings of the loudspeakers in [param house] (`Sound` in sound.rs); {} = none.
func sound(house: String) -> Dictionary:
	return _read(_raw(house, SOUND)).get(KEY[SOUND], {})


## Settings of the desk at stand [param stand] of [param house]: {licht, ton}; {} = untouched.
func desk(house: String, stand: int) -> Dictionary:
	var entry: Dictionary = _desks.get(house, {}).get(str(stand), {})
	return _read(str(entry.get("stand", "")))


## The desk in [param house] that controls [param what].
func _raw(house: String, what: int) -> String:
	var here: Dictionary = _desks.get(house, {})
	var venue := venues.venue(house) if not here.is_empty() else null
	if venue == null:
		return ""
	for key: String in here:
		var i := int(key)
		if i < venue.stands.size() and StageDesk.reach(str(venue.stands[i]["art"])) & what:
			return str(here[key]["stand"])
	return ""


func _read(raw: String) -> Dictionary:
	if raw.is_empty():
		return {}
	if not _parsed.has(raw):
		var out: Variant = JSON.parse_string(raw)
		_parsed[raw] = out if out is Dictionary else {}
	return _parsed[raw]
