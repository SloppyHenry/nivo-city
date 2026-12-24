extends "res://tests/test_case.gd"
## Pictures in the frames of an apartment: files and frames of the Rust catalog, showing a
## motif, choosing one in the furnishing editor.

const KEY := "innen/wohnen/einzimmer"
const FRAME := {
	"art": "setzen",
	"teil": "wandbild_solide",
	"x": -3.41,
	"y": 1.4,
	"z": 2.5,
	"rot": 1,
	"wand": "-x",
}


func test_every_motif_has_its_picture() -> void:
	var all := HomeRules.catalog().get("bilder", {}) as Dictionary
	assert_eq((all["motive"] as Array).size(), 40, "motifs")
	for m: Dictionary in all["motive"]:
		var tex := HomePictures.texture(str(m["id"]))
		assert_true(tex != null, "picture %s" % m["id"])
		var side: float = {"quer": 4.0 / 3.0, "hoch": 0.8, "gross": 1.5}[m["format"]]
		assert_true(absf(tex.get_width() / float(tex.get_height()) - side) < 0.01, str(m["id"]))


func test_every_frame_shows_its_own_and_a_chosen_motif() -> void:
	var frames := (HomeRules.catalog()["bilder"] as Dictionary)["rahmen"] as Dictionary
	for teil: String in frames:
		var node := HomeFurnishing.instantiate_piece(teil, "cyan")
		var slot := _slot(node)
		assert_true(slot != null, "%s has a picture area" % teil)
		var start := str((frames[teil] as Dictionary)["motiv"])
		assert_eq(slot.albedo_texture, HomePictures.texture(start), "%s starts as sold" % teil)
		assert_eq(slot.albedo_color, Color.WHITE, "%s: the tint spares the picture" % teil)
		var other := str(HomePictures.choices(teil).back()["id"])
		HomePictures.hang(node, other)
		assert_eq(_slot(node).albedo_texture, HomePictures.texture(other), "%s changes" % teil)
		node.free()


func test_choosing_goes_through_the_rules_and_back() -> void:
	var stand := HomeRules.view({}, "lokal", KEY)
	var made := HomeRules.check(stand, [FRAME], 9999)
	assert_eq(str(made["fehler"]), "", "frame hangs")
	var uid := "m%d" % int(stand["naechste_id"])
	var set_it := {"art": "motiv", "uid": uid, "motiv": "koi"}
	var ok := HomeRules.check(stand, [FRAME, set_it], 9999)
	assert_eq(str(ok["fehler"]), "", "fitting picture")
	assert_eq(int(ok["kosten"]), int(made["kosten"]), "changing is free")
	set_it["motiv"] = "eule"
	var bad := HomeRules.check(stand, [FRAME, set_it], 9999)
	assert_eq(str(bad["fehler"]), "Dieses Bild passt nicht in den Rahmen", "portrait refused")


func test_panel_leafs_through_the_fitting_motifs() -> void:
	assert_true(
		HomeEditorPictures.build("stuhl_billig", "", func(_m: String) -> void: pass) == null
	)
	var picked: Array[String] = []
	var list := HomePictures.choices("wandbild_solide")
	var first := str(list[0]["id"])
	var panel := HomeEditorPictures.build(
		"wandbild_solide", first, func(m: String) -> void: picked.append(m)
	)
	assert_eq(panel.find_child("Auswahl", true, false).get_child_count(), list.size(), "sheet")
	(panel.find_child("Weiter", true, false) as Button).pressed.emit()
	(panel.find_child("Zurueck", true, false) as Button).pressed.emit()
	assert_eq(picked, [str(list[1]["id"]), str(list.back()["id"])] as Array[String], "wraps round")
	panel.free()


func _slot(node: Node) -> StandardMaterial3D:
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s: int in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m != null and m.resource_name.begins_with(HomePictures.SLOT):
				return m
	return null


func test_every_picture_material_shows_its_picture() -> void:
	var dir := "res://assets/materials/pictures/"
	for file: String in ResourceLoader.list_directory(dir):
		var mat := load(dir + file) as StandardMaterial3D
		var motif := file.get_basename()
		assert_true(mat != null and mat.albedo_texture != null, "%s has its picture" % motif)
		assert_eq(HomePictures.texture(motif), mat.albedo_texture, "%s by its name" % motif)
