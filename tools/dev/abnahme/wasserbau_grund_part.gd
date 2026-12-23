extends RefCounted
## Pictures of the ground below map water, from above and from under the surface: harbour basin,
## shore wall, river and dam lake of [WasserbauMap]. Untyped helper of `wasserbau_bilder_test`.

## Eye below the surface in m.
const UNDER := 0.5


## [param test] takes the pictures (`_shot`) and knows the structures (`_work`).
static func run(test: Object) -> void:
	var basin: Dictionary = test.call("_work", "becken")
	var b: PackedVector2Array = basin["punkte"]
	var mouth := (b[0] + b[1]) * 0.5
	var back := (b[2] + b[3]) * 0.5
	await _pair(test, "becken", mouth.lerp(back, 0.3), back, float(basin["pegel"]))
	var wall: Dictionary = test.call("_work", "mauer")
	var p: PackedVector2Array = wall["punkte"]
	var out := WorksMesh.water_dir(wall, p[0], p[1])
	var mid := (p[0] + p[1]) * 0.5
	await _pair(test, "mauer", mid + out * 9.0, mid + (p[1] - p[0]) * 0.2, float(wall["pegel"]))
	var x := WasserbauMap.RIVER_X
	await _pair(test, "fluss", Vector2(x, 0.0), Vector2(x + 6.0, 22.0), WasserbauMap.RIVER_LEVEL)
	var dam: Dictionary = test.call("_work", "staumauer")
	var d: PackedVector2Array = dam["punkte"]
	var at := (d[0] + d[1]) * 0.5
	var lake := (dam["see"] as Vector2 - at).normalized()
	await _pair(test, "stausee", at + lake * 30.0, at + lake * 5.0, float(dam["pegel"]))


## From 22 m above and from just under the surface at [param eye], both towards [param to].
static func _pair(test: Object, name: String, eye: Vector2, to: Vector2, level: float) -> void:
	var y := level - TerrainMesh.SINK
	var above := eye - (to - eye).normalized() * 14.0
	await test.call(
		"_shot", "grund_%s_oben" % name, Vector3(above.x, y + 22.0, above.y), Vector3(to.x, y, to.y)
	)
	await test.call(
		"_shot",
		"grund_%s_unten" % name,
		Vector3(eye.x, y - UNDER, eye.y),
		Vector3(to.x, y - 1.6, to.y)
	)
