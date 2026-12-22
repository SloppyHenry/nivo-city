class_name MonitorFace
extends Node
## Pixel face on the monitor head: sets the expression, blinks on its own, talks, short glitches.
## The shader draws the atlas cell on the "bildschirm" surface of the head GLB, whose UV 0..1 is
## the face area. Pedestrians use the same material without this node ([method show_cell]).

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
	"angst_1",
	"angst_2",
	"angst_3",
	"angst_4",
]
## Columns and rows of the atlas with the row of [MonitorFrightCells].
const GRID := Vector2i(6, 5)

static var _material: ShaderMaterial

var expression: String = "neutral"
var _mesh: MeshInstance3D
var _talk_until: float = 0.0
var _blink: float = 3.0
var _temp_until: float = 0.0
var _temp: String = ""


## Screen material shared by all heads; everything per figure is an instance parameter.
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter("atlas", MonitorFrightCells.extend(ATLAS))
		_material.set_shader_parameter("atlas_zellen", GRID)
		_material.set_shader_parameter("zelle_blinzeln", CELLS.find("augen_zu"))
	return _material


## Puts the screen material with the face color on surface [param surface] of [param mesh].
static func dress(mesh: MeshInstance3D, surface: int, color: Color) -> void:
	mesh.set_surface_override_material(surface, material())
	mesh.set_instance_shader_parameter("farbe", color)
	mesh.set_instance_shader_parameter("akzent", NeonPalette.NEON_PINK)


## Shows [param cell] on a dressed head without a driving node. With [param blink] (0 to 1, the
## phase) above 0 the shader closes the eyes now and then; use 0 for symbols without eyes.
static func show_cell(mesh: MeshInstance3D, cell: String, blink: float = 0.0) -> void:
	mesh.set_instance_shader_parameter("zelle", maxi(0, CELLS.find(cell)))
	mesh.set_instance_shader_parameter("lidschlag", blink)


## Switches the face of a dressed head on or off; off leaves the dark glass.
static func set_lit(mesh: MeshInstance3D, on: bool) -> void:
	mesh.set_instance_shader_parameter("bild", 1.0 if on else 0.0)


## Drives the face of [param mesh], a head dressed by [method V2Materials.apply_head].
func attach(mesh: MeshInstance3D) -> void:
	_mesh = mesh
	_show(expression)


## Stops driving the current mesh.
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
