class_name FurnitureShopUi
extends Control
## Buying menu of the furniture store in the frame of the editors: top bar with cash and
## "Schließen", the catalog as a card strip with search and kind chips bottom centre, the
## chosen piece in the properties panel right (price, size, own stock, amount, "Kaufen"),
## and a status line. Bought pieces are delivered into the furniture storage; buying goes up
## as [signal buy_requested]. Esc closes, Enter buys, ←/→ change the amount.

signal buy_requested(teil: String, count: int)
## Selling one stored piece of [param teil] back (70 %).
signal sell_requested(teil: String)
signal closed

const TOOL := &"moebel"
const TOAST_TIME := 2.6
const HINT := "Karte wählen · Suche und Art-Chips filtern · Enter: kaufen · ←/→: Menge · Esc: schließen"

var cash := 0
var count := 1
var chosen: Dictionary = {}
var context := BuildContextBar.new()
var props: BuildPropsPanel
var stage := FurnitureStage.new()
var _items: Array = []
var _max := 1
var _cash_l: Label
var _status: Label
var _keys := KeyLine.new()
var _toast_ttl := 0.0


## Opens with the shop way offers ([method HomeRules.offers]) and the own storage.
func open(offers: Dictionary, money: int, storage: Array) -> void:
	_max = maxi(1, int(offers.get("max_menge", 1)))
	HomeEditorItems.set_storage(storage)
	_items = FurnitureShopItems.cards(offers.get("angebote", []))
	cash = money
	if is_inside_tree():
		_show()


## New cash or storage after a purchase.
func refresh(money: int, storage: Array) -> void:
	cash = money
	HomeEditorItems.set_storage(storage)
	_items = FurnitureShopItems.cards(
		_items.map(func(it: Dictionary) -> Dictionary: return it["offer"])
	)
	if is_inside_tree():
		context.reload_all()
		_show_piece()


func toast(text: String, good: bool) -> void:
	_keys.visible = false
	_status.visible = true
	_status.text = text
	_status.add_theme_color_override(
		"font_color", NeonPalette.NEON_GREEN if good else NeonPalette.NEON_ORANGE
	)
	_toast_ttl = TOAST_TIME


func _ready() -> void:
	name = "Moebelhaus"
	theme = UiTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_top_bar()
	context.item_source = func(_t: StringName) -> Array: return _items
	context.card_maker = HomeEditorFrame.card
	context.card_size = HomeEditorFrame.CARD
	context.max_chips = 7
	context.pinned_kinds = [HomeEditorItems.OWNED, FurnitureShopItems.RARE]
	context.item_chosen.connect(func(_t: StringName, key: String) -> void: _choose(key))
	BuildDockFrame.context(self, context)
	props = BuildDockFrame.properties(self)
	props.visible = false
	add_child(stage)
	stage.visible = false
	stage.buy_pressed.connect(_buy)
	context.resized.connect(_place_stage)
	var bar := BuildDockFrame.status_bar(self, Callable())
	_status = bar["hint"] as Label
	_status.get_parent().add_child(_keys)
	_status.get_parent().move_child(_keys, 0)
	_keys.show_text(HINT)
	(bar["hints"] as HintBar).visible = false
	context.set_max_width(size.x - 4.0 * BuildDockLayout.MARGIN)
	_place_stage()
	_show()


func _place_stage() -> void:
	stage.place(BuildDockLayout.BOTTOM + context.size.y + BuildDockLayout.GAP)


func _top_bar() -> void:
	var p := BuildDockLayout.panel(self, false)
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	p.offset_left = BuildDockLayout.MARGIN
	p.offset_right = -BuildDockLayout.MARGIN
	p.offset_top = BuildDockLayout.MARGIN
	p.offset_bottom = BuildDockLayout.MARGIN + BuildDockLayout.TOP_H
	BuildDockLayout.slim(p, 2.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	p.add_child(row)
	BuildDockLayout.icon(row, &"sofa", 11.0, NeonMenuStyle.heading_color)
	BuildDockLayout.label(row, "MÖBELHAUS", NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)
	var sub := "Lieferung ins Möbellager"
	BuildDockLayout.label(row, sub, NeonMenuStyle.SIZE_SMALL, NeonPalette.UI_TEXT_DIM)
	BuildDockLayout.spacer(row)
	BuildDockLayout.icon(row, &"coins", 9.0, NeonPalette.NEON_YELLOW)
	_cash_l = BuildDockLayout.label(row, "", NeonMenuStyle.SIZE_ROW, NeonPalette.MOON, true)
	_cash_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	BuildDockLayout.vline(row)
	var done := BuildDockLayout.pill(&"close", "Schließen", true, closed.emit)
	done.tooltip_text = "Möbelhaus verlassen (Esc)"
	row.add_child(done)


func _show() -> void:
	_cash_l.text = UiFormat.money(cash)
	context.show_tool(TOOL, true, true)


func _choose(key: String) -> void:
	for it: Dictionary in _items:
		if str(it["key"]) == key:
			chosen = it["offer"]
	count = 1
	context.mark(key)
	_show_piece()


func _show_piece() -> void:
	_cash_l.text = UiFormat.money(cash)
	if chosen.is_empty():
		props.visible = false
		stage.visible = false
		return
	var teil := str(chosen["teil"])
	var stock := int(HomeEditorItems.stock.get(teil, 0))
	stage.show_offer(chosen, stock, int(chosen["preis"]) * count <= cash)
	var rows := FurnitureShopItems.rows(chosen, count, cash, stock)
	var acts: Array = [
		["Kaufen (Enter)", _buy],
		["Mehr (→)", func() -> void: _amount(1)],
		["Weniger (←)", func() -> void: _amount(-1)],
	]
	if stock > 0:
		acts.append(["1 aus dem Lager verkaufen", func() -> void: sell_requested.emit(teil)])
	props.open(str(chosen["name"]), rows, acts)


func _amount(step: int) -> void:
	count = clampi(count + step, 1, _max)
	_show_piece()


func _buy() -> void:
	if chosen.is_empty():
		return
	if int(chosen["preis"]) * count > cash:
		toast("Dafür reicht dein Bargeld nicht", false)
		return
	buy_requested.emit(str(chosen["teil"]), count)


func _process(delta: float) -> void:
	if _toast_ttl > 0.0:
		_toast_ttl -= delta
		if _toast_ttl <= 0.0:
			_status.visible = false
			_keys.visible = true


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_ESCAPE:
			closed.emit()
		KEY_ENTER, KEY_KP_ENTER:
			_buy()
		KEY_RIGHT:
			_amount(1)
		KEY_LEFT:
			_amount(-1)
		_:
			return
	get_viewport().set_input_as_handled()
