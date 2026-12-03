class_name LoginBrake
extends RefCounted
## Bremst Fehlversuche je Schlüssel (Konto): ab [constant FREE] Fehlern ist der Schlüssel
## 2^(n−FREE) s gesperrt, höchstens [constant MAX_WAIT] s. Zeiten in Sekunden (Unix).

const FREE := 5
const MAX_WAIT := 900.0
## So viele Schlüssel merkt sich die Bremse höchstens (danach fallen die ältesten weg).
const MAX_KEYS := 10000

## Schlüssel → {fehler, bis}.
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
