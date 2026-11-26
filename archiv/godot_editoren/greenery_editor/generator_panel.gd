class_name GeneratorPanel
extends PanelContainer
## Generator-Panel für den Flächen-Entwurf.

signal preset_changed(preset: String)
signal density_changed(value: float)
signal min_dist_changed(value: float)
signal side_offset_changed(value: float)
signal ground_changed(ground: String)
signal seed_changed(value: int)
signal reroll_pressed
signal mix_pressed
signal apply_pressed
signal discard_pressed

var _preset: OptionButton
var _density: HSlider
var _min_dist: HSlider
var _side_offset: HSlider
var _ground: OptionButton
var _seed: SpinBox
var _count: Label

const PRESETS := ["park", "wald", "wiese", "allee", "hecke"]
const PRESET_NAMES: Array[String] = ["Park", "Wald", "Wiese", "Allee", "Hecke"]
const GROUNDS := ["wiese", "gras", "kies", "keiner"]
const GROUND_NAMES: Array[String] = ["Wiese", "Gras", "Kies", "Keiner"]


func _ready() -> void:
	custom_minimum_size = Vector2(190, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(NeonPalette.NIGHT_SKY, 0.88)
	box.border_color = NeonPalette.NEON_CYAN
	box.set_border_width_all(1)
	add_theme_stylebox_override(&"panel", box)
	var scroll := ScrollContainer.new()
	add_child(scroll)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 4)
	scroll.add_child(vbox)
	_title(vbox, "Generator")
	_preset = _option(vbox, "Preset", PRESET_NAMES)
	_preset.item_selected.connect(func(i: int) -> void: preset_changed.emit(PRESETS[i]))
	_density = _slider(vbox, "Dichte", 0.1, 20.0, 0.1)
	_density.value_changed.connect(func(v: float) -> void: density_changed.emit(v))
	_min_dist = _slider(vbox, "Mindestabstand", 0.5, 20.0, 0.5)
	_min_dist.value_changed.connect(func(v: float) -> void: min_dist_changed.emit(v))
	_side_offset = _slider(vbox, "Seitenversatz", 0.0, 10.0, 0.5)
	_side_offset.value_changed.connect(func(v: float) -> void: side_offset_changed.emit(v))
	_ground = _option(vbox, "Boden", GROUND_NAMES)
	_ground.item_selected.connect(func(i: int) -> void: ground_changed.emit(GROUNDS[i]))
	_seed = SpinBox.new()
	_seed.min_value = 0
	_seed.max_value = 1000000
	_seed.step = 1
	_seed.value_changed.connect(func(v: float) -> void: seed_changed.emit(int(v)))
	_row(vbox, "Seed", _seed)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override(&"h_separation", 4)
	vbox.add_child(buttons)
	_btn(buttons, "Neu würfeln", func() -> void: reroll_pressed.emit())
	_btn(buttons, "Auswahl als Mischung", func() -> void: mix_pressed.emit())
	_btn(buttons, "Übernehmen", func() -> void: apply_pressed.emit())
	_btn(buttons, "Verwerfen", func() -> void: discard_pressed.emit())
	_count = Label.new()
	_count.add_theme_font_size_override(&"font_size", 8)
	_count.add_theme_color_override(&"font_color", NeonPalette.NEON_CYAN)
	vbox.add_child(_count)
	set_count(0)


func set_values(area: Dictionary) -> void:
	var preset := str(area.get("preset", "park"))
	var idx := PRESETS.find(preset)
	if idx < 0:
		idx = 0
	_preset.select(idx)
	_density.value = float(area.get("density", 1.0))
	_min_dist.value = float(area.get("min_dist", 4.0))
	_side_offset.value = float(area.get("side_offset", 0.0))
	var ground := str(area.get("ground", "gras"))
	var gidx := GROUNDS.find(ground)
	if gidx < 0:
		gidx = 1
	_ground.select(gidx)
	_seed.value = float(int(area.get("seed", 1)))
	var shape := str(area.get("shape", "polygon"))
	_side_offset.editable = shape == "line"


func set_count(n: int) -> void:
	_count.text = "%d Objekte" % n


func set_shape_line(is_line: bool) -> void:
	_side_offset.editable = is_line


func _title(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 8)
	l.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT)
	parent.add_child(l)


func _option(parent: Control, label: String, items: Array[String]) -> OptionButton:
	var ob := OptionButton.new()
	ob.add_theme_font_size_override(&"font_size", 8)
	for item: String in items:
		ob.add_item(item)
	_row(parent, label, ob)
	return ob


func _slider(parent: Control, label: String, mn: float, mx: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row(parent, label, s)
	return s


func _row(parent: Control, label: String, control: Control) -> void:
	var box := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.add_theme_font_size_override(&"font_size", 8)
	l.custom_minimum_size = Vector2(80, 0)
	box.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(control)
	parent.add_child(box)


func _btn(parent: Control, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override(&"font_size", 8)
	b.pressed.connect(action)
	parent.add_child(b)
