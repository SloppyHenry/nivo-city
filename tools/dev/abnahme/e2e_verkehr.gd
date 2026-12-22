extends RefCounted
## Counts the `verkehr` packets a headless guest gets ([code]g1b_client.gd[/code]): readable
## and unreadable ones, and the most cars and people in one.

var _seen := {"gut": 0, "kaputt": 0, "autos": 0, "leute": 0}


func take(text: String) -> void:
	var state := TrafficCodec.unpack(TrafficCodec.from_text(text))
	_seen["kaputt" if state.is_empty() else "gut"] += 1
	for key: String in ["autos", "leute"]:
		_seen[key] = maxi(_seen[key], (state.get(key, {}) as Dictionary).size())


## The guest got cars from the server and could read every packet. The people are only
## printed: without a camera the server does not spread them, so nobody may be near.
func ok() -> bool:
	print("E2E MESSUNG Leute im Umkreis: höchstens %d" % _seen["leute"])
	return _seen["kaputt"] == 0 and _seen["autos"] > 0


func _to_string() -> String:
	return str(_seen)
