class_name WorkshopMixer
extends PanelContainer
## Free colour beside the fixed swatches: three bars for hue, saturation and brightness, moved
## with the mouse or with the direction keys once mixing was switched on (F / E, pad X).

## A new colour as `#rrggbb`.
signal mixed(color: String)

const PLACE := Rect2(120, 112, 112, 72)
const ROWS: Array[String] = ["Farbton", "Sättigung", "Helligkeit"]
const BAR := Vector2(58, 9)
## Bar steps drawn per row and the share of a bar per key press.
const STEPS := 29
const KEY_STEP := 0.025
## Colour to start from where the player has none yet.
const START := "#1e90a7"

## Direction keys move the bars instead of the menu.
var keys := false
var _hsv := Vector3(0.52, 0.8, 0.65)
var _row := 0
var _text: Label
var _bars: Array[Control] = []


func _init() -> void:
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(6.0))
	position = PLACE.position
	size = PLACE.size
	visible = false
	NeonMenuStyle.glass_panel(self, NeonMenuBg.Kind.PANEL, NeonMenuStyle.RADIUS_WINDOW)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	add_child(col)
	for i: int in ROWS.size():
		var line := HBoxContainer.new()
		col.add_child(line)
		var name := WorkshopWidgets.label(line, ROWS[i], 6, WorkshopWidgets.DIM)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bar := Control.new()
		bar.custom_minimum_size = BAR
		bar.mouse_filter = Control.MOUSE_FILTER_STOP
		bar.draw.connect(_draw_bar.bind(bar, i))
		bar.gui_input.connect(_drag.bind(bar, i))
		line.add_child(bar)
		_bars.append(bar)
	_text = WorkshopWidgets.label(col, "", 7, WorkshopWidgets.TEXT, true)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


static func text_of(hsv: Vector3) -> String:
	return "#" + Color.from_hsv(hsv.x, hsv.y, hsv.z).to_html(false)


## Shows or hides the bars; [param color] is the colour on the car.
func show_color(open: bool, color: String) -> void:
	visible = open
	if not open:
		keys = false
		return
	# Grey and black keep the hue that was set before.
	if color != text_of(_hsv) and not color.is_empty():
		var c := Color(color)
		_hsv = Vector3(c.h if c.s > 0.01 and c.v > 0.01 else _hsv.x, c.s, c.v)
	_text.text = color.to_upper()
	for bar: Control in _bars:
		bar.queue_redraw()


## Direction keys while mixing; true if [param event] was for the bars.
func handle(event: InputEvent) -> bool:
	if not visible:
		return false
	if event.is_action_pressed("interact"):
		keys = not keys
	elif not keys:
		return false
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		keys = false
	elif event.is_action_pressed("ui_up", true):
		_row = wrapi(_row - 1, 0, ROWS.size())
	elif event.is_action_pressed("ui_down", true):
		_row = wrapi(_row + 1, 0, ROWS.size())
	elif event.is_action_pressed("ui_left", true):
		_move(_row, _hsv[_row] - KEY_STEP)
	elif event.is_action_pressed("ui_right", true):
		_move(_row, _hsv[_row] + KEY_STEP)
	else:
		return false
	for bar: Control in _bars:
		bar.queue_redraw()
	return true


func _move(row: int, to: float) -> void:
	_hsv[row] = wrapf(to, 0.0, 1.0) if row == 0 else clampf(to, 0.0, 1.0)
	mixed.emit(text_of(_hsv))


func _drag(event: InputEvent, bar: Control, row: int) -> void:
	var click := event as InputEventMouseButton
	var move := event as InputEventMouseMotion
	var pressed := click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	if pressed or (move != null and move.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_row = row
		_move(row, clampf((event as InputEventMouse).position.x / bar.size.x, 0.0, 0.999))


## The colours a bar leads to in blocks, the current place framed.
func _draw_bar(bar: Control, row: int) -> void:
	var wide := bar.size.x / STEPS
	for i: int in STEPS:
		var c := _hsv
		c[row] = (float(i) + 0.5) / STEPS
		if row == 0:
			c = Vector3(c.x, 0.85, 0.95)
		bar.draw_rect(
			Rect2(i * wide, 1.0, wide + 0.5, bar.size.y - 2.0), Color.from_hsv(c.x, c.y, c.z)
		)
	var x := _hsv[row] * (bar.size.x - 3.0)
	bar.draw_rect(Rect2(x, 0.0, 3.0, bar.size.y), WorkshopWidgets.TEXT)
	if keys and row == _row:
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), WorkshopWidgets.accent, false, 1.0)
