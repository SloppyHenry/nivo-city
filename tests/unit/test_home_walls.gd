extends "res://tests/test_case.gd"
## Fixed inner walls of the homes: the numbers in Rust (`leben/wohnung_waende.rs`) against the
## models, checked with a small piece and the rules of the editor.

const HOMES: Array[String] = ["einzimmer", "wg_zimmer", "loft", "penthouse"]
const WALL := "Dort steht eine Wand"
const PIECE := "stuhl_holz"
const HALF := 0.225
## Height of the cut, above sills and feet and below lintels (m).
const CUT := 1.03
const STEP := 0.25


func _verdict(stand: Dictionary, at: Vector2) -> String:
	var a := {"art": "setzen", "teil": PIECE, "x": at.x, "z": at.y, "rot": 0}
	return str(HomeRules.check(stand, [a], 1000).get("fehler", "?"))


## Wall lines of the model inside its outer walls.
func _walls(key: String, half: Vector2) -> PackedVector2Array:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate()
	var body := root.find_child(key.get_file(), true, false) as MeshInstance3D
	var cut := DoorFinder.section(body.mesh, CUT)
	root.free()
	var out := PackedVector2Array()
	for i: int in range(0, cut.size(), 2):
		var mid := (cut[i] + cut[i + 1]) * 0.5
		if absf(mid.x) < half.x - 0.01 and absf(mid.y) < half.y - 0.06:
			out.append(cut[i])
			out.append(cut[i + 1])
	return out


func _distance(walls: PackedVector2Array, at: Vector2) -> Vector2:
	var best := Vector2(INF, INF)
	for i: int in range(0, walls.size(), 2):
		var lo := walls[i].min(walls[i + 1])
		var hi := walls[i].max(walls[i + 1])
		var d := (lo - at).max(at - hi).max(Vector2.ZERO)
		if maxf(d.x, d.y) < maxf(best.x, best.y):
			best = d
	return best


func test_the_rules_know_the_fixed_walls_of_the_models() -> void:
	if not HomeRules.available():
		return
	for kind: String in HOMES:
		var key := "innen/wohnen/" + kind
		var stand := HomeRules.view({}, "walls", key)
		stand["moebel"] = []
		stand["waende"] = []
		var room: Dictionary = (
			JSON
			. parse_string(
				str(ClassDB.class_call_static(&"HomeNative", &"for_phone", JSON.stringify(stand)))
			)["raum"]
		)
		var half := Vector2(float(room["breite"]), float(room["tiefe"])) * 0.5
		var walls := _walls(key, half)
		assert_eq(walls.is_empty(), kind == "wg_zimmer", kind + " has walls")
		var wrong := PackedStringArray()
		var blocked := 0
		var x := -half.x + STEP
		while x < half.x - HALF:
			var z := -half.y + STEP
			while z < half.y - HALF:
				var at := Vector2(x, z)
				var d := _distance(walls, at)
				var gap := maxf(d.x, d.y)
				var said := _verdict(stand, at) == WALL
				blocked += int(said)
				# Between the two lies the tolerance of the rules and the feet of the columns.
				if (gap < HALF - 0.05 and not said) or (gap > HALF + 0.06 and said):
					wrong.append("%.2f %.2f" % [x, z])
				z += STEP
			x += STEP
		assert_true(wrong.is_empty(), "%s: %s" % [kind, " · ".join(wrong.slice(0, 12))])
		assert_eq(blocked == 0, kind == "wg_zimmer", kind + " blocks its walls")


func test_the_editor_tells_why_and_keeps_old_pieces() -> void:
	if not HomeRules.available():
		return
	var stand := HomeRules.view({}, "walls", "innen/wohnen/loft")
	stand["waende"] = []
	stand["moebel"] = [
		{"uid": "m1", "teil": PIECE, "x": -4.0, "y": 0.05, "z": 2.45, "rot": 0, "wand": ""}
	]
	assert_eq(_verdict(stand, Vector2(4.0, 2.45)), WALL, "a new piece in the divider")
	assert_eq(_verdict(stand, Vector2(0.0, 0.0)), "", "the old one blocks nothing")
	var move := {"art": "bewegen", "uid": "m1", "x": 4.0, "z": 2.45, "rot": 0}
	assert_eq(str(HomeRules.check(stand, [move], 0)["fehler"]), WALL, "moved into a wall")
	move["x"] = 0.0
	assert_eq(str(HomeRules.check(stand, [move], 0)["fehler"]), "", "moved out of it")
