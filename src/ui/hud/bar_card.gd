class_name BarCard
extends VBoxContainer
## The slim card at a counter or vending machine: one tile per entry with its number key,
## picture and price, above the hotbar; long lists have pages. Shows only; [ShopOrder] takes
## the keys.

## Tiles on one page: the number keys 1–9.
const PAGE := 9
const TILE := Vector2(34, 34)
const THUMB := 16.0
## Bottom edge above the bottom of the screen (640 × 360 grid): clear of the key hints.
const ABOVE := 68.0
const SAY_S := 2.0
const FLASH_S := 0.3

var goods: Array = []
var chosen := 0
var _look: HudLook
var _row := HBoxContainer.new()
var _note: Label
var _tiles: Array[PanelContainer] = []
var _page := -1
var _flash := 0.0
var _said := 0.0


func _ready() -> void:
	name = "Barkarte"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look = HudLook.framed_of(0)
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 2)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top = -ABOVE
	offset_bottom = -ABOVE
	_note = HudParts.label(NeonPalette.NEON_YELLOW, HudParts.SIZE_SMALL, true)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_note)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 3)
	add_child(_row)
	fill([])


## Shows [param list] (goods of the shop kind); empty hides the card.
func fill(list: Array) -> void:
	goods = list
	visible = not goods.is_empty()
	_note.text = ""
	_page = -1
	mark(0)


## Index of the first entry on the page shown.
func page_start() -> int:
	return maxi(_page, 0) * PAGE


## Entries on the page shown.
func on_page() -> int:
	return _tiles.size()


func _turn_to(page: int) -> void:
	if page == _page:
		return
	_page = page
	for t: PanelContainer in _tiles:
		t.queue_free()
	_tiles.clear()
	for i: int in range(page_start(), mini(page_start() + PAGE, goods.size())):
		_tiles.append(_tile(i - page_start(), goods[i]))


## The marked entry; {} without a card.
func marked() -> Dictionary:
	return goods[chosen] if chosen < goods.size() else {}


func mark(i: int) -> void:
	chosen = posmod(i, maxi(goods.size(), 1))
	@warning_ignore("integer_division")
	_turn_to(chosen / PAGE)
	for k: int in _tiles.size():
		_tiles[k].modulate = Color.WHITE if page_start() + k == chosen else Color(1, 1, 1, 0.72)
	if goods.size() > PAGE:
		_note.text = "%s · %d/%d" % [marked()["name"], chosen + 1, goods.size()]


## The marked entry has been served: a short flash.
func served() -> void:
	_flash = FLASH_S
	_note.text = ""


## A short note above the tiles (why an order failed).
func say(text: String) -> void:
	_note.text = text
	_said = SAY_S


func _process(delta: float) -> void:
	if _said > 0.0:
		_said -= delta
		if _said <= 0.0:
			_note.text = ""
	var at := chosen - page_start()
	if _flash > 0.0 and at < _tiles.size():
		_flash = maxf(_flash - delta, 0.0)
		_tiles[at].modulate = Color.WHITE * (1.0 + 1.5 * _flash / FLASH_S)
		_tiles[at].modulate.a = 1.0


func _tile(i: int, ware: Dictionary) -> PanelContainer:
	var tile := HudParts.glass(_look, NeonMenuStyle.RADIUS, Vector2.ZERO)
	tile.custom_minimum_size = TILE
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var number := HudParts.label(_look.text, HudParts.SIZE_SMALL, true)
	number.text = str(i + 1)
	number.position = Vector2(3.5, 1.0)
	layer.add_child(number)
	var thumb := ItemThumb.new(str(ware["id"]), "", THUMB)
	thumb.size = Vector2(THUMB, THUMB)
	thumb.position = Vector2((TILE.x - THUMB) * 0.5, 6.0)
	layer.add_child(thumb)
	var price := HudParts.label(NeonPalette.NEON_YELLOW, HudParts.SIZE_SMALL, true)
	price.text = str(int(ware["preis"]))
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price.position = Vector2(0.0, TILE.y - 11.0)
	price.size = Vector2(TILE.x, 9.0)
	layer.add_child(price)
	tile.add_child(layer)
	_row.add_child(tile)
	return tile
