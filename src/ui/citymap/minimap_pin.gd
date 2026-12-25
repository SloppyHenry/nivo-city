class_name MinimapPin
extends Node2D
## One badge on the [Minimap]: drawn once, then only moved, so that it stays upright cheaply.

var at := Vector2.ZERO
var _pin: Dictionary


func _init(pin: Dictionary) -> void:
	_pin = pin.duplicate()
	_pin["px"] = Vector2.ZERO
	at = pin["place"]["at"]


func _draw() -> void:
	var one: Array[Dictionary] = [_pin]
	MapPins.draw(self, one, true, Minimap.PIN_RADIUS)
