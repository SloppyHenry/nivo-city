class_name StoreTag
extends Control
## The texts of a shop on the HUD: the price tag at the goods one looks at, what is in the
## basket, and short notes. Everything is said in words and numbers, colour only helps.

const NOTE_S := 2.6
const TAG_SIZE := Vector2(132, 0)
## The basket line sits above the hotbar (640 × 360 grid).
const ABOVE := 62.0

var _look := HudLook.framed_of(0)
var _tag: PanelContainer
var _name: Label
var _price: Label
var _info: Label
var _basket: Label
var _note: Label
var _note_for := 0.0


func _init() -> void:
	name = "Preisschild"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tag = HudParts.glass(_look, 5, Vector2(6, 4))
	_tag.custom_minimum_size = TAG_SIZE
	add_child(_tag)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 1)
	_tag.add_child(box)
	_name = HudParts.label(_look.text, HudParts.SIZE + 1, false, true)
	_price = HudParts.label(_look.money, HudParts.SIZE + 2, false, true)
	_info = HudParts.label(_look.text, HudParts.SIZE_SMALL)
	for l: Label in [_name, _price, _info]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
	_basket = _line(-ABOVE, _look.text)
	_note = _line(-ABOVE - 16.0, NeonPalette.NEON_YELLOW)
	show_tag("", "", "")
	show_basket("")


func _line(from_bottom: float, color: Color) -> Label:
	var l := HudParts.label(color, HudParts.SIZE + 1, true, true)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.offset_top = from_bottom
	l.offset_bottom = from_bottom
	add_child(l)
	return l


## The tag with [param title], [param price] and [param info]; an empty title hides it.
func show_tag(title: String, price: String, info: String) -> void:
	_tag.visible = not title.is_empty()
	_name.text = title
	_price.text = price
	_price.visible = not price.is_empty()
	_info.text = info
	_info.visible = not info.is_empty()
	_tag.reset_size()


## Puts the tag beside [param at] (share of the screen, 0–1), inside the picture.
func put_at(at: Vector2) -> void:
	var p := at * size + Vector2(14, -_tag.size.y * 0.5)
	if p.x + _tag.size.x > size.x - 8.0:
		p.x = at.x * size.x - _tag.size.x - 14.0
	_tag.position = p.clamp(Vector2(8, 8), size - _tag.size - Vector2(8, 80)).round()


func show_basket(text: String) -> void:
	_basket.text = text


func say(text: String) -> void:
	_note.text = text
	_note_for = NOTE_S


func _process(delta: float) -> void:
	if _note_for > 0.0:
		_note_for -= delta
		if _note_for <= 0.0:
			_note.text = ""
