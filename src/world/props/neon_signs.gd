class_name NeonSigns
extends Node3D
## Builds all neon signs of the city.
##
## The sign bodies appear as light boxes: a dark panel with
## a neon border ([assets/shaders/sign_panel.gdshader]) and neon on the side
## faces; the lettering is [Label3D], the light strips under the shop
## signs are further MultiMeshes with a glow shader. Bodies and strips
## are split per quarter rectangle into [QuarterBatchNode] children. Some of the
## signs flicker via [method flicker_level] in [method _process].

## Pixelated retro font for all signs.
const FONT: Font = preload("res://assets/fonts/PressStart2P-Regular.ttf")
## Glow shader of the light strips (instance color x energy).
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Shader of the sign body: dark panel, neon border, neon on the sides.
const PANEL_SHADER: Shader = preload("res://assets/shaders/sign_panel.gdshader")
## Font size of the Label3D in pixels.
const FONT_SIZE: int = 8
## Pixel scale of vertical signs.
const PIXEL_VERTICAL: float = 0.085
## Pixel scale of the shop signs.
const PIXEL_SHOP: float = 0.06
## Pixel scale of the billboards.
const PIXEL_BILLBOARD: float = 0.13
## View distance of the lettering per sign type (m): far away it is smaller than a pixel.
const RANGE_SHOP: float = 120.0
const RANGE_VERTICAL: float = 220.0
const RANGE_BILLBOARD: float = 320.0
## Lettering glow: 3.2 instead of white × 2.6; a light point at 260 m.
const TEXT_ENERGY: float = 3.2
## Glow of the neon outline.
const OUTLINE_ENERGY: float = 1.6
## Share of white in the lettering color: bright core, the neon color comes via the glow.
const TEXT_WHITE_MIX: float = 0.15
## Pixel width of the neon outline.
const OUTLINE_SIZE: int = 4
## Distance of the lettering from the front of the sign body.
const TEXT_OFFSET: float = 0.01
## Distance of the light strip below the sign center (m).
const STRIP_BELOW: float = 0.6
## Height of a light strip.
const STRIP_HEIGHT: float = 0.08
## Depth of a light strip.
const STRIP_DEPTH: float = 0.06
## Strip width relative to its sign: only under the sign, never across an entrance.
const STRIP_FACTOR: float = 1.0
## Glow of the strips: 3.0, so they glow in the overview.
const STRIP_ENERGY: float = 3.0
## Blinking: cycle length in seconds.
const FLICKER_CYCLE: float = 5.3
## Blinking: length of the end window in the cycle.
const FLICKER_WINDOW: float = 0.4
## Blinking: switches per second in the end window.
const FLICKER_RATE: float = 20.0
## Blinking: dimmed glow in the window.
const FLICKER_OFF: float = 0.25
## Halving of a dimension.
const HALF: float = 0.5
## Glow of the neon border on the sign face: 4.0 instead of white × 2.6.
const BORDER_ENERGY: float = 4.0
## Glow of the sign's side faces: Godot's glow is weaker,
## hence 2.0 instead of the reference strength 1.6.
const SIDE_ENERGY: float = 2.0
## Share of the width the neon border covers.
const BORDER_WIDTH: float = 0.08
## Share of the height the neon border covers.
const BORDER_HEIGHT: float = 0.14
## Blinking: cycle and on-share stay at zero for the strips.
const STRIP_CYCLE: float = 0.0
## On-share for non-blinking light strips.
const STRIP_ON_TIME: float = 0.0

## Labels that flicker (same index as [member _flicker_specs]).
var _flicker_labels: Array[Label3D] = []
## Specs of the flickering signs.
var _flicker_specs: Array[SignSpec] = []
## Running time for the flicker sequence.
var _time: float = 0.0
## The map's block spacing for the quarter rectangles.
var _spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Old children are removed; then bodies, strips and labels are created.
## [spacing] is the map's block spacing.
func build(specs: Array[SignSpec], spacing: float = 44.0) -> void:
	_spacing = spacing
	for child: Node in get_children():
		child.queue_free()
	_flicker_labels.clear()
	_flicker_specs.clear()
	add_child(_build_bodies(specs))
	add_child(_build_strips(specs))
	var wash := SignWash.build(specs, _spacing)
	if wash != null:
		add_child(wash)
	for s: SignSpec in specs:
		_add_labels(s)


## Basis of a sign: the local +Z axis points toward [normal].
## Label3D is readable from +Z, [Basis.looking_at] builds +Z from -Z.
static func sign_basis(normal: Vector3) -> Basis:
	return Basis.looking_at(-normal, Vector3.UP)


## Sign bodies as light boxes: one instance per spec in the local frame,
## split by quarter rectangles.
func _build_bodies(specs: Array[SignSpec]) -> QuarterBatchNode:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var customs: Array[Color] = []
	for i: int in specs.size():
		var s: SignSpec = specs[i]
		var basis: Basis = sign_basis(s.normal).scaled_local(s.size)
		transforms.append(Transform3D(basis, s.center))
		colors.append(s.color)
		customs.append(_sign_custom(s))
	return QuarterBatchNode.build(
		"SignBodies",
		box,
		transforms,
		colors,
		customs,
		_panel_material(),
		_spacing,
		QuarterBatchNode.ROLE_GLOW
	)


## Data vector of the sign: xyz = normal for border and sides, a = flicker phase.
static func _sign_custom(spec: SignSpec) -> Color:
	return Color(spec.normal.x, spec.normal.y, spec.normal.z, spec.flicker_phase)


## ShaderMaterial with the border and flicker values; the color comes per instance.
static func _panel_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PANEL_SHADER
	mat.set_shader_parameter(&"panel_color", NeonPalette.SIGN_PANEL)
	mat.set_shader_parameter(&"border_energy", BORDER_ENERGY)
	mat.set_shader_parameter(&"side_energy", SIDE_ENERGY)
	mat.set_shader_parameter(&"border_width", BORDER_WIDTH)
	mat.set_shader_parameter(&"border_height", BORDER_HEIGHT)
	mat.set_shader_parameter(&"cycle", FLICKER_CYCLE)
	mat.set_shader_parameter(&"window", FLICKER_WINDOW)
	mat.set_shader_parameter(&"rate", FLICKER_RATE)
	mat.set_shader_parameter(&"off_factor", FLICKER_OFF)
	return mat


## Light strip under every shop sign: the instance color is the neon color,
## split by quarter rectangles.
func _build_strips(specs: Array[SignSpec]) -> QuarterBatchNode:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for s: SignSpec in specs:
		if s.kind != SignSpec.Kind.SHOP:
			continue
		var scale := Vector3(s.size.x * STRIP_FACTOR, STRIP_HEIGHT, STRIP_DEPTH)
		var basis: Basis = sign_basis(s.normal).scaled_local(scale)
		var pos := s.center - Vector3(0.0, STRIP_BELOW, 0.0)
		transforms.append(Transform3D(basis, pos))
		colors.append(s.color)
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter(&"energy", STRIP_ENERGY)
	mat.set_shader_parameter(&"cycle", STRIP_CYCLE)
	mat.set_shader_parameter(&"on_time", STRIP_ON_TIME)
	return QuarterBatchNode.build(
		"ShopStrips",
		box,
		transforms,
		colors,
		QuarterBatchNode.EMPTY_CUSTOMS,
		mat,
		_spacing,
		QuarterBatchNode.ROLE_GLOW
	)


## Lettering as Label3D; vertical signs get a back side.
func _add_labels(spec: SignSpec) -> void:
	var front: Label3D = _make_label(spec, spec.normal)
	if spec.flicker:
		_flicker_labels.append(front)
		_flicker_specs.append(spec)
	if spec.kind == SignSpec.Kind.VERTICAL:
		var back: Label3D = _make_label(spec, -spec.normal)
		if spec.flicker:
			_flicker_labels.append(back)
			_flicker_specs.append(spec)


## A label with HDR lettering and neon outline, just in front of the sign surface.
func _make_label(spec: SignSpec, facing: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = _display_text(spec)
	label.font = FONT
	label.font_size = FONT_SIZE
	label.pixel_size = _pixel_size(spec.kind)
	label.modulate = text_color(spec.color, 1.0)
	label.outline_modulate = NeonPalette.hdr(spec.color, OUTLINE_ENERGY)
	label.outline_size = OUTLINE_SIZE
	label.double_sided = false
	label.shaded = false
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	label.basis = sign_basis(facing)
	label.visibility_range_end = _text_range(spec.kind)
	label.position = spec.center + facing * (spec.size.z * HALF + TEXT_OFFSET)
	add_child(label)
	return label


## Vertical texts: one letter per line (stacked).
static func _display_text(spec: SignSpec) -> String:
	if spec.kind != SignSpec.Kind.VERTICAL:
		return spec.text
	var parts := PackedStringArray()
	for i: int in spec.text.length():
		parts.append(spec.text[i])
	return "\n".join(parts)


## Pixel scale by sign type.
static func _pixel_size(kind: SignSpec.Kind) -> float:
	match kind:
		SignSpec.Kind.VERTICAL:
			return PIXEL_VERTICAL
		SignSpec.Kind.SHOP:
			return PIXEL_SHOP
		_:
			return PIXEL_BILLBOARD


## View distance of the lettering by sign type.
static func _text_range(kind: SignSpec.Kind) -> float:
	match kind:
		SignSpec.Kind.VERTICAL:
			return RANGE_VERTICAL
		SignSpec.Kind.SHOP:
			return RANGE_SHOP
		_:
			return RANGE_BILLBOARD


## Glow of a flickering sign: almost steady, wild in the end window.
static func flicker_level(time: float, phase: float) -> float:
	var local: float = fposmod(time + phase, FLICKER_CYCLE)
	if local < FLICKER_CYCLE - FLICKER_WINDOW:
		return 1.0
	return 1.0 if int(local * FLICKER_RATE) % 2 == 0 else FLICKER_OFF


## Only the flickering labels are dimmed, the rest stays untouched.
func _process(delta: float) -> void:
	if _flicker_labels.is_empty():
		return
	_time += delta
	for i: int in _flicker_labels.size():
		var spec: SignSpec = _flicker_specs[i]
		var level: float = flicker_level(_time, spec.flicker_phase)
		var label: Label3D = _flicker_labels[i]
		label.modulate = text_color(spec.color, level)
		label.outline_modulate = NeonPalette.hdr(spec.color, OUTLINE_ENERGY * level)


## Lettering color: neon color with a bright core, scaled with the flicker level.
static func text_color(neon: Color, level: float) -> Color:
	return NeonPalette.hdr(neon.lerp(Color.WHITE, TEXT_WHITE_MIX), TEXT_ENERGY * level)
