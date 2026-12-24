class_name InstrumentCard
extends PanelContainer
## The keys of the organ or piano at the bottom of the screen: which letter plays which key,
## what sounds right now, the stops and the pieces that play by themselves. Everything can be
## clicked as well.

signal pressed(note: int)
signal stop_chosen(i: int)
signal piece_chosen(i: int)

const TITLES: Dictionary = {InstrumentTones.ORGAN: "Orgel", InstrumentTones.PIANO: "Klavier"}
const FIRST := InstrumentKeys.LOWER_C
const LAST := InstrumentKeys.UPPER_C + 19
const WHITE := Vector2(20.0, 46.0)
const BLACK := Vector2(12.0, 28.0)
## Bottom edge above the bottom of the screen (640 × 360 grid).
const ABOVE := 10.0
const HINTS: Array = [["↑ ↓", "Oktave"], ["← →", "Stück"], ["Enter", "Vorspielen"]]
const PAD_HINTS: Array = [
	["LB", "Oktave"],
	["RB", "Halbton"],
	["LT", "Akkord"],
	["RT", "Bass"],
	["RS", "Vorspielen"],
	["B", "Aufstehen"],
]

var _held := PackedInt32Array()
var _shift := 0
var _title: Label
var _stops := HBoxContainer.new()
var _pieces := HBoxContainer.new()
var _board := Control.new()
var _hints := HintBar.new(6, 7)
var _mouse := -1


func _init() -> void:
	name = "InstrumentKarte"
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
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	_title = HudParts.label(NeonPalette.MOON, HudParts.SIZE, false, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	head.add_child(_stops)
	_board.custom_minimum_size = Vector2(_white_count() * WHITE.x, WHITE.y)
	_board.draw.connect(_draw_board)
	_board.gui_input.connect(_on_board_input)
	box.add_child(_board)
	_pieces.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_pieces)
	box.add_child(_hints)


func open(kind: String, pieces: Array) -> void:
	_title.text = TITLES[kind]
	_fill(_stops, InstrumentTones.STOPS if kind == InstrumentTones.ORGAN else [], stop_chosen)
	var names := pieces.map(func(p: Dictionary) -> String: return str(p["titel"]))
	_fill(_pieces, names, piece_chosen)
	for i: int in pieces.size():
		(_pieces.get_child(i) as Button).tooltip_text = str(pieces[i]["komponist"])
	var hints := HINTS.duplicate()
	if kind == InstrumentTones.ORGAN:
		hints.append(["Tab", "Register"])
	hints.append(["Esc", "Aufstehen"])
	_hints.set_hints(hints, PAD_HINTS)
	_held = PackedInt32Array()
	show_octave(0)
	show_stop(0)
	mark_piece(0)
	visible = true


func close() -> void:
	visible = false
	_mouse = -1


func show_held(notes: PackedInt32Array) -> void:
	_held = notes
	_board.queue_redraw()


func show_octave(octave: int) -> void:
	_shift = octave * 12
	_board.queue_redraw()


func show_stop(i: int) -> void:
	_light(_stops, i)


## Piece [param i] is the one that Enter starts.
func mark_piece(i: int) -> void:
	for k: int in _pieces.get_child_count():
		(_pieces.get_child(k) as Button).modulate.a = 1.0 if k == i else 0.65


## Piece [param i] plays; -1 for none.
func show_piece(i: int) -> void:
	_light(_pieces, i)


static func _light(row: Container, lit: int) -> void:
	for k: int in row.get_child_count():
		NeonMenuStyle.set_lit(row.get_child(k) as Button, k == lit)


static func _fill(row: HBoxContainer, names: Array, chosen: Signal) -> void:
	row.add_theme_constant_override("separation", 3)
	for old: Node in row.get_children():
		row.remove_child(old)
		old.queue_free()
	for i: int in names.size():
		var b := Button.new()
		b.text = str(names[i])
		b.focus_mode = Control.FOCUS_NONE
		NeonMenuStyle.style_button(b)
		b.add_theme_font_size_override("font_size", 7)
		b.pressed.connect(func() -> void: chosen.emit(i))
		row.add_child(b)


static func _white_count() -> int:
	return range(FIRST, LAST + 1).filter(func(n: int) -> bool: return _is_white(n)).size()


static func _is_white(note: int) -> bool:
	return not InstrumentKeys.is_black(note)


## Place of key [param note] (without octave shift) on the board.
static func _rect(note: int) -> Rect2:
	var whites := 0
	for n: int in range(FIRST, note):
		whites += int(_is_white(n))
	if _is_white(note):
		return Rect2(whites * WHITE.x, 0.0, WHITE.x, WHITE.y)
	return Rect2(whites * WHITE.x - BLACK.x * 0.5, 0.0, BLACK.x, BLACK.y)


func _draw_board() -> void:
	for black: bool in [false, true]:
		for n: int in range(FIRST, LAST + 1):
			if _is_white(n) != black:
				_draw_key(n, black)


func _draw_key(note: int, black: bool) -> void:
	var r := _rect(note).grow_individual(-0.5, 0.0, -0.5, 0.0)
	var on := _held.has(note + _shift)
	var color := NeonPalette.NIGHT_SKY if black else NeonPalette.MOON
	var ink := NeonPalette.MOON if black else NeonPalette.NIGHT_SKY
	if on:
		color = NeonPalette.NEON_CYAN
		ink = NeonPalette.NIGHT_SKY
	_board.draw_rect(r, color)
	var font := UiFonts.sans_medium()
	if font == null:
		return
	var text := InstrumentKeys.letter(note)
	var at := Vector2(r.position.x, r.end.y - 4.0)
	_board.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 7, ink)


func _on_board_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_mouse_at(_key_at(button.position) if button.pressed else -1)
	elif event is InputEventMouseMotion and _mouse >= 0:
		_mouse_at(_key_at((event as InputEventMouseMotion).position))


func _mouse_at(note: int) -> void:
	if note == _mouse:
		return
	_mouse = note
	pressed.emit(note + _shift if note >= 0 else -1)


func _key_at(at: Vector2) -> int:
	for black: bool in [true, false]:
		for n: int in range(FIRST, LAST + 1):
			if _is_white(n) != black and _rect(n).has_point(at):
				return n
	return -1
