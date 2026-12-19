class_name RoadKindRow
extends HBoxContainer
## Part of the street bar ([RoadBar]): height of the start ([RoadLift], bridge from ramp to
## ramp), construction kind of the new street (automatic / bridge / tunnel, [StreetKind])
## and the underground view (also key O). Buttons only, so the gamepad reaches them.

signal start_step(direction: int)
signal kind_selected(kind: int)
signal underground_toggled(on: bool)

const KINDS: Array = [
	[0, "Auto", "Bauart aus Höhe und Gelände (Brücke über 3 m, Tunnel unter 6 m)"],
	[StreetKind.BRIDGE, "Brücke", "Als Brücke bauen: kein Damm, kreuzungsfrei über Straßen"],
	[StreetKind.TUNNEL, "Tunnel", "Als Tunnel bauen: Gelände bleibt zu, kreuzungsfrei"],
]

var _start: Label
var _kinds := {}
var _under: Button


func _ready() -> void:
	add_child(VSeparator.new())
	_label("Start")
	add_child(_button("−", "Start tiefer (Umschalt+Bild ab)", func() -> void: start_step.emit(-1)))
	_start = Label.new()
	_start.custom_minimum_size = Vector2(34.0, 0.0)
	_start.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_start)
	add_child(_button("+", "Start höher (Umschalt+Bild auf)", func() -> void: start_step.emit(1)))
	show_start(0.0)
	add_child(VSeparator.new())
	var group := ButtonGroup.new()
	for k: Array in KINDS:
		var kind: int = k[0]
		var b := _button(str(k[1]), str(k[2]), func() -> void: kind_selected.emit(kind))
		b.toggle_mode = true
		b.button_group = group
		_kinds[kind] = b
		add_child(b)
	(_kinds[0] as Button).button_pressed = true
	add_child(VSeparator.new())
	_under = _button("Untergrund", "Gelände durchsichtig, Tunnel sichtbar (O)", Callable())
	_under.toggle_mode = true
	_under.toggled.connect(func(on: bool) -> void: underground_toggled.emit(on))
	add_child(_under)


## Shows the start height: "Boden", "+3 m", "−2 m".
func show_start(offset: float) -> void:
	_start.text = RoadBar.lift_text(offset)


## Marks [param kind] as chosen (without signal).
func show_kind(kind: int) -> void:
	(_kinds.get(kind, _kinds[0]) as Button).set_pressed_no_signal(true)


## Flips the underground view (key O); emits [signal underground_toggled].
func toggle_underground() -> void:
	_under.button_pressed = not _under.button_pressed


func is_underground() -> bool:
	return _under.button_pressed


func _label(text_value: String) -> void:
	var lab := Label.new()
	lab.text = text_value
	lab.add_theme_font_size_override("font_size", 8)
	add_child(lab)


func _button(text_value: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text_value
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		b.pressed.connect(cb)
	return b
