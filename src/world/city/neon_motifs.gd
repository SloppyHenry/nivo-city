class_name NeonMotifs
extends RefCounted
## The pictures of the neon signs ([CityNeon]): what the atlas holds and the material showing it.

const FILE := "res://resources/config/city_neon_signs.json"
const ATLAS := "res://assets/textures/neon/signs.png"
const SHADER := preload("res://assets/shaders/neon_sign.gdshader")

static var _signs: Array = []


static func rim(motif: int) -> float:
	return 0.0 if all()[motif]["kind"] == "roof" else 1.0


## Pictures with a bright background glow weaker, otherwise they burn out.
static func level(motif: int) -> float:
	return float(all()[motif].get("level", 1.0))


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var atlas := load(ATLAS) as Texture2D
	mat.set_shader_parameter(&"atlas", atlas)
	var size := atlas.get_size()
	var places: Array[Vector4] = []
	var letters: Array[Vector4] = []
	var dying: Array[float] = []
	for m: Dictionary in all():
		var r: Array = m["rect"]
		places.append(Vector4(r[0] / size.x, r[1] / size.y, r[2] / size.x, r[3] / size.y))
		var d: Array = m.get("dying", [0, 0, 0, 1, 1])
		dying.append(d[0])
		letters.append(Vector4(d[1] / r[2], d[2] / r[3], d[3] / r[2], d[4] / r[3]))
	mat.set_shader_parameter(&"pictures", places)
	mat.set_shader_parameter(&"letters", letters)
	mat.set_shader_parameter(&"dying", dying)
	return mat


static func all() -> Array:
	if _signs.is_empty():
		_signs = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _signs
