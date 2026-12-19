class_name LandscapeDialog
extends PanelContainer
## Dialog "Landschaft erzeugen": template, sliders (− and +), seed with "Würfeln" and a small
## preview ([LandscapePreview]). Every control is a button, so the gamepad works it like the
## context bar (D-pad moves, A presses, B closes); Esc closes it for the keyboard.

signal generate_requested(params: Dictionary)

const PREVIEW_PX := 120.0
## Wait after the last change before the preview is computed (s).
const DELAY := 0.2
const AGAIN_MS := 400
const MAX_SEED := 99999

## Returns [HeightField, keep mask, core center] for the preview (asked once per opening).
var source: Callable
var dock: BuildDock
var values: Dictionary = LandscapeParams.preset(LandscapeParams.HILL_TOWN, 1)

var _templates: Array[Button] = []
var _labels: Dictionary = {}
var _seed_edit: LineEdit
var _picture: TextureRect
var _info: Label
var _input: Array = []
var _wait := -1.0
var _press_ms := -100000


func _ready() -> void:
	theme = UiTheme.build()
	name = "LandschaftDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(8.0))
	NeonMenuStyle.glass_panel(self)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	head.add_child(NeonMenuIcon.new(&"sparkle", NeonMenuStyle.heading_color, 11.0))
	var title := NeonGlassStyle.lbl(head, "Landschaft erzeugen", 9, NeonPalette.MOON, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hints := HintBar.new(6, 7)
	hints.set_hints([["Esc", "Schließen"]], [["B", "Schließen"]])
	head.add_child(hints)
	box.add_child(NeonMenuStyle.divider())
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 3)
	box.add_child(row)
	for i: int in LandscapeParams.TEMPLATES.size():
		var b := _btn(LandscapeParams.TEMPLATES[i], _pick.bind(i), 0.0)
		b.add_theme_font_size_override("font_size", 6)
		b.toggle_mode = true
		b.name = "Vorlage%d" % i
		row.add_child(b)
		_templates.append(b)
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 8)
	box.add_child(mid)
	_build_picture(mid)
	_build_sliders(mid)
	box.add_child(NeonMenuStyle.divider())
	_build_footer(box)


func _build_picture(parent: Node) -> void:
	var col := VBoxContainer.new()
	parent.add_child(col)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2.ONE * PREVIEW_PX
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(_picture)
	_info = NeonGlassStyle.lbl(col, "", 6, NeonPalette.UI_TEXT_DIM)


func _build_sliders(parent: Node) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 0)
	parent.add_child(grid)
	for s: Array in LandscapeParams.SLIDERS:
		_stepper(grid, s[0], s[1], float(s[4]))


func _stepper(grid: GridContainer, key: String, title: String, step: float) -> void:
	NeonGlassStyle.lbl(grid, title, 6, NeonPalette.UI_TEXT_DIM)
	var v := NeonGlassStyle.lbl(grid, "", 6, NeonPalette.UI_TEXT, true, true)
	v.custom_minimum_size.x = 26.0
	_labels[key] = v
	_pair(grid, key, step)


## − and + for [param key] (two grid cells or two buttons in a row).
func _pair(parent: Node, key: String, step: float) -> void:
	var dn := _btn("−", _nudge.bind(key, -step), 13.0)
	dn.name = "%s-" % key
	parent.add_child(dn)
	var up := _btn("+", _nudge.bind(key, step), 13.0)
	up.name = "%s+" % key
	parent.add_child(up)


func _build_footer(box: Node) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	NeonGlassStyle.lbl(row, "Seed", 6, NeonPalette.UI_TEXT_DIM)
	_seed_edit = LineEdit.new()
	_seed_edit.custom_minimum_size = Vector2(40.0, 14.0)
	_seed_edit.add_theme_font_size_override("font_size", 6)
	_seed_edit.placeholder_text = "Seed"
	_seed_edit.focus_mode = Control.FOCUS_CLICK  # keyboard field; the gamepad uses − + and dice
	_seed_edit.text_submitted.connect(_typed_seed)
	row.add_child(_seed_edit)
	_pair(row, "seed", 1.0)
	var dice := _btn("Würfeln", _roll, 40.0)
	dice.name = "Wuerfeln"
	row.add_child(dice)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var cancel := _btn("Abbrechen", close, 48.0)
	cancel.name = "Abbrechen"
	row.add_child(cancel)
	var go := _btn("Erzeugen", _generate, 52.0, true)
	go.name = "Erzeugen"
	row.add_child(go)


func _btn(text: String, cb: Callable, width: float, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(width, 15.0)
	NeonMenuStyle.style_button(b, primary)
	b.add_theme_font_size_override("font_size", 6)
	b.pressed.connect(func() -> void: _once(cb))
	return b


## The gamepad's A presses through BuildPad and again through ui_accept: counts once.
func _once(cb: Callable) -> void:
	var now := Time.get_ticks_msec()
	if now - _press_ms < AGAIN_MS:
		return
	_press_ms = now
	cb.call()


## Shows the dialog in the middle; the gamepad focus moves into it.
func open() -> void:
	_input = source.call() if source.is_valid() else []
	visible = true
	_refresh()
	_wait = 0.0
	reset_size()
	position = ((get_parent_area_size() - size) * 0.5).floor()
	if dock != null:
		dock.pad_focus = self
	PadMath.focus_first(self)


func close() -> void:
	visible = false
	if dock != null and dock.pad_focus == self:
		dock.pad_focus = null


func _process(delta: float) -> void:
	if not visible:
		return
	if dock != null and dock.pad_focus != self:
		close()  # gamepad B left the dialog
		return
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			_update_preview()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and key.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _pick(i: int) -> void:
	values = LandscapeParams.preset(i, int(values["seed"]))
	_changed()


func _nudge(key: String, step: float) -> void:
	if key == "seed":
		values["seed"] = wrapi(int(values["seed"]) + int(step), 1, MAX_SEED + 1)
	else:
		values[key] = snappedf(float(values[key]) + step, step)
		values = LandscapeParams.complete(values)
	_changed()


func _roll() -> void:
	values["seed"] = randi_range(1, MAX_SEED)
	_changed()


func _typed_seed(text: String) -> void:
	if text.is_valid_int():
		values["seed"] = clampi(text.to_int(), 1, MAX_SEED)
		_changed()


func _generate() -> void:
	close()
	generate_requested.emit(values.duplicate())


func _changed() -> void:
	_refresh()
	_wait = DELAY


func _refresh() -> void:
	for i: int in _templates.size():
		var active := i == int(values["vorlage"])
		_templates[i].set_pressed_no_signal(active)
		NeonMenuStyle.set_lit(_templates[i], active)
	for key: String in _labels:
		var v := float(values[key])
		var whole := key == "stadt"
		(_labels[key] as Label).text = str(roundi(v)) if whole else "%.1f" % v
	_seed_edit.text = str(values["seed"])


func _update_preview() -> void:
	if _input.size() < 3:
		_info.text = "Keine Vorschau"
		return
	var img := LandscapePreview.image(_input[0], values, _input[1], _input[2])
	if img == null:
		_info.text = "Keine Vorschau"
		return
	_picture.texture = ImageTexture.create_from_image(img)
	_info.text = "Vorschau %d ms" % roundi(LandscapePreview.last_ms)
