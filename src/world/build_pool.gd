class_name BuildPool
extends RefCounted
## Thread-Pool für reine Bau-Funktionen (T1.1): Die reine Arbeit läuft als
## WorkerThreadPool-Task, das Ergebnis landet mutex-geschützt in einem Dict;
## der Mainthread holt es per take() ab und baut Mesh/Node selbst.

## Maximal gleichzeitige Tasks je Pool.
const MAX_IN_FLIGHT := 2

var _mutex := Mutex.new()
var _tasks: Dictionary = {}
var _results: Dictionary = {}
var _build: Callable = Callable()


## Setzt die reine Bau-Funktion [fn]: fn.call(key) -> Variant, läuft im Worker-Thread.
func setup(fn: Callable) -> void:
	_build = fn


## Anzahl der laufenden Tasks.
func in_flight() -> int:
	return _tasks.size()


## Reicht [key] als Task ein, wenn ein Slot frei ist; false wenn voll oder schon vorhanden.
func submit(key: Variant) -> bool:
	if _tasks.size() >= MAX_IN_FLIGHT or _tasks.has(key) or _results.has(key):
		return false
	var task := WorkerThreadPool.add_task(func() -> void: _run(key))
	_tasks[key] = task
	return true


## Keys aller fertigen Ergebnisse (Mutex-geschützte Kopie).
func result_keys() -> Array:
	_mutex.lock()
	var keys: Array = _results.keys()
	_mutex.unlock()
	return keys


## true, wenn für [key] ein Ergebnis vorliegt.
func has_result(key: Variant) -> bool:
	_mutex.lock()
	var has: bool = _results.has(key)
	_mutex.unlock()
	return has


## Holt das Ergebnis von [key] ab und räumt den Task auf; null, wenn keins vorliegt.
func take(key: Variant) -> Variant:
	_mutex.lock()
	var done: bool = _results.has(key)
	var result: Variant = _results.get(key, null)
	_results.erase(key)
	_mutex.unlock()
	if done and _tasks.has(key):
		# Jeder Task muss genau einmal abgewartet werden, sonst bleibt er im
		# WorkerThreadPool hängen und Godot stürzt beim Beenden ab.
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
		_tasks.erase(key)
	return result


## Wartet auf alle laufenden Tasks (Anruf aus _exit_tree, keine Task-Leaks).
func wait_all() -> void:
	for task_id: int in _tasks.values():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_tasks.clear()


## Läuft im Worker-Thread: ruft die reine Bau-Funktion und legt das Ergebnis ab.
func _run(key: Variant) -> void:
	var result: Variant = _build.call(key)
	_mutex.lock()
	_results[key] = result
	_mutex.unlock()
