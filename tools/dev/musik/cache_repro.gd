extends SceneTree
## Reproduces how the music download behaves when the source misbehaves (log on stdout).
##   ../tools/schwer.sh godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/musik/cache_repro.gd
## Cases: one failing answer, a download that hangs half way, the same URL asked twice.

const LIMIT_SECONDS := 25.0

var _server := FakeMusicServer.new()
var _cache := MusicCache.new()
var _log: Array[String] = []
var _clock := 0.0
var _case := 0
var _case_start := 0.0
var _results: Array[String] = []
var _url := ""


func _initialize() -> void:
	_server.start(18700)
	root.add_child(_cache)
	_cache.fetched.connect(_on_fetched)
	_next_case()


func _process(delta: float) -> bool:
	_clock += delta
	_server.poll()
	if _clock - _case_start > LIMIT_SECONDS:
		_say("no answer within %.0f s" % LIMIT_SECONDS)
		_end_case("HANGS")
	return false


func _next_case() -> void:
	_case += 1
	_case_start = _clock
	_log.clear()
	_server.hits.clear()
	var path: String = ["", "/flaky.mp3", "/stall.mp3", "/ok.mp3"][_case] if _case <= 3 else ""
	if path.is_empty():
		print("\n".join(_results))
		_server.stop()
		quit(0)
		return
	_url = _server.url(path)
	DirAccess.remove_absolute(MusicCache.path_of(_url))
	_say("case %d: fetch %s" % [_case, path])
	_cache.fetch(_url)
	if _case == 3:
		_cache.fetch(_url)  # the player asks again on every state change


func _on_fetched(url: String, path: String) -> void:
	_say("fetched -> '%s' after %.1f s" % [path.get_file(), _clock - _case_start])
	if _case == 3:
		# let a second download show up, if any
		await create_timer(1.5).timeout
	_end_case("OK" if not path.is_empty() else "FAILED, no retry")
	url = url


func _end_case(verdict: String) -> void:
	_results.append(
		"case %d %s: requests=%s %s" % [_case, verdict, _server.hits, "\n  ".join(_log)]
	)
	_next_case()


func _say(text: String) -> void:
	_log.append("[%5.1f s] %s" % [_clock - _case_start, text])
	print(_log[-1])
