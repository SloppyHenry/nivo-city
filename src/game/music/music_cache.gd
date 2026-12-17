class_name MusicCache
extends Node
## Fetches radio tracks (MP3) from the music server into `user://musik/` and keeps at most
## [constant LIMIT_BYTES] there, oldest download first out. One download at a time; a newer wish
## replaces a waiting one.

## The file [param url] is now at [param path]; "" if the download failed.
signal fetched(url: String, path: String)

const DIR := "user://musik"
const LIMIT_BYTES := 400 * 1024 * 1024
const TIMEOUT := 60.0

var _http: HTTPRequest
var _busy_url: String = ""
var _wanted_url: String = ""


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_http = HTTPRequest.new()
	_http.timeout = TIMEOUT
	_http.use_threads = true
	add_child(_http)
	_http.request_completed.connect(_on_done)


## Local path of [param url]; also the target of its download.
static func path_of(url: String) -> String:
	var name := url.get_slice("://", 1).replace("/", "_").replace(":", "_").uri_decode()
	return DIR.path_join(name.validate_filename())


## Emits [signal fetched] at once if cached, otherwise after the download.
func fetch(url: String) -> void:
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
	_http.download_file = path_of(_busy_url) + ".part"
	if _http.request(_busy_url) != OK:
		_finish("")


func _on_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var part := path_of(_busy_url) + ".part"
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(part)
		push_warning("Musik nicht geladen (%d/%d): %s" % [result, code, _busy_url])
		_finish("")
		return
	DirAccess.rename_absolute(part, path_of(_busy_url))
	_trim()
	_finish(path_of(_busy_url))


func _finish(path: String) -> void:
	var url := _busy_url
	_busy_url = ""
	fetched.emit(url, path)
	if not _wanted_url.is_empty():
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
