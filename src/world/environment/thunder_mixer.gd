class_name ThunderMixer
extends RefCounted
## Mixes a thunder of its own for every strike from the blocks in [constant SoundPaths.THUNDER_DIR]
## ([code]ThunderNative[/code] in Rust), on a worker thread while the sound is still on its way.

const NATIVE := &"ThunderNative"

var _native: RefCounted
## Blocks still being read, then the task that hands them over.
var _requested := PackedStringArray()
var _loading := -1
## Jobs whose task has not been collected yet: {task, strike, data}.
var _jobs: Array[Dictionary] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for path: String in _requested:
			ResourceLoader.load_threaded_get(path)  # a request has to be collected
		if _loading >= 0:
			WorkerThreadPool.wait_for_task_completion(_loading)
		for job: Dictionary in _jobs:
			if job["task"] >= 0:
				WorkerThreadPool.wait_for_task_completion(job["task"])


static func block_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for kind: String in SoundPaths.THUNDER_BLOCKS:
		for i in SoundPaths.THUNDER_BLOCKS[kind]:
			out.append("%s%s_%d.wav" % [SoundPaths.THUNDER_DIR, kind, i + 1])
	return out


## Loads the blocks in the background (once).
func prepare() -> void:
	if _native != null or not ClassDB.class_exists(NATIVE):
		return
	_native = ClassDB.instantiate(NATIVE)
	_requested = block_paths()
	for path: String in _requested:
		ResourceLoader.load_threaded_request(path)


## Orders the thunder of [param strike]; ask [method is_done], then [method collect].
func order(strike: Dictionary) -> Dictionary:
	prepare()
	var job := {"task": -1, "strike": strike, "data": PackedByteArray()}
	if _native != null:
		_jobs.append(job)
		_start_waiting()
	return job


func is_done(job: Dictionary) -> bool:
	_start_waiting()
	return _native == null or (job["task"] >= 0 and WorkerThreadPool.is_task_completed(job["task"]))


## The finished thunder; null without the library.
func collect(job: Dictionary) -> AudioStreamWAV:
	if job["task"] < 0:
		return null
	WorkerThreadPool.wait_for_task_completion(job["task"])
	_jobs = _jobs.filter(func(other: Dictionary) -> bool: return not is_same(other, job))
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = ClassDB.class_call_static(NATIVE, &"rate")
	sound.data = job["data"]
	return sound


## Blocks until everything ordered is mixed (tests).
func wait_all() -> void:
	while not _jobs.all(is_done):
		OS.delay_msec(1)


## Mixing starts once the blocks are there: until then only the loader may touch them.
func _start_waiting() -> void:
	if not _requested.is_empty() and not _hand_over():
		return
	if _loading >= 0:
		if not WorkerThreadPool.is_task_completed(_loading):
			return
		WorkerThreadPool.wait_for_task_completion(_loading)
		_loading = -1
	for job: Dictionary in _jobs:
		if job["task"] < 0:
			job["task"] = WorkerThreadPool.add_task(_mix.bind(_native, job))


## False while blocks are still being read; then a task converts them.
func _hand_over() -> bool:
	for path: String in _requested:
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	var blocks: Array[AudioStreamWAV] = []
	var kinds := PackedStringArray()
	for path: String in _requested:
		blocks.append(ResourceLoader.load_threaded_get(path) as AudioStreamWAV)
		kinds.append(path.get_file().get_slice("_", 0))
	_requested.clear()
	_loading = WorkerThreadPool.add_task(_add_blocks.bind(_native, kinds, blocks))
	return true


static func _add_blocks(
	native: RefCounted, kinds: PackedStringArray, blocks: Array[AudioStreamWAV]
) -> void:
	for i in blocks.size():
		if blocks[i] != null:
			native.call(&"add_block", kinds[i], blocks[i].data)


static func _mix(native: RefCounted, job: Dictionary) -> void:
	var strike: Dictionary = job["strike"]
	job["data"] = native.call(&"mix", strike["entfernung"], strike["staerke"], strike["keim"])
