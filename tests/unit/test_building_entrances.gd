extends "res://tests/test_case.gd"


## A canopy on the -z side (Blender +y) is cut off, the other sides stay.
func test_body_rect_cuts_canopy_side() -> void:
	var box := AABB(Vector3(-14, 0, -16.5), Vector3(28, 300, 30.5))
	var e: Array[Dictionary] = [{"pos": Vector3(0, 0.5, -14), "dir": Vector2(0, -1)}]
	var r := BuildingEntrances.body_rect(box, e)
	assert_eq(r, Rect2(-14, -14, 28, 28))


## Blender axes become Godot axes; door names become node suffixes once.
func test_read_converts_axes_and_doors() -> void:
	var root := Node3D.new()
	root.set_meta(
		&"extras",
		{
			"eingaenge_json":
			(
				'[{"art": "lobby", "x": 1.0, "y": 14.0, "z": 0.5, "breite_m": 6.0,'
				+ ' "richtung": [0, 1, 0], "tueren": ["tuer_eingang_l", "tuer_eingang_r"]},'
				+ ' {"art": "drehtuer", "x": 0.0, "y": 14.0, "z": 0.5, "breite_m": 3.0,'
				+ ' "richtung": [0, 1, 0], "tueren": ["drehtuer", "tuer_eingang_l"]}]'
			)
		}
	)
	var e := BuildingEntrances.read(root)
	assert_eq(e.size(), 2)
	assert_eq(e[0]["pos"], Vector3(1, 0.5, -14))
	assert_eq(e[0]["dir"], Vector2(0, -1))
	var s := BuildingEntrances.door_suffixes(e)
	assert_eq(s, PackedStringArray(["_tuer_eingang_l", "_tuer_eingang_r", "_drehtuer"]))
	root.free()


## Real skyscraper: footprint is the 28 m tower without its 2.5 m canopy.
func test_skyscraper_rect_without_canopy() -> void:
	var r := BuildingAssets.rect("wolkenkratzer/wk_nadel")
	assert_true(absf(r.size.y - 28.0) < 1.0, "Tiefe %.2f" % r.size.y)
	assert_eq(BuildingAssets.entrances("wolkenkratzer/wk_nadel").size(), 2)
