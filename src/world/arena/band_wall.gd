class_name BandWall
extends RefCounted
## One LED wall of the arena: a mesh of the hall model with UVs from 0 to 1. Shows the picture
## of a band ([method show_band]); a new one loads in the background and fades in from black.

const SHADER := preload("res://src/world/arena/band_wall.gdshader")
const DIR := "res://assets/textures/konzert/"
const LAYERS := {
	"ground": "1_grund", "pattern": "2_muster", "figure": "3_figur", "lettering": "4_schrift"
}
const FADE_S := 1.2
## The chiptune band moves in whole pixels: so many across the picture.
const PIXEL_BAND := "pixelpudel"
const PIXEL_STEPS := 240.0

var node: MeshInstance3D
## Kind of picture: "led" (layers), "cover" or "plakat".
var kind := "led"
## Band shown or fading in.
var band := ""
var _material := ShaderMaterial.new()
var _loading := {}
var _shown := 0.0


## [param motif]: name of the picture in the model, "led_<band>", "cover_<band>" …
static func of(mesh: MeshInstance3D, motif: String, brightness: float) -> BandWall:
	var out := BandWall.new()
	out.node = mesh
	out.kind = motif.get_slice("_", 0)
	out._material.shader = SHADER
	out._material.set_shader_parameter(&"brightness", brightness)
	mesh.material_override = out._material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## Files of the picture of kind [param p_kind] for [param p_band]: {shader parameter: path}.
static func files(p_kind: String, p_band: String) -> Dictionary:
	if p_kind != "led":
		return {"ground": "%s%s_%s.png" % [DIR, p_kind, p_band]}
	var out := {}
	for part: String in LAYERS:
		out[part] = "%sled_%s_%s.png" % [DIR, p_band, LAYERS[part]]
	return out


func show_band(p_band: String) -> void:
	if p_band == band:
		return
	band = p_band
	_loading = files(kind, band)
	for path: String in _loading.values():
		ResourceLoader.load_threaded_request(path)


## Fades and takes over loaded pictures; call every frame.
func advance(delta: float) -> void:
	if _loading.is_empty() and _shown >= 1.0:
		return
	_shown = move_toward(_shown, 1.0 if _loading.is_empty() else 0.0, delta / FADE_S)
	_material.set_shader_parameter(&"shown", _shown)
	if _shown <= 0.0 and _ready_to_show():
		_take()


func _ready_to_show() -> bool:
	for path: String in _loading.values():
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
	return not _loading.is_empty()


func _take() -> void:
	for part: String in _loading:
		var picture := ResourceLoader.load_threaded_get(_loading[part]) as Texture2D
		_material.set_shader_parameter(part, picture)
	_material.set_shader_parameter(&"layered", kind == "led")
	var steps := PIXEL_STEPS if band == PIXEL_BAND else 0.0
	_material.set_shader_parameter(&"pixel_steps", steps)
	_loading = {}
