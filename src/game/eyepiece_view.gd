class_name EyepieceView
extends ColorRect
## View through the telescope of an [Observatory] or the small ones on its terrace: fills the
## picture until the use key, Esc or a step closes it.

const SHADER: Shader = preload("res://src/world/works/eyepiece.gdshader")
const PICTURE := "res://assets/textures/bilder/sternwarte_ziel_%s.webp"
## A machine with this field is looked through; its value names a picture or, as `ziel`, what the
## telescope points at.
const FIELD := "schau"
const FOLLOWS := "ziel"
const STEP_M := 0.4
const SHUT := "Der Kuppelspalt ist zu, hier ist alles dunkel"

var _figure: Node3D = null
var _from := Vector3.ZERO
var _site := ""
var _look := ShaderMaterial.new()


func _init() -> void:
	name = "Okular"
	visible = false
	color = Color.BLACK
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_look.shader = SHADER
	material = _look


## Opens the view of [param m] for [param figure]; returns what to say instead, "" if it opened.
func open(m: WorksMachines.Machine, figure: Node3D) -> String:
	var shows := str(m.plan[FIELD])
	_site = m.site if shows == FOLLOWS else ""
	if shows == FOLLOWS:
		shows = Observatory.picture(m.site)
	if shows.is_empty():
		return SHUT
	var seen := load(PICTURE % shows) as Texture2D
	_look.set_shader_parameter(&"picture", seen)
	_look.set_shader_parameter(&"picture_aspect", seen.get_size().aspect())
	_figure = figure
	_from = figure.global_position
	visible = true
	return ""


func close() -> void:
	visible = false
	_figure = null


func _process(_delta: float) -> void:
	if not visible:
		return
	if not is_instance_valid(_figure) or _figure.global_position.distance_to(_from) > STEP_M:
		close()
		return
	_look.set_shader_parameter(&"aspect", size.aspect())
	_look.set_shader_parameter(&"blur", 0.0 if _site.is_empty() else Observatory.blur(_site))


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()
