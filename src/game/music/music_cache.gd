class_name MusicCache
extends Node
## Fetches radio tracks (MP3) from the music server into `user://musik/` and keeps at most
## [constant LIMIT_BYTES] there, oldest download first out. One download at a time; a newer wish
## replaces a waiting one. A failed or stuck download is tried again a few times.

## The file [param url] is now at [param path]; "" if all tries failed.
signal fetched(url: String, path: String)

const DIR := "user://musik"
const LIMIT_BYTES := 400 * 1024 * 1024
const CHUNK_BYTES := 256 * 1024
const TRIES := 3
## Wait before the second try; the third waits twice as long.
const RETRY_SECONDS := 1.0
## Without a new byte for this long the download counts as stuck (slow lines may take longer
## in total).
const STALL_SECONDS := 10.0

var _http: HTTPRequest
var _busy_url: String = ""
var _wanted_url: String = ""
var _tries: int = 0
## Seconds until the next try, < 0 = none waiting.
var _retry_in: float = -1.0
var _bytes: int = 0
var _still: float = 0.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_http = HTTPRequest.new()
	# No thread: cancelling a stuck download would wait for its blocking read and freeze the game.
	_http.use_threads = false
	_http.download_chunk_size = CHUNK_BYTES
	add_child(_http)
	_http.request_completed.connect(_on_done)


## Local path of [param url]; also the target of its download.
static func path_of(url: String) -> String:
	var name := url.get_slice("://", 1).replace("/", "_").replace(":", "_").uri_decode()
	return DIR.path_join(name.validate_filename())


## A download is running or waiting for its next try.
func is_busy() -> bool:
	return not _busy_url.is_empty()


## Emits [signal fetched] at once if cached, otherwise after the download.
func fetch(url: String) -> void:
	if url == _busy_url:
		_wanted_url = ""
		return
	var path := path_of(url)
	if FileAccess.file_exists(path):
		fetched.emit(url, path)
		return
	_wanted_url = url
	if _busy_url.is_empty():
		_start()


func _start() -> void:
	_busy_url = _wanted_url
	_wanted_url = ""
	_tries = 0
	_try()


func _try() -> void:
	_tries += 1
	_retry_in = -1.0
	_bytes = 0
	_still = 0.0
	_http.download_file = path_of(_busy_url) + ".part"
	if _http.request(_busy_url) != OK:
		_failed("request")


func _process(delta: float) -> void:
	if _busy_url.is_empty():
		return
	if _retry_in >= 0.0:
		_retry_in -= delta
		if _retry_in < 0.0:
			_try()
		return
	var bytes := _http.get_downloaded_bytes()
	_still = 0.0 if bytes != _bytes else _still + delta
	_bytes = bytes
	if _still > STALL_SECONDS:
		_http.cancel_request()
		_failed("stuck at %d bytes" % bytes)


## Tries again later; gives up after [constant TRIES] or when another track is wanted by now.
func _failed(why: String) -> void:
	DirAccess.remove_absolute(path_of(_busy_url) + ".part")
	push_warning("Musik nicht geladen (%s, Versuch %d): %s" % [why, _tries, _busy_url])
	if _tries >= TRIES or not _wanted_url.is_empty():
		_finish("")
	else:
		_retry_in = RETRY_SECONDS * _tries


func _on_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var part := path_of(_busy_url) + ".part"
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_failed("%d/%d" % [result, code])
		return
	DirAccess.rename_absolute(part, path_of(_busy_url))
	_trim()
	_finish(path_of(_busy_url))


func _finish(path: String) -> void:
	var url := _busy_url
	_busy_url = ""
	fetched.emit(url, path)
	if _busy_url.is_empty() and not _wanted_url.is_empty():
		_start()


## Deletes the oldest downloads until the folder fits [constant LIMIT_BYTES].
func _trim() -> void:
	var files: Array[Array] = []
	var total := 0
	for name: String in DirAccess.get_files_at(DIR):
		if not name.ends_with(".mp3"):
			continue
		var path := DIR.path_join(name)
		var size := FileAccess.get_size(path)
		total += size
		files.append([FileAccess.get_modified_time(path), path, size])
	files.sort()
	while total > LIMIT_BYTES and files.size() > 1:
		var oldest: Array = files.pop_front()
		DirAccess.remove_absolute(oldest[1])
		total -= int(oldest[2])
