class_name LoginBrake
extends RefCounted
## Throttles failed attempts per key (account): from [constant FREE] failures on the key is
## locked for 2^(n−FREE) s, at most [constant MAX_WAIT] s. Times in seconds (Unix).

const FREE := 5
const MAX_WAIT := 900.0
## The brake remembers at most this many keys (then the oldest drop out).
const MAX_KEYS := 10000

## Key → {fehler, bis}.
var _entries: Dictionary = {}


## Restliche Sperrzeit in s; 0 = frei.
func wait(key: String, now: float) -> float:
	var entry: Dictionary = _entries.get(key, {})
	return maxf(float(entry.get("bis", 0.0)) - now, 0.0)


func failed(key: String, now: float) -> void:
	if not _entries.has(key) and _entries.size() >= MAX_KEYS:
		_entries.erase(_entries.keys()[0])
	var entry: Dictionary = _entries.get(key, {"fehler": 0, "bis": 0.0})
	entry["fehler"] = int(entry["fehler"]) + 1
	var over := int(entry["fehler"]) - FREE
	if over >= 0:
		entry["bis"] = now + minf(pow(2.0, over), MAX_WAIT)
	_entries[key] = entry


func succeeded(key: String) -> void:
	_entries.erase(key)
