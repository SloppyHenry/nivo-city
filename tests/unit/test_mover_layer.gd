extends "res://tests/test_case.gd"
## Moving things live on [constant CityMirror.MOVER_LAYER]: every camera, light and decal of the
## game must still see, light and shadow them; only the water's mirror pictures leave them out.

const MOVER := 1 << (CityMirror.MOVER_LAYER - 1)
## Files that set masks themselves, and why they keep the mover layer.
const KNOWN := {
	"src/world/environment/city_mirror.gd": "Spiegelaufnahme: blendet aus (gewollt)",
	"src/world/environment/snow_shelter.gd": "0xFFFFF, nur Ebene 20 beim Hauptbild aus",
	"src/world/interiors/home_mirror.gd": "alles außer Glas-Ebene 19 und Schnee-Ebene 20",
	"src/world/interiors/home_window.gd": "nur Ebene 20 aus",
	"src/world/metro/metro_station.gd": "Lichtfeld nimmt kein Bild auf, beleuchtet aber alles",
	"src/world/terrain/water/underwater_haze.gd": "nur Wasser-Ebene 17 aus unter dem Pegel",
	"src/world/works/works_board.gd": "Raumlicht der Warte nimmt kein Bild auf",
}


func test_mirror_leaves_movers_out_and_keeps_the_rest() -> void:
	var m := CityMirror.new()
	for c: Camera3D in m.get("_cams"):
		assert_eq(c.cull_mask & MOVER, 0, "Spiegelkamera sieht keine Fahrzeuge")
		assert_eq(c.cull_mask & 1, 1, "Spiegelkamera sieht Häuser")
	m.free()


func test_defaults_see_light_and_shadow_movers() -> void:
	var cam := Camera3D.new()
	var lamp := OmniLight3D.new()
	var sun := DirectionalLight3D.new()
	var decal := Decal.new()
	assert_true((cam.cull_mask & MOVER) != 0, "Kamera")
	assert_true((lamp.light_cull_mask & MOVER) != 0, "Licht")
	assert_true((sun.shadow_caster_mask & MOVER) != 0, "Schatten")
	assert_true((decal.cull_mask & MOVER) != 0, "Decal")
	for n: Node in [cam, lamp, sun, decal]:
		n.free()


func test_masks_keep_the_layer_where_cameras_are_restricted() -> void:
	var shelter := 0xFFFFF & ~(1 << (SnowShelter.PASS_LAYER - 1))
	assert_true((shelter & MOVER) != 0, "Hauptkamera ohne Schnee-Ebene")
	assert_true((~HomeMirror.GLASS_LAYER & 0xFFFFF & MOVER) != 0, "Wohnungsspiegel")


func test_no_other_file_sets_camera_or_light_masks() -> void:
	var found: Array[String] = []
	_scan("res://src", found)
	for f: String in found:
		assert_true(KNOWN.has(f), "neue Maske in %s: Ebene %d prüfen" % [f, CityMirror.MOVER_LAYER])


func test_leave_out_marks_children_and_watches_for_more() -> void:
	var root := Node3D.new()
	var a := MeshInstance3D.new()
	root.add_child(a)
	CityMirror.leave_out(root)
	assert_eq(a.layers, MOVER)
	assert_false(a.child_entered_tree.get_connections().is_empty(), "wartet auf neue Kinder")
	CityMirror.leave_out(root)
	assert_eq(a.child_entered_tree.get_connections().size(), 1, "nur einmal verbunden")
	root.free()


func _scan(dir: String, out: Array[String]) -> void:
	for d: String in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(d), out)
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".gd"):
			continue
		var p := dir.path_join(f)
		var text := FileAccess.get_file_as_string(p)
		for key: String in ["cull_mask", "light_cull_mask", "shadow_caster_mask"]:
			if text.contains(key):
				out.append(p.trim_prefix("res://"))
				break
