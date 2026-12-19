class_name HoloFrame
extends Control
## Diegetic Nivo-Glass hologram shell positioned beside the player character (right ~72% of
## screen), leaving the left side open so the character stays visible in the live 3D city.
## Renders a soft holographic projection beam from the left plus a subtle scanline sheen.

const SCAN_SHADER := preload("res://src/ui/theme/holo_scan.gdshader")
## Left edge share reserved for the live player character in the world.
const HERO_LEFT := 0.24

var body := VBoxContainer.new()
var _panel := PanelContainer.new()
var _beam := Control.new()
var _scan := ColorRect.new()


func _init(frame_name: String = "HoloFrame", left_share: float = HERO_LEFT) -> void:
	name = frame_name
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_beam(left_share)
	_build_panel(left_share)


func _build_beam(left_share: float) -> void:
	_beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam.anchor_left = maxf(0.0, left_share - 0.12)
	_beam.anchor_right = left_share + 0.02
	_beam.anchor_top = 0.08
	_beam.anchor_bottom = 0.92
	_beam.draw.connect(_draw_beam)
	add_child(_beam)


func _build_panel(left_share: float) -> void:
	_panel.name = "HoloPanel"
	_panel.anchor_left = left_share
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 4.0
	_panel.offset_right = -10.0
	_panel.offset_top = 12.0
	_panel.offset_bottom = -12.0
	_panel.add_theme_stylebox_override("panel", NeonMenuStyle.panel(8.0))
	add_child(_panel)
	NeonMenuStyle.glass_panel(_panel, NeonMenuBg.Kind.PANEL, 7.0)
	_scan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scan.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = SCAN_SHADER
	mat.set_shader_parameter("tint", NeonPalette.NEON_CYAN)
	_scan.material = mat
	_panel.add_child(_scan)
	body.name = "HoloBody"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 5)
	_panel.add_child(body)


func _draw_beam() -> void:
	var s := _beam.size
	if s.x <= 2.0 or s.y <= 2.0:
		return
	var pts := PackedVector2Array(
		[
			Vector2(0.0, s.y * 0.48),
			Vector2(s.x, s.y * 0.04),
			Vector2(s.x, s.y * 0.96),
			Vector2(0.0, s.y * 0.54),
		]
	)
	var cols := PackedColorArray(
		[
			Color(NeonPalette.NEON_CYAN, 0.16),
			Color(NeonPalette.NEON_VIOLET, 0.04),
			Color(NeonPalette.NEON_VIOLET, 0.04),
			Color(NeonPalette.NEON_CYAN, 0.16),
		]
	)
	_beam.draw_polygon(pts, cols)


## Builds a compact colored card with a left category accent strip (Division-inspired).
static func tile_card(accent: Color, selected: bool, pad: float = 4.0) -> StyleBoxFlat:
	var bg := (
		Color(NeonPalette.FOG.lerp(NeonMenuStyle.accent, 0.42), 0.92)
		if selected
		else Color(NeonPalette.NIGHT_SKY.lerp(NeonPalette.FOG, 0.35), 0.84)
	)
	var edge := NeonMenuStyle.rim if selected else Color(NeonPalette.SCHEME_VIOLET_COOL, 0.34)
	var sb := NeonMenuStyle.box(bg, edge, 5, 4.0 if selected else 0.0, pad, pad, 1)
	sb.border_width_left = 3
	sb.border_color = accent if not selected else NeonMenuStyle.rim
	return sb
