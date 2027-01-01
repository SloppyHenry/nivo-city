class_name ServerStats
extends RefCounted
## Game server metrics for the admin service: tick time, CPU share, memory,
## messages and bytes per second. CPU only on Linux (`/proc/self/stat`), otherwise −1.

const CLOCK_TICKS := 100.0

var _ticks_ms: Array[float] = []
var _last_messages: int = 0
var _last_bytes: int = 0
var _last_cpu: float = -1.0
var _last_time_ms: int = Time.get_ticks_msec()


## Records the duration of a server tick in milliseconds.
func tick_took(ms: float) -> void:
	_ticks_ms.append(ms)


## Measurement since the last call; a new period starts afterwards.
## [param needs] is what the running map asks of a guest's game ([method MapFeatures.for_guests]);
## the server list marks servers whose map a game can't load.
func sample(
	online: int, messages: int, bytes: int, map_id: String, uptime: int, needs: Dictionary = {}
) -> Dictionary:
	var now := Time.get_ticks_msec()
	var seconds := maxf((now - _last_time_ms) / 1000.0, 0.001)
	var sum := 0.0
	var peak := 0.0
	for t: float in _ticks_ms:
		sum += t
		peak = maxf(peak, t)
	var out := {
		"typ": "messwerte",
		"online": online,
		"tick_ms": sum / maxf(_ticks_ms.size(), 1.0),
		"tick_max_ms": peak,
		"cpu": _cpu(seconds),
		"speicher": OS.get_static_memory_usage(),
		"nachrichten_s": (messages - _last_messages) / seconds,
		"bytes_s": (bytes - _last_bytes) / seconds,
		"laufzeit": uptime,
		"karte": map_id,
		"kartenformat": MapFeatures.capability(),
	}
	if not needs.is_empty():
		out["karte_format"] = needs
	_ticks_ms.clear()
	_last_messages = messages
	_last_bytes = bytes
	_last_time_ms = now
	return out


## Percent of one core since the last call; −1 if unknown.
func _cpu(seconds: float) -> float:
	var text := FileAccess.get_file_as_string("/proc/self/stat")
	if text.is_empty():
		return -1.0
	var fields := text.substr(text.rfind(")") + 2).split(" ")
	if fields.size() < 13:
		return -1.0
	var used := (fields[11].to_float() + fields[12].to_float()) / CLOCK_TICKS
	var share := -1.0 if _last_cpu < 0.0 else (used - _last_cpu) / seconds * 100.0
	_last_cpu = used
	return share
