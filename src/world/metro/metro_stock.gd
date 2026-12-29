class_name MetroStock
extends RefCounted
## Rolling stock of the subway: the kinds of trains with their models, picture sheets and
## materials, each loaded once. A car is one mesh per distance; its moving parts are driven by
## the shader (`zug_teile.gdshaderinc`), so opening a door costs no extra drawing.

const MODEL := "res://assets/models/ubahn/zug_%s_%s.glb"
const SHEET := "res://assets/textures/ubahn/zug_%s_%s.png"
const SHADER := "res://assets/shaders/ubahn/%s.gdshader"
const KINDS: Array[String] = ["stadtbahn", "nachtlinie", "modern"]
const END := "endwagen"
const MIDDLE := "mittelwagen"
const BELLOWS := "balg"
## Parts of a car's model: whole car, small things only seen close by, poles, coarse car, walls.
const NEAR := "_nah"
const SMALL := "_klein"
const GRIPS := "_griffe"
const FAR := "_fern"
const WALLS := "_stoss"
## Neon of a livery.
const NEON: Dictionary[String, Color] = {
	"stadtbahn": Color("14b8a8"), "nachtlinie": Color("f08a14"), "modern": Color("4fe0c8")
}

## Sheets with moving pictures: LED ceiling and advertising screens.
const FILMS: Dictionary[String, String] = {
	"decke": "res://assets/textures/ubahn/zug_led_decke.png",
	"werbung": "res://assets/textures/ubahn/zug_schirme.png",
}

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _materials: Dictionary[String, ShaderMaterial] = {}


## Mesh of [param part] of a car of [param kind]; its screens get [param signs] as material.
static func mesh(kind: String, car: String, part: String, signs: Material = null) -> ArrayMesh:
	var key := "%s/%s/%s" % [kind, car, part]
	if not _meshes.has(key):
		_load(kind, car)
	var from: ArrayMesh = _meshes.get(key)
	if from == null or signs == null:
		return from
	var out := from.duplicate() as ArrayMesh
	for i: int in out.get_surface_count():
		if out.surface_get_material(i) == material(kind, "anzeige"):
			out.surface_set_material(i, signs)
	return out


## Shared material [param role]: `zug`, `griffe`, `glas` or `anzeige` (screens as in the model).
static func material(kind: String, role: String) -> ShaderMaterial:
	var key := kind + "/" + role
	if not _materials.has(key):
		var out := ShaderMaterial.new()
		out.shader = load(SHADER % ("zug" if role == "zug" else "zug_" + role))
		if role in FILMS:
			out.set_shader_parameter("sheet", load(FILMS[role]))
		elif role == "anzeige":
			out.set_shader_parameter("sheet", load(SHEET % [kind, "anzeige"]))
		else:
			out.set_shader_parameter("picture", load(SHEET % [kind, "bild"]))
			if role != "glas":
				out.set_shader_parameter("relief", load(SHEET % [kind, "relief"]))
		_materials[key] = out
	return _materials[key]


## Forgets everything (tests).
static func clear() -> void:
	_meshes.clear()
	_materials.clear()


static func _load(kind: String, car: String) -> void:
	var scene := load(MODEL % [kind, car]) as PackedScene
	if scene == null:
		push_error("MetroStock: %s/%s is missing" % [kind, car])
		return
	var root := scene.instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var part := "_" + String(mi.name).get_slice("_", mi.name.get_slice_count("_") - 1)
		var out := mi.mesh as ArrayMesh
		for i: int in out.get_surface_count():
			var role := out.surface_get_material(i).resource_name
			out.surface_set_material(i, material(kind, "griffe" if part == GRIPS else role))
		_meshes["%s/%s/%s" % [kind, car, part]] = out
	root.free()
