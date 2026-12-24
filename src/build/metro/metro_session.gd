class_name MetroSession
extends RefCounted
## The subway of the open map while it is being built: keeps [code]MetroNative[/code] in step
## with [member MapData.metro] and turns every change into one step of the editor's history.
## Rules and shapes live in Rust; this only carries them to and fro.

## Something about the subway of the map changed (built, undone, changed by the AI).
signal changed

const NATIVE := &"MetroNative"

var native: RefCounted = null
## The last [signal changed] brought another subway (not only other surroundings).
var fresh_map := false
## Findings of the last check: {kind, id, error, text, advice, where, owner, fix}.
var findings: Array[Dictionary] = []
## Time for reading the surroundings and for the last step in ms.
var ground_ms := 0.0
var step_ms := 0.0

var _m: BuildMode
var _ground_stale := true
var _map_stale := true
var _own := false
## [member MapData.metro] as the native side knows it.
var _known := ""


func setup(m: BuildMode) -> void:
	_m = m
	if ClassDB.class_exists(NATIVE):
		native = ClassDB.instantiate(NATIVE)
	m.history.changed.connect(_on_history)


func is_ready() -> bool:
	return native != null


## Something may have changed outside: streets, houses and ground are read again.
func touch() -> void:
	_ground_stale = true
	_map_stale = true


## Brings the native side up to date; cheap when nothing changed. True if the net is new.
func sync() -> bool:
	if native == null or not _map_stale:
		return false
	_map_stale = false
	if _ground_stale:
		_ground_stale = false
		var t0 := Time.get_ticks_usec()
		var plan := _m.roads.editor.plan
		var around := MetroSurroundings.of(_m.map, _m.terrain.field, plan)
		native.call(&"set_map", around)
		ground_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	var now := _json(_m.map.metro)
	var fresh := now != _known
	if fresh:
		_known = now
		native.call(&"load_map", now)
	_check()
	fresh_map = fresh
	changed.emit()
	return fresh


## Stores what the native side holds now as history step [param label]; false if it is what the
## map already has.
func store(label: String) -> bool:
	var t0 := Time.get_ticks_usec()
	var text := str(native.call(&"stored"))
	var next: Dictionary = JSON.parse_string(text)
	next = MapMetro.stored(next)
	if _json(next) == _known:
		return false
	var before := MapState.capture(_m.map)
	_m.map.metro = next
	_known = _json(next)
	_own = true
	_m.history.record(label, before, MapState.capture(_m.map))
	_own = false
	_check()
	fresh_map = true
	step_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	changed.emit()
	return true


## Stations as {id, name, wand, module, ...}, lines as {id, name, farbe, halte, takt, wagen}.
func hall(id: int) -> Dictionary:
	return _by_id("bahnhoefe", id)


func line(id: int) -> Dictionary:
	return _by_id("linien", id)


func lines() -> Array:
	return _m.map.metro.get("linien", [])


func halls() -> Array:
	return _m.map.metro.get("bahnhoefe", [])


## Color of the first line that stops at [param station] (0: of the first line).
func color_of(station: int) -> Color:
	for l: Dictionary in lines():
		if station == 0 or stops_at(l, station):
			return color(l)
	return NeonPalette.NEON_CYAN


func wall_of(station: int) -> String:
	return str(hall(station).get("wand", "fliesen"))


## Everything that decides about colors and walls, as one text.
func look() -> String:
	return JSON.stringify([lines(), halls().map(func(h: Dictionary) -> Variant: return h["wand"])])


static func stops_at(line_data: Dictionary, station: int) -> bool:
	return (line_data["halte"] as Array).any(func(v: Variant) -> bool: return int(v) == station)


static func color(line_data: Dictionary) -> Color:
	return Color.from_string("#" + str(line_data["farbe"]), NeonPalette.NEON_CYAN)


func _by_id(key: String, id: int) -> Dictionary:
	for d: Dictionary in _m.map.metro.get(key, []):
		if int(d["id"]) == id:
			return d
	return {}


func _check() -> void:
	findings.assign(native.call(&"findings") as Array)


func _on_history() -> void:
	if not _own:
		touch()


static func _json(metro: Dictionary) -> String:
	return JSON.stringify(metro, "", true, true)
