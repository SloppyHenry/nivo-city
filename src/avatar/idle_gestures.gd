class_name IdleGestures
extends RefCounted
## Which gesture a figure standing still plays next, read from
## `resources/avatar/leerlauf_gesten.json`: situational ones (cold, a locked car) win while
## their situation holds, otherwise a weighted pick of the general ones that are due after how
## long the figure has stood, never the same one twice in a row. New gestures are a new row in
## that file.

const PATH := "res://resources/avatar/leerlauf_gesten.json"

static var _table: Array = []


## All gestures (rows of the file); [] if it can't be read.
static func table() -> Array:
	if _table.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if data is Dictionary:
			_table = (data as Dictionary).get("gesten", [])
	return _table


## The row with id [param id]; {} if unknown.
static func by_id(id: String) -> Dictionary:
	for g: Dictionary in table():
		if str(g.get("id", "")) == id:
			return g
	return {}


## Next gesture for situation [param context] (key → bool) after [param stood] seconds
## standing; [param last] is skipped when anything else fits. {} if none is due.
static func pick(
	context: Dictionary, stood: float, last: String, rng: RandomNumberGenerator
) -> Dictionary:
	var situational: Array = []
	var general: Array = []
	for g: Dictionary in table():
		if stood < float(g.get("ab", 0.0)):
			continue
		var when := str(g.get("wenn", ""))
		if when.is_empty():
			general.append(g)
		elif bool(context.get(when, false)):
			situational.append(g)
	var pool := situational if not situational.is_empty() else general
	if pool.size() > 1:
		pool = pool.filter(func(g: Dictionary) -> bool: return str(g.get("id", "")) != last)
	return _weighted(pool, rng)


static func _weighted(pool: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for g: Dictionary in pool:
		total += maxf(0.0, float(g.get("gewicht", 1.0)))
	if total <= 0.0:
		return {}
	var roll := rng.randf() * total
	for g: Dictionary in pool:
		roll -= maxf(0.0, float(g.get("gewicht", 1.0)))
		if roll <= 0.0:
			return g
	return pool.back()
