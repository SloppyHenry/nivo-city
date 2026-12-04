extends "res://tests/test_case.gd"
## Die Rust-Fassung des Etagenschnitts muss dieselben Flächen-Arrays liefern
## wie die GDScript-Fassung (Turm mt_wohn, mehrere Etagen).


func test_rust_matches_gdscript() -> void:
	if not InteriorSliceRust.active():
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	var key := "mt_wohn"
	var scene := load("res://assets/models/hochhaeuser/mt_wohn.glb") as PackedScene
	var m := InteriorModel.from_scene(key, scene, InteriorCatalog.load_file().entry(key))
	var checked := 0
	for idx: int in [0, 1, 3]:
		var y0 := idx * m.floor_height
		for pair: Array in m._parts(true):
			InteriorSliceRust.enabled = false
			var gd := InteriorMesh.slice_surfaces(pair[1], y0, y0 + m.floor_height)
			InteriorSliceRust.enabled = true
			var rs := InteriorMesh.slice_surfaces(pair[1], y0, y0 + m.floor_height)
			assert_eq(rs.size(), gd.size(), "gleiche Zahl Flächen")
			for k: int in mini(rs.size(), gd.size()):
				assert_true((rs[k][0] as Array) == (gd[k][0] as Array), "Arrays bitgleich")
				checked += 1
	assert_true(checked > 0, "mindestens eine Fläche verglichen")
