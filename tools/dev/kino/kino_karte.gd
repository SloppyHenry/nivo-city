extends RefCounted
## A copy of the bundled map with both cinemas on it, only for trying them out.

const DIR := "user://karten_e2e/kino_probe"
const LUMO := {"key": "freizeit/xxl_kino", "x": 467.4, "z": -394.0, "rot": 90.0}
const YARD := {"key": "freizeit/autokino", "x": 624.8, "z": -426.7, "rot": 3.5}


## Writes the copy and makes it the active map.
static func use() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var from := MapSource.NEONTAL_DIR.path_join(MapData.FILE)
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from))
	var placed: Array = map["gebaeude"]["gesetzt"]
	for entry: Dictionary in [LUMO, YARD]:
		if not placed.any(func(p: Dictionary) -> bool: return p["key"] == entry["key"]):
			placed.append(entry)
	var file := FileAccess.open(DIR.path_join(MapData.FILE), FileAccess.WRITE)
	file.store_string(JSON.stringify(map))
	file.close()
	MapSource.active_dir = DIR
