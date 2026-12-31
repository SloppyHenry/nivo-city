extends RefCounted
## A small map with the big wheel and one with its plaza, only for trying them out.

const DIR := "user://karten_e2e/riesenrad_probe"
const CITY := "user://karten_e2e/neontal_ohne_rad"
const G := "fahrgeschaefte/"
## The sequence needs a map with a place to go out.
const BAR := {"key": "vergnuegen/cocktailbar", "x": -150.0, "z": 150.0, "rot": 0.0}
## [model, x, z, rot]
const PLACED: Array[Array] = [
	["mondrad", 330.0, 250.0, 0.0],
	["mondrad_uferplatz", 330.0, 450.0, 90.0],
]


## Writes the map and makes it the active one; without [param rides] it stays empty.
static func use(rides := true) -> void:
	var map := MapTemplates.create(&"hauptachsen", 2, 1, "Riesenrad")
	MapStore.save_map(map, DIR)
	var path := DIR.path_join(MapData.FILE)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var list: Array = data["gebaeude"]["gesetzt"]
	list.append(BAR)
	for e: Array in PLACED if rides else []:
		list.append({"key": G + str(e[0]), "x": e[1], "z": e[2], "rot": e[3]})
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	MapSource.active_dir = DIR


## The bundled city; without [param rides] a copy of it that has no wheel.
static func use_city(rides := true) -> void:
	if rides:
		return
	var from := MapStore.RES_ROOT.path_join("neontal").path_join(MapData.FILE)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(from))
	var houses: Dictionary = data["gebaeude"]
	houses["gesetzt"] = (houses["gesetzt"] as Array).filter(
		func(e: Dictionary) -> bool: return not str(e["key"]).begins_with(G)
	)
	DirAccess.make_dir_recursive_absolute(CITY)
	var file := FileAccess.open(CITY.path_join(MapData.FILE), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	MapSource.active_dir = CITY


## Like the main menu: the loader switches into the game once the world stands.
static func start_game(tree: SceneTree) -> void:
	WorldLoader.run(WorldLoadScreen.open(tree.root))
	tree.change_scene_to_file("res://src/build/build_world.tscn")
