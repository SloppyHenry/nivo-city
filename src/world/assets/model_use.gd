class_name ModelUse
extends RefCounted
## Which models a city planning run asked for. The plan cache stores them with their state
## ([method state]) and is valid as long as none of them changed; a new or rebuilt model the
## map does not use leaves it alone. Models that were missing count too, so adding one of
## them plans again.

static var _asked: Dictionary[String, bool] = {}
static var _on := false
static var _lock := Mutex.new()


## Starts noting models.
static func begin() -> void:
	_lock.lock()
	_asked.clear()
	_on = true
	_lock.unlock()


## Notes [param key] ("group/model") while a run is on.
static func note(key: String) -> void:
	if not _on:
		return
	_lock.lock()
	_asked[key] = true
	_lock.unlock()


## Ends the run: model key -> [method state].
static func finish() -> Dictionary:
	_lock.lock()
	_on = false
	var out := {}
	for key: String in _asked:
		out[key] = state(key)
	_asked.clear()
	_lock.unlock()
	return out


## Everything of the model that planning reads: GLB size, record in [BuildingMeta] (the
## dedicated server plans from it) and fixed rectangle.
static func state(key: String) -> int:
	var file := FileAccess.open(BuildingAssets.path(key), FileAccess.READ)
	var size := 0 if file == null else file.get_length()
	return hash([size, BuildingMeta.stored(key), PlanRects.of(key)])


## Whether every model in [param models] ([method finish]) is still the same.
static func is_current(models: Variant) -> bool:
	if not models is Dictionary:
		return false
	for key: Variant in models:
		if not key is String or state(key as String) != (models as Dictionary)[key]:
			return false
	return true
