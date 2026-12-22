@tool
class_name NeonMenuBg
extends ColorRect
## Glass background behind a [Control] drawn by `neon_menu_box.gdshader`:
## violet-to-blue fill, border and glow. [member kind] picks the look.

## HUD, HUD_GLOW: panels over the running game (calm and neon HUD style); SELECTED: a chosen
## tile that keeps its dark fill.
enum Kind { PANEL, CARD, IDLE, HOVER, ACTIVE, DISABLED, HUD, HUD_GLOW, SELECTED }

const SHADER := preload("res://src/ui/theme/neon_menu_box.gdshader")
## Space outside the control for the glow.
const PAD := 14.0

var kind: Kind = Kind.IDLE:
	set = set_kind
var _mat := ShaderMaterial.new()


func _init(start: Kind, radius: float = 5.0) -> void:
	name = "NeonMenuBg"
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	_mat.shader = SHADER
	_mat.set_shader_parameter("pad", PAD)
	_mat.set_shader_parameter("radius", radius)
	material = _mat
	set_kind(start)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = -PAD
	offset_top = -PAD
	offset_right = PAD
	offset_bottom = PAD
	var p := get_parent() as Control
	if p != null:
		p.resized.connect(_sync)
		_sync.call_deferred()
	# Containers lay out every child to their content area; put it back around the parent.
	if p is Container:
		(p as Container).sort_children.connect(_sync, CONNECT_DEFERRED)


func _sync() -> void:
	var p := get_parent() as Control
	if p != null and p.size.x > 0.5 and p.size.y > 0.5:
		position = -Vector2(PAD, PAD)
		size = p.size + Vector2(PAD, PAD) * 2.0
		_mat.set_shader_parameter("box_size", p.size)


func set_kind(value: Kind) -> void:
	kind = value
	var c: Dictionary = NeonMenuColors.of(value)
	for key: String in c:
		_mat.set_shader_parameter(key, c[key])
