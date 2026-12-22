class_name HudLamp
extends Control
## A small blinking lamp: "look into the orders menu". Hidden and idle while off.

const PERIOD := 1.4

var _color: Color
var _time := 0.0


func _init(color: Color, side := 5.0) -> void:
	name = "OfferLamp"
	_color = color
	custom_minimum_size = Vector2(side, side)
	size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)


## Switches the lamp on or off; blinking only runs while it is on.
func set_lit(on: bool) -> void:
	if on == visible:
		return
	visible = on
	set_process(on)
	_time = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var pulse := 0.5 + 0.5 * cos(_time * TAU / PERIOD)
	var mid := size * 0.5
	draw_circle(mid, size.x * 0.5 + 1.0, Color(_color, 0.25 * pulse))
	draw_circle(mid, size.x * 0.4, Color(_color, 0.45 + 0.55 * pulse))
