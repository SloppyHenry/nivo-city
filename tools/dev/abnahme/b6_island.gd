class_name B6Island
extends RefCounted
## Test helper: Neontal v2 is healed; for findings with a place a detached street piece
## is added to the map and removed again (map untyped, as in the --script tests).

const FIRST_ID := 90001


static func add(map: Object) -> void:
	var nodes: Array = map.get("nodes")
	var segs: Array = map.get("segments")
	nodes.append({"id": FIRST_ID, "x": 600.0, "z": 600.0, "y": 0.0})
	nodes.append({"id": FIRST_ID + 1, "x": 660.0, "z": 600.0, "y": 0.0})
	segs.append(
		{
			"id": FIRST_ID,
			"a": FIRST_ID,
			"b": FIRST_ID + 1,
			"class": "MAIN",
			"kind": "strasse",
			"name": "Insel",
			"points": []
		}
	)


static func remove(map: Object) -> void:
	for key: String in ["nodes", "segments"]:
		var list: Array = map.get(key)
		for i: int in range(list.size() - 1, -1, -1):
			if int((list[i] as Dictionary).get("id", 0)) >= FIRST_ID:
				list.remove_at(i)
