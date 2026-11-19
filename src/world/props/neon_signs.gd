class_name NeonSigns
extends Node3D
## Baut alle Neonschilder der Stadt.
##
## Die Schildkörper erscheinen als Leuchtkasten: ein dunkles Feld mit
## Neonrand ([assets/shaders/sign_panel.gdshader]) und Neon auf den Seiten-
## flächen; die Schrift ist [Label3D], die Leuchtbänder unter den Laden-
## schildern sind weitere MultiMeshes mit Glow-Shader. Körper und Bänder
## teilen sich je Viertelrechteck auf [QuarterBatchNode]-Kinder. Ein Teil der
## Schilder flackert über [method flicker_level] in [method _process].

## Pixelige Retro-Schrift für alle Schilder.
const FONT: Font = preload("res://assets/fonts/PressStart2P-Regular.ttf")
## Glow-Shader der Leuchtbänder (Instanzfarbe x Energie).
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Shader des Schildkörpers: dunkles Feld, Neonrand, Neon auf den Seiten.
const PANEL_SHADER: Shader = preload("res://assets/shaders/sign_panel.gdshader")
## Schriftgröße der Label3D in Pixeln.
const FONT_SIZE: int = 8
## Pixelmaßstab hochgestellter Schilder.
const PIXEL_VERTICAL: float = 0.085
## Pixelmaßstab der Ladenschilder.
const PIXEL_SHOP: float = 0.06
## Pixelmaßstab der Werbeflächen.
const PIXEL_BILLBOARD: float = 0.13
## Sichtweite der Schrift je Schildart (m): fern ist sie kleiner als ein Pixel (E5).
const RANGE_SHOP: float = 120.0
const RANGE_VERTICAL: float = 220.0
const RANGE_BILLBOARD: float = 320.0
## Leuchtstärke der Schrift: 3,2 statt Weiß × 2,6; auf 260 m als Lichtpunkt (E3).
const TEXT_ENERGY: float = 3.2
## Leuchtstärke der Neonkontur.
const OUTLINE_ENERGY: float = 1.6
## Anteil Weiß in der Schriftfarbe: heller Kern, Neonfarbe kommt über den Glow.
const TEXT_WHITE_MIX: float = 0.15
## Pixelbreite der Neonkontur.
const OUTLINE_SIZE: int = 4
## Abstand der Schrift von der Vorderseite des Schildkörpers.
const TEXT_OFFSET: float = 0.01
## Höhe der Leuchtbänder über dem Boden.
const STRIP_Y: float = 2.6
## Höhe eines Leuchtbands.
const STRIP_HEIGHT: float = 0.08
## Tiefe eines Leuchtbands.
const STRIP_DEPTH: float = 0.06
## Anteil der Fassadenlänge, den das Band deckt.
const STRIP_FACTOR: float = 0.9
## Leuchtstärke der Bänder: 3,0, damit sie in der Übersicht leuchten (E3).
const STRIP_ENERGY: float = 3.0
## Blinken: Zykluslänge in Sekunden.
const FLICKER_CYCLE: float = 5.3
## Blinken: Länge des Endfensters im Zyklus.
const FLICKER_WINDOW: float = 0.4
## Blinken: Wechsel pro Sekunde im Endfenster.
const FLICKER_RATE: float = 20.0
## Blinken: gedämpfte Leuchtstärke im Fenster.
const FLICKER_OFF: float = 0.25
## Halbierung einer Maßzahl.
const HALF: float = 0.5
## Leuchtstärke des Neonrands auf der Schildfläche: 4,0 statt Weiß × 2,6 (E3).
const BORDER_ENERGY: float = 4.0
## Leuchtstärke der Seitenflächen des Schilds: Godots Glow greift schwächer,
## darum 2,0 statt der Mockup-Stärke 1,6.
const SIDE_ENERGY: float = 2.0
## Anteil der Breite, den der Neonrand deckt.
const BORDER_WIDTH: float = 0.08
## Anteil der Höhe, den der Neonrand deckt.
const BORDER_HEIGHT: float = 0.14
## Blinken: Zyklus und Ein-Anteil bleiben bei den Bändern auf Null.
const STRIP_CYCLE: float = 0.0
## Ein-Anteil für nicht blinkende Leuchtbänder.
const STRIP_ON_TIME: float = 0.0

## Labels, die flackern (indexgleich mit [member _flicker_specs]).
var _flicker_labels: Array[Label3D] = []
## Baupläne der flackernden Schilder.
var _flicker_specs: Array[SignSpec] = []
## Laufende Zeit für die Flackerfolge.
var _time: float = 0.0
## Der Blockabstand der Karte für die Viertelrechtecke.
var _spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Alte Kinder fliegen raus; danach entstehen Körper, Bänder und die Labels.
## [spacing] ist der Blockabstand der Karte.
func build(specs: Array[SignSpec], spacing: float = 44.0) -> void:
	_spacing = spacing
	for child: Node in get_children():
		child.queue_free()
	_flicker_labels.clear()
	_flicker_specs.clear()
	add_child(_build_bodies(specs))
	add_child(_build_strips(specs))
	for s: SignSpec in specs:
		_add_labels(s)


## Basis eines Schilds: die lokale +Z-Achse zeigt in Richtung [normal].
## Label3D ist von +Z aus lesbar, [Basis.looking_at] baut die +Z aus -Z.
static func sign_basis(normal: Vector3) -> Basis:
	return Basis.looking_at(-normal, Vector3.UP)


## Schildkörper als Leuchtkasten: eine Instanz je Bauplan im lokalen Rahmen,
## aufgetteilt nach Viertelrechtecken.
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


## Datenvektor des Schildes: xyz = Normal für Rand und Seiten, a = Flackerphase.
static func _sign_custom(spec: SignSpec) -> Color:
	return Color(spec.normal.x, spec.normal.y, spec.normal.z, spec.flicker_phase)


## ShaderMaterial mit den Rand- und Flackermaßen; die Farbe kommt je Instanz.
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


## Leuchtband unter jedem Ladenschild: Instanzfarbe ist die Neonfarbe,
## aufgetteilt nach Viertelrechtecken.
func _build_strips(specs: Array[SignSpec]) -> QuarterBatchNode:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for s: SignSpec in specs:
		if s.kind != SignSpec.Kind.SHOP:
			continue
		var scale := Vector3(s.facade_width * STRIP_FACTOR, STRIP_HEIGHT, STRIP_DEPTH)
		var basis: Basis = sign_basis(s.normal).scaled_local(scale)
		var pos := Vector3(s.center.x, STRIP_Y, s.center.z)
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


## Schrift als Label3D; hochgestellte Schilder bekommen eine Rückseite.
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


## Ein Label mit HDR-Schrift und Neonkontur, knapp vor der Schildoberfläche.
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


## Hochgestellte Texte: ein Buchstabe pro Zeile (untereinander).
static func _display_text(spec: SignSpec) -> String:
	if spec.kind != SignSpec.Kind.VERTICAL:
		return spec.text
	var parts := PackedStringArray()
	for i: int in spec.text.length():
		parts.append(spec.text[i])
	return "\n".join(parts)


## Pixelmaßstab nach Schildart.
static func _pixel_size(kind: SignSpec.Kind) -> float:
	match kind:
		SignSpec.Kind.VERTICAL:
			return PIXEL_VERTICAL
		SignSpec.Kind.SHOP:
			return PIXEL_SHOP
		_:
			return PIXEL_BILLBOARD


## Sichtweite der Schrift nach Schildart.
static func _text_range(kind: SignSpec.Kind) -> float:
	match kind:
		SignSpec.Kind.VERTICAL:
			return RANGE_VERTICAL
		SignSpec.Kind.SHOP:
			return RANGE_SHOP
		_:
			return RANGE_BILLBOARD


## Leuchtstärke eines flackernden Schilds: fast ruhig, im Endfenster wild.
static func flicker_level(time: float, phase: float) -> float:
	var local: float = fposmod(time + phase, FLICKER_CYCLE)
	if local < FLICKER_CYCLE - FLICKER_WINDOW:
		return 1.0
	return 1.0 if int(local * FLICKER_RATE) % 2 == 0 else FLICKER_OFF


## Nur die flackernden Labels werden gedämpft, der Rest bleibt unberührt.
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


## Schriftfarbe: Neonfarbe mit hellem Kern, skaliert mit der Flacker-Stufe.
static func text_color(neon: Color, level: float) -> Color:
	return NeonPalette.hdr(neon.lerp(Color.WHITE, TEXT_WHITE_MIX), TEXT_ENERGY * level)
