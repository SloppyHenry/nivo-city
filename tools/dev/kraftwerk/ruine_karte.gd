extends RefCounted
## A small empty map with the whole ruin of the power station on it, only for trying it out.

const DIR := "user://karten_e2e/ruine_probe"
const G := "ruine/ruine_"
## [model, x, z, rot]
const PLACED: Array[Array] = [
	["kuehlturm_1", 330.0, 350.0, 0.0],
	["kuehlturm_2", 440.0, 350.0, 0.0],
	["reaktor", 330.0, 240.0, 0.0],
	["schutzbau", 330.0, 240.0, 0.0],
	["halle", 235.0, 219.0, 0.0],
	["kontrolle", 235.0, 160.0, 0.0],
	["einlauf", 420.0, 200.0, 0.0],
	["werkstor", 240.0, 60.0, 0.0],
	["mauer_gerade", 252.0, 60.0, 0.0],
	["mauer_gerade", 258.0, 60.0, 0.0],
	["mauer_ecke", 261.0, 60.0, 0.0],
	["zaun_gerade", 228.0, 60.0, 0.0],
	["zaun_gerade", 222.0, 60.0, 0.0],
	["zaun_ecke", 219.0, 60.0, 0.0],
	["wachturm", 270.0, 72.0, 0.0],
]


## Writes the map and makes it the active one.
static func use() -> void:
	var map := MapTemplates.create(&"hauptachsen", 2, 1, "Ruine")
	MapStore.save_map(map, DIR)
	var path := DIR.path_join(MapData.FILE)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var list: Array = data["gebaeude"]["gesetzt"]
	for e: Array in PLACED:
		list.append({"key": G + str(e[0]), "x": e[1], "z": e[2], "rot": e[3]})
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	MapSource.active_dir = DIR
