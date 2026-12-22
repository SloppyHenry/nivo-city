class_name RoadKindRow
extends HBoxContainer
## Part of the street bar ([RoadBar]): construction kind of the new street (automatic by
## default; bridge or tunnel forced only as an exception, [StreetKind]) and the underground
## view (also key O). The view is only a view, not a build mode: it also switches on by
## itself while the preview runs below the terrain ([method auto_underground]).
## Buttons only, so the gamepad reaches them.

signal kind_selected(kind: int)
signal underground_toggled(on: bool)

const KINDS: Array = [
	[0, "Auto", "Bauart aus der Höhe: über dem Gelände Brücke, darunter Tunnel"],
	[StreetKind.BRIDGE, "Brücke", "Ausnahme: ganze Strecke als Brücke, auch dicht am Boden"],
	[StreetKind.TUNNEL, "Tunnel", "Ausnahme: ganze Strecke als Tunnel, Gelände bleibt zu"],
]

var _kinds := {}
var _kind_line: VSeparator
var _kind_title: Label
var _under: Button
## The player switched the view on (button or O); the automatic switch then leaves it alone.
var _manual := false


func _ready() -> void:
	_kind_line = VSeparator.new()
	add_child(_kind_line)
	_kind_title = _label("Bauart")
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
	_under = _button("Untergrund", "Ansicht: Gelände durchsichtig, Tunnel sichtbar (O)", Callable())
	_under.toggle_mode = true
	_under.pressed.connect(func() -> void: _manual = _under.button_pressed)
	_under.toggled.connect(func(on: bool) -> void: underground_toggled.emit(on))
	add_child(_under)


## Marks [param kind] as chosen (without signal).
func show_kind(kind: int) -> void:
	(_kinds.get(kind, _kinds[0]) as Button).set_pressed_no_signal(true)


## Shows the construction kinds only for the forms that use them; the view button stays.
func show_kinds(on: bool) -> void:
	_kind_line.visible = on
	_kind_title.visible = on
	for k: int in _kinds:
		(_kinds[k] as Button).visible = on


## Flips the underground view (key O); emits [signal underground_toggled].
func toggle_underground() -> void:
	_under.button_pressed = not _under.button_pressed
	_manual = _under.button_pressed


## The preview runs below the terrain ([param below]): the view follows, unless the player
## switched it on by hand.
func auto_underground(below: bool) -> void:
	if _manual or _under.button_pressed == below:
		return
	_under.button_pressed = below


func is_underground() -> bool:
	return _under.button_pressed


func _label(text_value: String) -> Label:
	var lab := Label.new()
	lab.text = text_value
	lab.add_theme_font_size_override("font_size", 6)
	lab.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	add_child(lab)
	return lab


func _button(text_value: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text_value
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	NeonMenuStyle.style_button(b, false)
	b.add_theme_font_size_override("font_size", 6)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b
