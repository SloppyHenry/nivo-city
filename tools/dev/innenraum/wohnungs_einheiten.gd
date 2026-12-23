extends SceneTree
## Writes `resources/interiors/einheiten.json`: how many apartment doors every floor of every
## enterable building has ([FlatDoors]); a house bought whole has one entry, minus its
## storeys, so the server and the phone's property market know
## all apartments of the city without loading models. Run after new models or catalog changes:
##   godot --headless --path . -s res://tools/dev/innenraum/wohnungs_einheiten.gd

const OUT := "res://resources/interiors/einheiten.json"


func _initialize() -> void:
	var cat := InteriorCatalog.load_file()
	var lines: PackedStringArray = []
	for key: String in cat.keys():
		var entry := cat.entry(key)
		if bool(entry.get("instanz", false)) or not FlatDoors.has_flats(key):
			continue
		var m := _model(key, entry)
		if m != null and FlatDoors.is_house(entry, key):
			lines.append(
				'\t"%s": [%d]' % [key, -clampi(m.stair_levels(), 1, FlatDoors.HOUSE_LEVELS)]
			)
			continue
		if m == null or m.floors < 2:
			continue
		var counts: Array[int] = [0]
		for f: int in range(1, m.floors):
			counts.append(FlatDoors.of(m, f).size())
		if counts.max() > 0:
			lines.append('\t"%s": %s' % [key, JSON.stringify(counts)])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string("{\n" + ",\n".join(lines) + "\n}\n")
	print("Wohnungseinheiten: %d Gebäudemodelle" % lines.size())
	quit()


func _model(key: String, entry: Dictionary) -> InteriorModel:
	if bool(entry.get("erzeugt", false)):
		return InteriorGeneratedModel.from_entry(key, entry)
	var scene := load(BuildingAssets.path(key)) as PackedScene
	return InteriorModel.from_scene(key, scene, entry) if scene != null else null
