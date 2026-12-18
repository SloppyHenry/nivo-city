class_name MapAutosave
extends Node
## Autosave in build mode: every [constant INTERVAL] s, when switching to play
## and when quitting. The snapshot is taken on the main thread, writing runs
## in a background task and never overwrites the main `karte.json`. Every write also keeps
## an older state in [MapVersions]; [method backup] does so before risky actions.

## A write run finished (result for status messages).
signal written(ok: bool)

const INTERVAL := 120.0
## Subfolder holding the backup of a named map.
const BACKUP_DIR := "autosave"
## ID of a backup without its own map.
const TEMP_PREFIX := "_autosave_"

var session: MapSession
## Duration of the last snapshot in ms (main thread).
var last_snapshot_ms := 0.0
## Duration of the last write in ms (background).
var last_write_ms := 0.0

var _elapsed := 0.0
var _task := -1
var _last_ok := false
var _last_hash := 0


func _process(delta: float) -> void:
	tick(delta)


## Advances the timer (called by the build mode or in tests).
func tick(delta: float) -> void:
	_poll()
	if session == null or not session.dirty:
		return
	_elapsed += delta
	if _elapsed >= INTERVAL:
		_elapsed = 0.0
		save()


## Takes a snapshot and starts writing; false on empty text or a
## running task. Deadlines never pile up.
func save() -> bool:
	if session == null or session.map == null or not session.dirty:
		return false
	if _task >= 0:
		return false
	_start(target_dir(), "auto")
	return true


## Keeps the current state as a version before a risky action (generate terrain, load a
## map, restore), also without changes; waits for a running write first.
func backup(reason: String) -> bool:
	if session == null or session.map == null:
		return false
	shutdown()
	_start("", reason)
	return true


func _start(autosave_dir: String, reason: String) -> void:
	var t0 := Time.get_ticks_usec()
	# Only the data copy on the main thread (≈ 0.5 ms); text and writing in the background.
	var snap: Dictionary = MapCodec.to_dict(session.map).duplicate(true)
	last_snapshot_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	var job := {"dir": autosave_dir, "base": base_dir(), "reason": reason}
	job["preview"] = (
		""
		if session.map_id.is_empty()
		else MapLibrary.user_dir(session.map_id).path_join(MapVersions.PREVIEW)
	)
	_task = WorkerThreadPool.add_task(_write.bind(snap, job))


## Finishes the background task and reports the result on the main thread.
func _poll() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	written.emit(_last_ok)


## On quit, waits for an open task exactly once.
func shutdown() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1


## Target folder: backup under the map, otherwise its own ID.
func target_dir() -> String:
	if session == null:
		return ""
	if not session.map_id.is_empty():
		return MapLibrary.user_dir(session.map_id).path_join(BACKUP_DIR)
	var safe := MapLibrary.make_id(session.display_name())
	return MapStore.USER_ROOT.path_join(TEMP_PREFIX + safe)


## Folder of the map whose versions are kept: the map itself or the temporary backup.
func base_dir() -> String:
	if session == null:
		return ""
	if not session.map_id.is_empty():
		return MapLibrary.user_dir(session.map_id)
	return target_dir()


func _write(snap: Dictionary, job: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var text := JSON.stringify(snap, "\t", false)
	var dir := str(job["dir"])
	_last_ok = dir.is_empty() or MapStore.save_text(text, dir)
	var h := text.hash()
	if h != _last_hash:
		var now := int(Time.get_unix_time_from_system())
		var reason := str(job["reason"])
		if not (
			MapVersions.write(text, str(job["base"]), reason, now, str(job["preview"])).is_empty()
		):
			_last_hash = h
	last_write_ms = float(Time.get_ticks_usec() - t0) / 1000.0
