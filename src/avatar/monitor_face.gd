class_name MonitorFace
extends Node
## Pixel face on the monitor head (port of MonitorGesicht from the Blender package):
## sets the expression, blinks on its own, talks, short glitches.

const ATLAS: Texture2D = preload("res://assets/models/menschen/monitor_atlas_maske.png")
const SHADER: Shader = preload("res://assets/shaders/monitor_gesicht.gdshader")
const CELLS: Array[String] = [
	"neutral",
	"froh",
	"lachen",
	"muede",
	"wuetend",
	"traurig",
	"verliebt",
	"ueberrascht",
	"zwinkern",
	"augen_zu",
	"sprechen_1",
	"sprechen_2",
	"cool",
	"schlafen",
	"verwirrt",
	"sterne",
	"fehler",
	"musik",
	"herz",
	"ausrufe",
	"frage",
	"haken",
	"laden",
	"rauschen",
]

static var _material: ShaderMaterial

var expression: String = "neutral"
var _mesh: MeshInstance3D
var _talk_until: float = 0.0
var _blink: float = 3.0
var _temp_until: float = 0.0
var _temp: String = ""


## Attaches the face to the "bildschirm" surface of [param mesh].
func attach(mesh: MeshInstance3D, color: Color) -> void:
	_mesh = mesh
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter("atlas", ATLAS)
	for i: int in mesh.mesh.get_surface_count():
		var sname: String = (
			(mesh.mesh as ArrayMesh).surface_get_name(i) if mesh.mesh is ArrayMesh else ""
		)
		if sname.is_empty():
			var mat := mesh.mesh.surface_get_material(i)
			sname = mat.resource_name if mat != null else ""
		if sname == "bildschirm":
			mesh.set_surface_override_material(i, _material)
	mesh.set_instance_shader_parameter("farbe", color)
	mesh.set_instance_shader_parameter("akzent", NeonPalette.NEON_PINK)
	_show(expression)


## Stops driving the current mesh (heads without an atlas screen).
func detach() -> void:
	_mesh = null


func set_expression(cell: String) -> void:
	expression = cell
	_temp_until = 0.0
	_talk_until = 0.0
	_blink = maxf(_blink, 1.5)
	_show(expression)


## Shows [param cell] for [param seconds], then returns to the expression.
func flash(cell: String, seconds: float) -> void:
	_temp = cell
	_temp_until = _now() + seconds


func talk(seconds: float) -> void:
	_talk_until = _now() + seconds


func glitch(strength: float = 1.0) -> void:
	if _mesh == null:
		return
	var m := _mesh
	var t := create_tween()
	t.tween_method(
		func(v: float) -> void: m.set_instance_shader_parameter("stoerung", v), strength, 0.0, 0.4
	)


func _process(delta: float) -> void:
	if _mesh == null or not is_instance_valid(_mesh):
		return
	var now: float = _now()
	if now < _talk_until:
		_show(["sprechen_1", "sprechen_2", expression][int(now * 8.0) % 3])
		return
	if now < _temp_until:
		_show(_temp)
		return
	_blink -= delta
	if _blink < 0.0:
		_show("augen_zu")
		if _blink < -0.12:
			_blink = randf_range(2.5, 6.0)
		return
	_show(expression)


func _show(cell: String) -> void:
	if _mesh:
		_mesh.set_instance_shader_parameter("zelle", maxi(0, CELLS.find(cell)))


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
