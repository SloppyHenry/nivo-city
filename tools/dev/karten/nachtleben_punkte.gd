extends SceneTree
## Writes native/rust/src/sim/nachtleben_punkte.json from the `nachtleben_json` of the pubs,
## bars and clubs ([NightlifeModels]) and the party ship: every usable point in Godot
## coordinates of the model, where the feet stand and which way they face (0 = −Z), plus the
## length of the clips. Run after changing these models, then rebuild the native library.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/nachtleben_punkte.gd

const FILE := "res://native/rust/src/sim/nachtleben_punkte.json"
const MOUNTS := "res://assets/models/innen/nachtleben/befestigung.json"
const SHIP := "partyschiff/partyschiff"
const COPIED: Array[String] = ["breite", "tiefe", "laenge", "scheibe_z", "abstand"]


func _process(_delta: float) -> bool:
	var houses := {}
	for key: String in NightlifeModels.all() + ([SHIP] as Array[String]):
		houses[key] = _house(key)
	var out := {"clips": _clips(), "haeuser": houses}
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t", true, false) + "\n")
	f.close()
	print(
		(
			"NACHTLEBEN_PUNKTE Haeuser=%d Clips=%d"
			% [houses.size(), (out["clips"] as Dictionary).size()]
		)
	)
	quit()
	return true


func _house(key: String) -> Dictionary:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate()
	var raw: Dictionary = GlbMeta.json_extra(root, &"nachtleben_json")
	var rooms: Variant = GlbMeta.json_extra(root, &"raeume")
	root.free()
	var points: Array = []
	for where: String in ["innen", "aussen"]:
		for d: Dictionary in raw.get(where, []):
			var point := _point(d, where == "innen")
			if where == "innen" and rooms is Array and _in_flat(d, rooms):
				point["privat"] = true
			points.append(point)
	var out := {"punkte": points}
	if key != SHIP:
		var home := GlbPlacement.new()
		home.group = key.get_slice("/", 0)
		home.model = key.get_slice("/", 1)
		home.footprint = BuildingOverrides.footprint_of(Transform3D(), BuildingAssets.rect(key))
		var mid := CityPlaces._center(home)
		var front := CityPlaces._front(home, mid)
		var door := ShopMap.entrance(home)
		var at: Vector3 = door["pos"]
		out["mitte"] = [_r(mid.x), _r(mid.y)]
		out["vorn"] = [_r(front.x), _r(front.y)]
		out["tuer"] = [_r(at.x), _r(at.z)]
	return out


## Whether point [param d] is in a flat above the bar: a floor with a bedroom has no guests.
static func _in_flat(d: Dictionary, rooms: Array) -> bool:
	return rooms.any(
		func(r: Dictionary) -> bool:
			return str(r["typ"]) == "schlafen" and int(r["etage"]) == int(d.get("etage", 0))
	)


## Blender (x, y to the street, z up) to Godot (x, z up, −y).
static func _point(d: Dictionary, inside: bool) -> Dictionary:
	var out := {
		"art": d["art"],
		"innen": inside,
		"pos": [_r(d["x"]), _r(d.get("figur_z", d["z"])), _r(-float(d["y"]))],
		"rot": _r(d.get("rot", 0.0)),
		"clips": d.get("clips", []),
	}
	if float(d["z"]) != float(d.get("figur_z", d["z"])):
		out["hoehe"] = _r(d["z"])
	for field: String in COPIED:
		if d.has(field):
			out[field] = _r(d[field])
	return out


static func _clips() -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MOUNTS))
	var out := {}
	for clip: String in raw["clips"]:
		var c: Dictionary = raw["clips"][clip]
		out[clip] = {"dauer": c["dauer_s"], "sitzt": c["sitzt"]}
	return out


static func _r(v: Variant) -> float:
	return snappedf(float(v), 0.001)
