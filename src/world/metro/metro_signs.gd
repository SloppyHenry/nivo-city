class_name MetroSigns
extends SubViewport
## Screens and signs of one train: line, destination, next stop and the stops to come with
## their other lines, from the timetable (`MetroMapNative.board`). One sheet for the whole
## train, painted again only when something on it changes.

## Places on the sheet, as the models use them (`atlas.py`).
const LINE := Rect2(400, 0, 96, 96)
const GOAL := Rect2(0, 40, 256, 40)
const STOP := Rect2(0, 84, 224, 40)
const LIST := Rect2(0, 128, 136, 80)
const ROUTE := Rect2(288, 128, 192, 64)
const DESK_NAME := Rect2(223, 136, 41, 12)
const DESK_SPEED := Rect2(166, 178, 22, 8)
const SIZE := Vector2i(512, 256)
const FONT := "res://assets/fonts/Silkscreen-%s.ttf"
## Values before the stations in a board.
const HEAD := 5
const ROWS := 5
const INK := Color("0d1418")
const CREAM := Color("e8dcc2")
const PASSED := Color("62706f")
const AMBER := Color("ecb04a")
const RAIL := Color("3a4a4e")

static var _bold: Font
static var _plain: Font

var material := ShaderMaterial.new()
var layout: MetroLayout
var line: MetroLayout.Line
var _kind := ""
var _board := PackedInt32Array()
var _paper := Control.new()


static func create(p_line: MetroLayout.Line, p_layout: MetroLayout) -> MetroSigns:
	var out := MetroSigns.new()
	out.name = "Anzeigen"
	out.line = p_line
	out.layout = p_layout
	out._kind = p_line.kind
	out.size = SIZE
	out.disable_3d = true
	out.gui_disable_input = true
	out.render_target_update_mode = SubViewport.UPDATE_ONCE
	out.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	out._paper.size = SIZE
	out._paper.draw.connect(out._paint)
	out.add_child(out._paper)
	out.material.shader = MetroStock.material(out._kind, "anzeige").shader
	out.material.set_shader_parameter("sheet", out.get_texture())
	return out


## Paints the state [param board] unless it is already there.
func show_board(board: PackedInt32Array) -> void:
	if board == _board or board.size() <= HEAD:
		return
	_board = board
	_paper.queue_redraw()
	render_target_update_mode = SubViewport.UPDATE_ONCE


## Picture of the LED ceiling.
static func mood(board: PackedInt32Array) -> int:
	return board[4] if board.size() > HEAD else 0


func _paint() -> void:
	var base := load(MetroStock.SHEET % [_kind, "anzeige"]) as Texture2D
	_paper.draw_texture(base, Vector2.ZERO)
	if _board.size() <= HEAD:
		return
	var stops := _board.slice(HEAD)
	var at := _board[0]
	var goal := _name(stops[-1])
	var next := _name(stops[at])
	var glow := line.color.lerp(Color.WHITE, 0.25)
	_sign(GOAL, goal, AMBER if _kind == "stadtbahn" else glow)
	_sign(STOP, next, AMBER if _kind == "stadtbahn" or _board[2] == 1 else glow)
	_paint_line()
	_paint_list(stops, at, goal)
	_paint_route(stops, at, goal)
	_paper.draw_rect(DESK_NAME, INK)
	_text(DESK_NAME.position + Vector2(2, 0), next, 8, CREAM, false, DESK_NAME.size.x - 3)
	_paper.draw_rect(DESK_SPEED, INK)


## Text as large as fits in the middle of [param place].
func _sign(place: Rect2, text: String, color: Color) -> void:
	_paper.draw_rect(place, Color("0e0e10"))
	var size := 24
	while size > 8 and _width(text, size, true) > place.size.x - 8.0:
		size -= 8
	var wide := minf(_width(text, size, true), place.size.x - 4.0)
	var high := _font(true).get_height(size)
	var from := place.position + ((place.size - Vector2(wide, high)) * 0.5).floor()
	_text(from, text, size, color, true, place.size.x - 4.0)


func _paint_line() -> void:
	var middle := LINE.get_center()
	var ring := line.color
	_paper.draw_rect(LINE, Color("181c20"))
	_paper.draw_circle(middle, 46.0, ring)
	_paper.draw_circle(middle, 38.0, CREAM if _kind == "stadtbahn" else Color("14242c"))
	var size := 40
	while size > 16 and _width(line.name, size, true) > 70.0:
		size -= 8
	var area := Vector2(_width(line.name, size, true), _font(true).get_height(size))
	var ink := ring.darkened(0.45) if _kind == "stadtbahn" else ring
	_text((middle - area * 0.5).round(), line.name, size, ink, true, 90.0)


## Header of a screen: line, destination.
func _header(place: Rect2, goal: String) -> void:
	_paper.draw_rect(place, INK)
	var dark := line.color.darkened(0.62)
	_paper.draw_rect(Rect2(place.position, Vector2(place.size.x, 14)), dark)
	var tag := _width(line.name, 8, true) + 5.0
	_paper.draw_rect(Rect2(place.position + Vector2(3, 2), Vector2(tag, 10)), CREAM)
	_text(place.position + Vector2(5, 1), line.name, 8, dark, true, tag)
	var from := place.position + Vector2(tag + 7.0, 3)
	_paper.draw_colored_polygon(
		PackedVector2Array([from, from + Vector2(4, 4), from + Vector2(0, 8)]), CREAM
	)
	_text(from + Vector2(9, -2), goal, 8, CREAM, true, place.end.x - from.x - 10.0)


func _paint_list(stops: PackedInt32Array, at: int, goal: String) -> void:
	_header(LIST, goal)
	var first := _first(stops.size(), at, ROWS)
	var rows := mini(ROWS, stops.size())
	var left := LIST.position.x
	for r: int in rows:
		var i := first + r
		var y := LIST.position.y + 16.0 + r * 13.0
		var gone := i < at
		if r + 1 < rows:
			var rail := RAIL if gone else line.color
			_paper.draw_rect(Rect2(left + 9, y + 5, 3, 13), rail)
		if i == at:
			_paper.draw_rect(Rect2(left + 17, y - 1, LIST.size.x - 19.0, 12), line.color)
		_dot(Vector2(left + 10, y + 5), gone, 4.0 if i == at or i == stops.size() - 1 else 3.0)
		var color := PASSED if gone else INK if i == at else CREAM
		var others := _others(stops[i])
		var tag := 0.0 if others.is_empty() or gone else _width(others, 8, true) + 3.0
		_text(Vector2(left + 21, y - 1), _name(stops[i]), 8, color, i == at, 112.0 - tag)
		if tag > 0.0:
			var ink := INK if i == at else AMBER
			_text(Vector2(LIST.end.x - tag, y - 1), others, 8, ink, true, tag)


func _paint_route(stops: PackedInt32Array, at: int, goal: String) -> void:
	_header(ROUTE, goal)
	var shown := mini(4, stops.size())
	var first := _first(stops.size(), at, shown)
	var gap := 164.0 / maxf(shown - 1, 1)
	var from := ROUTE.position + Vector2(14, 0)
	for k: int in shown - 1:
		var color := RAIL if first + k < at else line.color
		_paper.draw_rect(Rect2(from.x + k * gap, from.y + 30, gap, 4), color)
	for k: int in shown:
		var i := first + k
		var x := roundf(from.x + k * gap)
		_dot(Vector2(x, from.y + 32), i < at, 5.0 if i == at else 4.0)
		var text := _name(stops[i])
		var wide := minf(_width(text, 8, i == at), 92.0)
		var y := from.y + (42.0 if k % 2 == 0 else 16.0)
		var x0 := clampf(x - wide * 0.5, ROUTE.position.x + 3.0, ROUTE.end.x - 3.0 - wide)
		if i == at:
			_paper.draw_rect(Rect2(x0 - 3, y, wide + 5, 11), line.color)
		var color := INK if i == at else PASSED if i < at else CREAM
		_text(Vector2(x0, y), text, 8, color, i == at, wide + 1.0)
	var others := _others(stops[at])
	if not others.is_empty():
		_text(
			Vector2(ROUTE.position.x + 3, ROUTE.position.y + 53), "+ " + others, 8, AMBER, true, 180
		)


func _dot(middle: Vector2, gone: bool, half: float) -> void:
	var size := Vector2.ONE * half
	_paper.draw_rect(Rect2(middle - size, size * 2.0), RAIL if gone else line.color)
	size -= Vector2.ONE * 2.0
	_paper.draw_rect(Rect2(middle - size, size * 2.0), INK if gone else CREAM)


## First stop shown when only [param rows] of [param count] fit: one that is gone stays.
static func _first(count: int, at: int, rows: int) -> int:
	return clampi(at - 1, 0, maxi(count - rows, 0))


func _name(id: int) -> String:
	var hall := layout.hall(id)
	return "" if hall == null else hall.name.to_upper()


## Other lines at station [param id].
func _others(id: int) -> String:
	var out := PackedStringArray()
	for l: MetroLayout.Line in layout.lines:
		if l != line and id in l.stops and not l.name in out:
			out.append(l.name)
	return " ".join(out)


static func _font(bold: bool) -> Font:
	if _bold == null:
		for thick: bool in [true, false]:
			var f := (load(FONT % ("Bold" if thick else "Regular")) as FontFile).duplicate()
			f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			f.hinting = TextServer.HINTING_NONE
			f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			if thick:
				_bold = f
			else:
				_plain = f
	return _bold if bold else _plain


static func _width(text: String, size: int, bold: bool) -> float:
	return _font(bold).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## [param text] with its top left at [param at], cut off after [param room] px.
func _text(at: Vector2, text: String, size: int, color: Color, bold: bool, room: float) -> void:
	while text.length() > 1 and _width(text, size, bold) > room:
		text = text.left(-1)
	var font := _font(bold)
	var base := at + Vector2(0, font.get_ascent(size))
	_paper.draw_string(font, base.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
