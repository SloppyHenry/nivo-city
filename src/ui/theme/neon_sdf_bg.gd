class_name NeonSdfBg
extends ColorRect
## Renders an exact SDF rounded glass panel or glowing neon pill behind its parent [Control].
## Uses [code]neon_sdf_box.gdshader[/code] so border and outer glow follow the exact same
## mathematical rounded contour with zero offset or clipping artifacts.

const SHADER := preload("res://src/ui/theme/neon_sdf_box.gdshader")

var _pad := 4.0
var _mat: ShaderMaterial


func _init(
	fill_left: Color,
	fill_right: Color,
	border_col: Color,
	glow_col: Color,
	radius: float = 6.0,
	border_w: float = 1.0,
	pad: float = 5.0,
	glow_spread: float = 2.4,
	sheen: float = 0.06
) -> void:
	name = "NeonSdfBg"
	_pad = pad
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("pad", pad)
	_mat.set_shader_parameter("radius", radius)
	_mat.set_shader_parameter("border_w", border_w)
	_mat.set_shader_parameter("fill_left", fill_left)
	_mat.set_shader_parameter("fill_right", fill_right)
	_mat.set_shader_parameter("border_col", border_col)
	_mat.set_shader_parameter("glow_col", glow_col)
	_mat.set_shader_parameter("glow_spread", glow_spread)
	_mat.set_shader_parameter("inner_sheen", sheen)
	material = _mat


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = -_pad
	offset_top = -_pad
	offset_right = _pad
	offset_bottom = _pad
	var p := get_parent() as Control
	if p != null:
		p.resized.connect(_sync)
		_sync.call_deferred()


func _sync() -> void:
	var p := get_parent() as Control
	if p == null or _mat == null:
		return
	var sz := p.size
	if sz.x > 0.5 and sz.y > 0.5:
		_mat.set_shader_parameter("box_size", sz)


func set_colors(
	fill_l: Color, fill_r: Color, border: Color, glow: Color, sheen: float = 0.08
) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("fill_left", fill_l)
	_mat.set_shader_parameter("fill_right", fill_r)
	_mat.set_shader_parameter("border_col", border)
	_mat.set_shader_parameter("glow_col", glow)
	_mat.set_shader_parameter("inner_sheen", sheen)
