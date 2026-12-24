class_name StageCard
extends PanelContainer
## The controls of a desk for sound and light at the bottom of the screen: sliders, scenes,
## colors, strobe and blackout. Shows and reports only; [StagePlay] sends.

signal changed(part: String, key: String, value: Variant)
signal automatic

## [part, key, title, from, to, step, value of the automatic show].
const SOUND: Array[Array] = [
	["ton", "laut", "Lautstärke", 0.0, 1.0, 0.05, 1.0],
	["ton", "bass", "Bass", -12.0, 6.0, 1.0, 0.0],
	["ton", "mitten", "Mitten", -12.0, 6.0, 1.0, 0.0],
	["ton", "hoehen", "Höhen", -12.0, 6.0, 1.0, 0.0],
	["ton", "hall", "Hall", 0.0, 1.0, 0.05, 0.0],
	["ton", "echo", "Echo", 0.0, 1.0, 0.05, 0.0],
	["ton", "filter", "Filter", 0.0, 1.0, 0.05, 0.0],
]
const LIGHT: Array[Array] = [
	["licht", "hell", "Helligkeit", 0.0, 1.0, 0.05, 1.0],
	["licht", "bewegung", "Bewegung", 0.0, 1.5, 0.1, 1.0],
	["licht", "tempo", "Tempo", 0.25, 2.0, 0.25, 1.0],
	["licht", "nebel", "Nebel", 0.0, 1.0, 0.05, 0.5],
]
const LIFT: Array = ["licht", "rig", "Traversen", 0.0, 1.0, 0.05, 0.0]
const SCENES: Array[String] = ["Auto", "Ruhig", "Flächen", "Aufbau", "Drop"]
const SCENE_KEYS: Array[String] = ["", "ruhig", "flaechen", "aufbau", "drop"]
const COLUMN := 196.0
const SWATCH := Vector2(22.0, 12.0)
## Bottom edge above the bottom of the screen (640 × 360 grid).
const ABOVE := 3.0
const SAY_S := 1.6
## So long (ms) an own change wins against the state of the server.
const OWN_MS := 1200
const KEYS: Array = [
	["1-5", "Szene"], ["Leertaste", "Strobo"], ["B", "Blackout"], ["R", "Automatik"], ["Esc", "Weg"]
]
const KEYS_SOUND: Array = [["R", "Zurücksetzen"], ["Esc", "Weg"]]
const PAD: Array = [
	["LB", "Szene"], ["RB", "Szene"], ["X", "Strobo"], ["Y", "Blackout"], ["B", "Weg"]
]
const PAD_SOUND: Array = [["B", "Weg"]]

var _reach := 0
var _note := HudParts.label(NeonPalette.NEON_YELLOW, HudParts.SIZE_SMALL)
var _columns := HBoxContainer.new()
var _hints := HintBar.new(6, 7)
var _sliders: Dictionary[String, HSlider] = {}
var _usual: Dictionary[String, float] = {}
var _touched: Dictionary[String, int] = {}
var _scenes: Array[Button] = []
var _colors: Array[Button] = []
var _strobe: Button
var _dark: Button
var _scene := 0
var _said := 0.0


func _init() -> void:
	name = "Pultkarte"
	visible = false
	add_to_group(MouseCapture.OVERLAY_GROUP)
	theme = UiTheme.build()
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(6.0))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top = -ABOVE
	offset_bottom = -ABOVE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	add_child(box)
	_columns.add_theme_constant_override("separation", 14)
	box.add_child(_columns)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.visible = false
	box.add_child(_note)
	box.add_child(_hints)


func can(what: int) -> bool:
	return _reach & what != 0


func is_dark() -> bool:
	return _dark != null and _dark.button_pressed


func scene_index() -> int:
	return _scene


## Scene [param i] of [constant SCENES]; shown at once, before the server has answered.
func pick_scene(i: int) -> void:
	_scene = i
	_touched["szene"] = Time.get_ticks_msec()
	_mark(_scenes, i)
	changed.emit("licht", "szene", SCENE_KEYS[i] if i > 0 else null)


func toggle_dark() -> void:
	_dark.button_pressed = not _dark.button_pressed
	_pick_dark()


func _pick_dark() -> void:
	_touched["blackout"] = Time.get_ticks_msec()
	NeonMenuStyle.set_lit(_dark, _dark.button_pressed)
	changed.emit("licht", "blackout", _dark.button_pressed)


## An own change is shown for a while before the state of the server counts again.
func _is_own(id: String) -> bool:
	return Time.get_ticks_msec() - _touched.get(id, -OWN_MS) < OWN_MS


## [param reach]: 1 light, 2 sound, 3 both; [param lift]: the trusses can be lowered.
func open(reach: int, lift: bool) -> void:
	_reach = reach
	_clear()
	if can(StageLink.SOUND):
		_add_sound()
	if can(StageLink.LIGHT):
		_add_light(lift)
	var light := can(StageLink.LIGHT)
	_hints.set_hints(KEYS if light else KEYS_SOUND, PAD if light else PAD_SOUND)
	visible = true
	var first: HSlider = _sliders.values()[0]
	first.grab_focus.call_deferred()


func close() -> void:
	visible = false
	_reach = 0


## The next state of the server counts at once.
func forget() -> void:
	_touched.clear()


func say(text: String) -> void:
	_note.text = text
	_note.visible = true
	_said = SAY_S


func _process(delta: float) -> void:
	if _said > 0.0:
		_said -= delta
		if _said <= 0.0:
			_note.visible = false


## Shows the settings [param desk] {licht, ton} of the server.
func show_state(desk: Dictionary) -> void:
	for id: String in _sliders:
		if _is_own(id):
			continue
		var path := id.split("/")
		var value: Variant = (desk.get(path[0], {}) as Dictionary).get(path[1])
		var slider := _sliders[id]
		slider.set_value_no_signal(float(value) if value != null else _usual[id])
	if not can(StageLink.LIGHT):
		return
	var light: Dictionary = desk.get("licht", {})
	var scene: Variant = light.get("szene")
	if not _is_own("szene"):
		_scene = maxi(SCENE_KEYS.find(str(scene)), 0) if scene != null else 0
		_mark(_scenes, _scene)
	var color: Variant = light.get("farbe")
	_mark(_colors, int(color) + 1 if color != null else 0)
	if not _is_own("blackout"):
		_dark.set_pressed_no_signal(bool(light.get("blackout", false)))
		NeonMenuStyle.set_lit(_dark, _dark.button_pressed)


## The scene the lamps show right now ([member LightShow.scene]).
func show_scene(scene: String) -> void:
	if _strobe != null:
		NeonMenuStyle.set_lit(_strobe, scene == "Strobo")


static func _mark(buttons: Array[Button], lit: int) -> void:
	for i: int in buttons.size():
		NeonMenuStyle.set_lit(buttons[i], i == lit)


func _clear() -> void:
	for child: Node in _columns.get_children():
		_columns.remove_child(child)
		child.queue_free()
	_sliders.clear()
	_usual.clear()
	_touched.clear()
	_scenes.clear()
	_colors.clear()
	_strobe = null
	_dark = null
	_note.visible = false


func _add_sound() -> void:
	var column := _column("Ton")
	for row: Array in SOUND:
		_slider(column, row)


func _add_light(lift: bool) -> void:
	var column := _column("Licht")
	var scenes := _row(column)
	for i: int in SCENES.size():
		var b := _button(scenes, SCENES[i], "", Callable())
		b.pressed.connect(pick_scene.bind(i))
		_scenes.append(b)
	var colors := _row(column)
	_colors.append(_button(colors, "Auto", "farbe", func() -> Variant: return null))
	for i: int in LightRig.PALETTE.size():
		var b := _button(colors, "", "farbe", func() -> Variant: return i)
		var dot := HudParts.dot(LightRig.PALETTE[i], 6.0)
		dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
		b.add_child(dot)
		_colors.append(b)
	for row: Array in LIGHT:
		_slider(column, row)
	if lift:
		_slider(column, LIFT)
	var last := _row(column)
	_strobe = _button(last, "Strobo", "strobo", func() -> Variant: return true)
	_dark = _button(last, "Blackout", "", Callable())
	_dark.toggle_mode = true
	_dark.pressed.connect(_pick_dark)
	var reset := _button(last, "Automatik", "", Callable())
	reset.pressed.connect(automatic.emit)


func _column(title: String) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.custom_minimum_size.x = COLUMN
	out.add_theme_constant_override("separation", 2)
	var head := HudParts.label(NeonPalette.MOON, HudParts.SIZE, false, true)
	head.text = title
	out.add_child(head)
	_columns.add_child(out)
	return out


static func _row(column: VBoxContainer) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.add_theme_constant_override("separation", 2)
	column.add_child(out)
	return out


func _button(row: HBoxContainer, text: String, key: String, value: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = SWATCH
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", HudParts.SIZE_SMALL)
	NeonMenuStyle.style_button(b)
	if not key.is_empty():
		b.pressed.connect(func() -> void: changed.emit("licht", key, value.call()))
	row.add_child(b)
	return b


func _slider(column: VBoxContainer, about: Array) -> void:
	var id := "%s/%s" % [about[0], about[1]]
	var row := _row(column)
	var title := HudParts.label(NeonPalette.MOON, HudParts.SIZE_SMALL)
	title.text = about[2]
	title.custom_minimum_size.x = 52.0
	row.add_child(title)
	var slider := HSlider.new()
	slider.min_value = about[3]
	slider.max_value = about[4]
	slider.step = about[5]
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.y = 11.0
	row.add_child(slider)
	_sliders[id] = slider
	_usual[id] = about[6]
	slider.set_value_no_signal(about[6])
	slider.value_changed.connect(
		func(value: float) -> void:
			_touched[id] = Time.get_ticks_msec()
			changed.emit(about[0], about[1], value)
	)
