class_name StepQueue
extends RefCounted
## Long work cut into steps, done in order: some on the main thread with a time budget per
## frame ([method run]), some in the background. [method finish] does all that is left at once,
## with the same result.

## Steps as [callable, whether it runs in the background].
var _steps: Array[Array] = []
var _task := -1


func is_empty() -> bool:
	return _steps.is_empty()


## A step on the main thread.
func add(job: Callable) -> void:
	_steps.append([job, false])


## A step on the main thread before all others still open (called from within a step).
func add_next(job: Callable) -> void:
	_steps.push_front([job, false])


## A step on the main thread that is called again and again as long as it returns true.
func add_while(job: Callable) -> void:
	add(func() -> void: _again(job))


## A step on a worker thread; the ones after it wait for it.
func add_background(job: Callable) -> void:
	_steps.append([job, true])


func _again(job: Callable) -> void:
	if job.call():
		_steps.push_front([func() -> void: _again(job), false])


## Goes on for [param budget_ms] (at least one step); true once nothing is left.
func run(budget_ms: float) -> bool:
	var t0 := Time.get_ticks_usec()
	while not _steps.is_empty():
		if _task >= 0:
			if not WorkerThreadPool.is_task_completed(_task):
				return false
			_join()
			continue
		if _steps[0][1]:
			_task = WorkerThreadPool.add_task(_steps[0][0] as Callable, false, "Schritt")
			return false
		(_steps.pop_front()[0] as Callable).call()
		if float(Time.get_ticks_usec() - t0) / 1000.0 >= budget_ms:
			break
	return _steps.is_empty()


## Does everything that is left right now.
func finish() -> void:
	while not _steps.is_empty():
		if _task >= 0:
			_join()
		else:
			(_steps.pop_front()[0] as Callable).call()


## Forgets the open steps; one running in the background is waited for.
func drop() -> void:
	if _task >= 0:
		_join()
	_steps.clear()


func _join() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_steps.pop_front()
