extends RefCounted
## A small empty map with the whole power station on it, only for trying it out.

const DIR := "user://karten_e2e/kraftwerk_probe"
const G := "kraftwerk/kw_"
## [model, x, z, rot]
const PLACED: Array[Array] = [
	["wachen/bld_klinik", -150.0, 150.0, 0.0],
	["flughafen/xxl_control_tower_hq", -300.0, 250.0, 0.0],
	["kuehlturm", 330.0, 330.0, 0.0],
	["kuehlturm", 430.0, 330.0, 0.0],
	["reaktor", 330.0, 230.0, 0.0],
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
	var map := MapTemplates.create(&"hauptachsen", 2, 1, "Kraftwerk")
	MapStore.save_map(map, DIR)
	var path := DIR.path_join(MapData.FILE)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var list: Array = data["gebaeude"]["gesetzt"]
	for e: Array in PLACED:
		var key := str(e[0]) if str(e[0]).contains("/") else G + str(e[0])
		list.append({"key": key, "x": e[1], "z": e[2], "rot": e[3]})
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	MapSource.active_dir = DIR
