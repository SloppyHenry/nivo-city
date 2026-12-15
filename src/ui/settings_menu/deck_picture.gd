class_name DeckPicture
extends Control
## Pixel-art Steam Deck ([DeckArt]) with the job of every button listed below it
## (docs/concepts/CONTROLLER.md). Pick a button (click, or the D-pad and A), then press or click
## the button whose job it should take: two regular buttons swap their jobs, a back button
## copies one. [signal assign] reports the choice; the controls tab stores it.

## Physical button [param target] should take the job of physical button [param source].
signal assign(target: int, source: int)
signal status_changed(text: String)

const ROW := 8.0
const ROWS := 11
const GAP := 4.0
const NAME_W := 30.0
const FONT_SIZE := NeonMenuStyle.SIZE_SMALL

## Layout shown (physical button -> job, see [PadBinds]) and the button names.
var map: Dictionary = {}
var family := PadDevice.Family.XBOX
var _spots: Array[Dictionary] = []
var _picture: Texture2D
var _scale := 1.0
var _art := Vector2.ZERO
var _selected := -1
var _hover := -1
var _capturing := false
var _font: Font


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var built := DeckArt.build()
	_picture = built["texture"]
	_spots.assign(built["spots"])
	_font = UiFonts.sans()
	custom_minimum_size.y = DeckArt.SIZE.y + GAP + ROW * ROWS
	focus_exited.connect(_stop)
	focus_entered.connect(_on_focus)
	resized.connect(_place)


func show_layout(new_map: Dictionary, new_family: PadDevice.Family) -> void:
	map = new_map
	family = new_family
	queue_redraw()


## Text for the status line below the picture.
func status() -> String:
	if _selected < 0:
		return DeckTexts.HELP
	var button := _button(_selected)
	var name := _spot_name(_selected)
	if button < 0:
		return DeckTexts.FIXED % name
	if not _capturing:
		return DeckTexts.IDLE % [name, job_text(button)]
	if button in PadBinds.PADDLES:
		return DeckTexts.ASK_BACK % [name, name, name]
	return DeckTexts.ASK % [name, name]


## Name of [param button] in the current family ("A", "Kreuz", "L4").
func button_name(button: int) -> String:
	return PadGlyphs.family_name(str(PadBinds.NAMES.get(button, "?")), family)


## Job text of physical [param button] in [member map].
func job_text(button: int) -> String:
	if button in PadBinds.PADDLES:
		return "wie " + button_name(map[button]) if map.has(button) else "frei"
	return str(DeckTexts.JOBS.get(PadBinds.logical_in(map, button), ""))


func _place() -> void:
	_scale = maxf(floorf(size.x / DeckArt.SIZE.x), 1.0)
	_art = Vector2(roundf((size.x - DeckArt.SIZE.x * _scale) * 0.5), 0.0)
	custom_minimum_size.y = DeckArt.SIZE.y * _scale + GAP + ROW * ROWS
	queue_redraw()


func _process(_delta: float) -> void:
	if _capturing:
		queue_redraw()


func _draw() -> void:
	draw_texture_rect(_picture, Rect2(_art, Vector2(DeckArt.SIZE) * _scale), false)
	for i: int in _spots.size():
		var tint := _tint(i)
		if tint.a > 0.0:
			draw_texture_rect(_spots[i]["texture"], _spot_rect(i), false, tint)
		_draw_glyph(i)
		_draw_row(i)
	var back := "Rückseite"
	var x := _art.x + (DeckArt.SIZE.x * _scale - _text_w(back)) * 0.5
	var base := Vector2(x, _art.y + (DeckArt.SIZE.y - 1) * _scale)
	draw_string(_font, base, back, 0, -1, FONT_SIZE, NeonPalette.UI_TEXT_DIM)
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), NeonPalette.UI_FOCUS * Color(1, 1, 1, 0.5), false)


## Highlight over part [param index]: picked, under the mouse or changed.
func _tint(index: int) -> Color:
	if index == _selected and (not _capturing or int(Time.get_ticks_msec() / 300.0) % 2 == 0):
		return NeonPalette.UI_FOCUS * Color(1, 1, 1, 0.85)
	if index == _hover:
		return NeonPalette.UI_ACCENT * Color(1, 1, 1, 0.6)
	if _button(index) >= 0 and map.has(_button(index)):
		return NeonPalette.NEON_YELLOW * Color(1, 1, 1, 0.4)
	return Color(0, 0, 0, 0)


## Letter or symbol on the face buttons, in the names of the family.
func _draw_glyph(index: int) -> void:
	var button := _button(index)
	if button < JOY_BUTTON_A or button > JOY_BUTTON_Y:
		return
	var rows: Array = DeckArt.GLYPHS.get(button_name(button), [])
	if rows.is_empty():
		return
	DeckArt.draw_glyph(self, _art, _spots[index]["centre"], rows, _scale)


func _draw_row(index: int) -> void:
	var row := _row_rect(index)
	if index == _selected or index == _hover:
		draw_rect(row, NeonPalette.UI_FOCUS * Color(1, 1, 1, 0.22))
	var button := _button(index)
	var fixed := button < 0
	var y := row.position.y + _font.get_ascent(FONT_SIZE) + 0.5
	var dim := NeonPalette.UI_TEXT_DIM
	var name := _fit(_spot_name(index), NAME_W - 3.0)
	draw_string(
		_font,
		Vector2(row.position.x + 2.0, y),
		name,
		0,
		-1,
		FONT_SIZE,
		dim if fixed else NeonPalette.UI_ACCENT
	)
	var job: String = _spots[index]["job"] if fixed else job_text(button)
	var tone := NeonPalette.UI_TEXT
	if fixed:
		tone = dim
	elif map.has(button):
		tone = NeonPalette.NEON_YELLOW
	job = _fit(job, row.size.x - NAME_W - 2.0)
	draw_string(_font, Vector2(row.position.x + NAME_W, y), job, 0, -1, FONT_SIZE, tone)


func _button(index: int) -> int:
	return int(_spots[index]["button"])


func _spot_name(index: int) -> String:
	var button := _button(index)
	return str(_spots[index]["name"]) if button < 0 else button_name(button)


func _spot_rect(index: int) -> Rect2:
	var box: Rect2i = _spots[index]["box"]
	return Rect2(_art + Vector2(box.position) * _scale, Vector2(box.size) * _scale)


## List row of [param index]: left column for the left half of the Deck.
func _row_rect(index: int) -> Rect2:
	var column: int = _spots[index]["column"]
	var width := (size.x - GAP) * 0.5
	var top := DeckArt.SIZE.y * _scale + GAP
	var row := index - column * ROWS
	return Rect2(column * (width + GAP), top + row * ROW, width, ROW)


func _text_w(text: String) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


## [param text] cut with "…" to fit [param room] UI pixels.
func _fit(text: String, room: float) -> String:
	if _text_w(text) <= room:
		return text
	while text.length() > 1 and _text_w(text + "…") > room:
		text = text.left(-1)
	return text + "…"


func _stop() -> void:
	_capturing = false
	status_changed.emit(status())
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		var over := _index_at(motion.position)
		if over != _hover:
			_hover = over
			queue_redraw()
		return
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		grab_focus()
		_pick(_index_at(mouse.position))
	elif not _capturing:
		_navigate(event)


## While waiting for the new button every pad press is the answer, Esc cancels.
func _input(event: InputEvent) -> void:
	if not _capturing:
		return
	var button := event as InputEventJoypadButton
	var key := event as InputEventKey
	if button != null:
		get_viewport().set_input_as_handled()
		var index := int(button.button_index)
		if button.pressed and (index in PadBinds.SWAPPABLE or index in PadBinds.PADDLES):
			_finish(index)
	elif key != null and key.pressed and key.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_stop()


func _navigate(event: InputEvent) -> void:
	var next := -1
	if event.is_action_pressed("ui_accept"):
		accept_event()
		_pick(_selected if _selected >= 0 else _column(0)[0])
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		var column := _column(_spots[maxi(_selected, 0)]["column"])
		var at := column.find(_selected) + (1 if event.is_action_pressed("ui_down") else -1)
		next = column[at] if at >= 0 and at < column.size() else -1
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		var other := _column(1 if event.is_action_pressed("ui_right") else 0)
		var mine := _column(_spots[maxi(_selected, 0)]["column"])
		next = other[clampi(mine.find(_selected), 0, other.size() - 1)]
	if next >= 0:
		accept_event()
		_select(next)


## Picks part [param index]: the button to change, or while waiting the job to take.
func _pick(index: int) -> void:
	if _capturing:
		if index >= 0 and _button(index) >= 0:
			_finish(_button(index))
		else:
			_stop()
		return
	_select(index)
	_capturing = index >= 0 and _button(index) >= 0
	status_changed.emit(status())


func _select(index: int) -> void:
	_selected = index
	status_changed.emit(status())
	queue_redraw()


func _finish(source: int) -> void:
	_capturing = false
	queue_redraw()
	assign.emit(_button(_selected), source)


## Parts of a column that can be changed, top to bottom.
func _column(side: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in _spots.size():
		if _spots[i]["column"] == side and _button(i) >= 0:
			out.append(i)
	return out


func _index_at(point: Vector2) -> int:
	for i: int in _spots.size():
		if _spot_rect(i).grow(1.0).has_point(point) or _row_rect(i).has_point(point):
			return i
	return -1


func _on_focus() -> void:
	if _selected < 0:
		_select(_column(0)[0])
