extends "res://tools/dev/licht/gehweg_licht_lauf.gd"
## Sequence for [code]licht_kosten.gd[/code].

const LIGHT := "res://assets/shaders/street_light.gdshaderinc"
const GROUND := "res://assets/shaders/wet_ground.gdshaderinc"
const WALLS := "res://src/world/assets/building_merged.gdshader"
const TERRAIN := "res://src/world/terrain/terrain.gdshader"
const ALL := "street_light_grid.z > 0.5"
const START := "	StreetLight sum;\n	sum.spread = vec3(0.0);\n	sum.shine = vec3(0.0);\n"
## What is replaced where: file, text, by what.
const LOOKS: Dictionary[String, Array] = {
	"0_aus": [],
	"1_an": [],
	"2_ohne_rechnung": [LIGHT, START, START + "	if (true) {\n		return sum;\n	}\n"],
	"3_nur_raster": [LIGHT, "int count = int(list.y);", "int count = int(list.y) * 0;"],
	"4_ohne_glanz": [GROUND, "wet * (1.0 - snow)", "0.0"],
	"5_ohne_boden": [GROUND, ALL, "street_light_grid.z < -1.0"],
	"6_ohne_waende": [WALLS, ALL, "street_light_grid.z < -1.0"],
	"7_ohne_auflage": [],
}
## Shaders compiled again after a change of an include.
const USERS: Array[String] = [
	"res://assets/shaders/wet_ground.gdshader",
	"res://assets/shaders/wet_asphalt.gdshader",
	"res://assets/shaders/street_light_overlay.gdshader",
	WALLS,
	TERRAIN,
]


func _compare(view: Array, label: String) -> void:
	if not label.ends_with("regen"):
		return
	var sum: Dictionary[String, float] = {}
	for turn: int in TURNS:
		for look: String in LOOKS:
			var old := _change(LOOKS[look])
			StreetLight.use(look != "0_aus", get_tree())
			if look == "7_ohne_auflage":
				StreetLight.enabled = false
				StreetLight._hang()
			await _wait(2.0)
			sum[look] = sum.get(look, 0.0) + await _picture(view, label + " " + look) / TURNS
			_restore(LOOKS[look], old)
	var out := ""
	for look: String in sum:
		out += "  %s %.2f (%+.2f)" % [look, sum[look], sum[look] - sum["0_aus"]]
	print("GEHWEG MITTEL %s:%s" % [label, out])


func _change(what: Array) -> String:
	if what.is_empty():
		return ""
	var file := load(what[0])
	var old: String = file.get(&"code")
	assert(old.contains(what[1]), what[0])
	file.set(&"code", old.replace(what[1], what[2]))
	_compile()
	return old


func _restore(what: Array, old: String) -> void:
	if not what.is_empty():
		load(what[0]).set(&"code", old)
		_compile()


func _compile() -> void:
	for path: String in USERS:
		var shader := load(path) as Shader
		shader.code = shader.code + " "


func _save(_label: String) -> void:
	pass
