class_name LivePicture
extends RefCounted
## Pictures of screens and instruments that move: hands, bars, curves, lamps and figures are drawn
## over the printed picture by `live_picture.gdshader`. Where the power is off the plain picture
## stays ([method InteriorPiece.without_power]).

const SHADER: Shader = preload("res://src/world/interiors/pieces/live_picture.gdshader")
## Motif -> what the shader draws on it.
const KINDS: Dictionary[String, int] = {
	"kw_anzeige_1": 1,
	"kw_anzeige_2": 2,
	"kw_anzeige_3": 3,
	"kw_anzeige_4": 4,
	"kw_anzeige_6": 5,
	"kw_schirm_greifer": 6,
	"kw_schirm_hubhoehe": 7,
	"kw_schirm_lageplan": 8,
	"kw_schirm_schrank": 9,
	"kw_schirm_geraet": 10,
	"kw_tafel_fliessbild": 11,
}

static var _looks: Dictionary[Material, ShaderMaterial] = {}
static var _power := 1.0


## The moving look for the picture [param look], anything else as it is (main thread only).
static func of(look: Material) -> Material:
	var std := look as StandardMaterial3D
	if std == null or std.albedo_texture == null:
		return look
	var motif := std.resource_name.trim_prefix(InteriorPiece.PICTURE)
	if not KINDS.has(motif):
		return look
	if not _looks.has(look):
		var out := ShaderMaterial.new()
		out.shader = SHADER
		out.set_shader_parameter(&"picture", std.albedo_texture)
		out.set_shader_parameter(&"canvas", std.albedo_texture.get_size())
		out.set_shader_parameter(&"kind", KINDS[motif])
		out.set_shader_parameter(&"energy", std.emission_energy_multiplier)
		out.set_shader_parameter(&"power", _power)
		_looks[look] = out
	return _looks[look]


## What the instruments of the works show: the power of the reactor, 0 to 1.
static func show_power(power: float) -> void:
	if power == _power:
		return
	_power = power
	for look: ShaderMaterial in _looks.values():
		look.set_shader_parameter(&"power", power)
