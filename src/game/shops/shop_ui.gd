class_name ShopUi
extends Control
## Diegetic Nivo-Glass hologram shop beside the player character: illustrated product tiles,
## stock/stack badges, standing gates, instant 1× buy AND a multi-item shopping cart ("Warenkorb").
## Full mouse, keyboard and gamepad support; pet supplies also offer [signal adoption_requested].

signal buy_requested(ware: String, count: int)
signal cart_buy_requested(entries: Array)
signal closed
signal adoption_requested

const PET_SHOP := "tierbedarf"
const TOAST_SECONDS := 2.2

var kind: Dictionary = {}
var cash: int = 0
var life: Dictionary = {}
## Accessories the own figure wears; choosing an owned one again takes it off.
var worn: Array = []
var chosen: int = 0
var count: int = 1
## Shopping cart: ware_id -> quantity.
var cart: Dictionary = {}
var _view: Dictionary = {}
var _toast_until: float = 0.0


func open(shop_kind: Dictionary, money: int, p_life: Dictionary) -> void:
	kind = shop_kind
	cash = money
	life = p_life
	chosen = 0
	count = 1
	cart.clear()
	_render()


func refresh(money: int, p_life: Dictionary) -> void:
	cash = money
	life = p_life
	count = mini(count, maxi(1, int(ware().get("max", 1))))
	_prune_cart()
	_render()


func toast(text: String, good: bool) -> void:
	_toast_until = Time.get_ticks_msec() / 1000.0 + TOAST_SECONDS
	ShopUiView.hint(_view, text, NeonPalette.NEON_GREEN if good else NeonPalette.NEON_ORANGE)
	if is_inside_tree():
		get_tree().create_timer(TOAST_SECONDS).timeout.connect(_render)


func goods() -> Array:
	return kind.get("sortiment", [])


func ware() -> Dictionary:
	var list := goods()
	return list[chosen] if chosen < list.size() else {}


func ware_by_id(id: String) -> Dictionary:
	for w: Variant in goods():
		if w is Dictionary and str((w as Dictionary).get("id", "")) == id:
			return w as Dictionary
	return {}


func owns(w: Dictionary) -> bool:
	return (life.get("sammlung", []) as Array).has(w.get("id", ""))


## Whether the figure wears the accessory [param w].
func wears(w: Dictionary) -> bool:
	var part: Array = w.get("teil", [])
	return part.size() == 2 and part[0] == "accessoire" and worn.has(part[1])


## Note after the server accepted [param w]; [param had] = it was owned before.
func done_text(w: Dictionary, amount: int, had: bool) -> String:
	var label := str(w.get("name", ""))
	if had and str(w.get("art", "")) == "kleidung":
		return "%s: %s" % ["Abgelegt" if part_off(w) else "Angezogen", label]
	return "Gekauft: %s%s" % ["" if amount == 1 else "%d × " % amount, label]


## Whether [param w] is an accessory the figure does not wear.
func part_off(w: Dictionary) -> bool:
	return str((w.get("teil", [""]) as Array)[0]) == "accessoire" and not wears(w)


func _standing() -> int:
	var ruf: Variant = life.get("ruf", {})
	return int((ruf as Dictionary).get("ansehen", 0)) if ruf is Dictionary else 0


func locked(w: Dictionary) -> bool:
	return int(w.get("ansehen", 0)) > _standing()


func price_of(w: Dictionary, n: int) -> int:
	if str(w.get("art", "")) == "kleidung" and owns(w):
		return 0
	return int(w.get("preis", 0)) * n


func pick(i: int) -> void:
	chosen = clampi(i, 0, maxi(0, goods().size() - 1))
	count = 1
	_render()


func step_count(d: int) -> void:
	var w := ware()
	if w.is_empty() or locked(w):
		return
	count = clampi(count + d, 1, maxi(1, int(w.get("max", 1))))
	if not cart.is_empty():
		add_to_cart(str(w["id"]), d)
		return
	_render()


func add_to_cart(id: String, delta: int) -> void:
	var w := ware_by_id(id)
	if w.is_empty() or locked(w):
		return
	var next := clampi(int(cart.get(id, 0)) + delta, 0, maxi(1, int(w.get("max", 1))))
	if next <= 0:
		cart.erase(id)
	else:
		cart[id] = next
	_render()


func clear_cart() -> void:
	cart.clear()
	_render()


func buy_single(id: String) -> void:
	var w := ware_by_id(id)
	if w.is_empty() or locked(w):
		return
	buy_requested.emit(id, 1)


func buy() -> void:
	if not cart.is_empty():
		var entries: Array = []
		for id: String in cart:
			var qty := int(cart[id])
			if qty > 0:
				entries.append({"ware": id, "menge": qty})
		if entries.is_empty():
			return
		cart.clear()
		_render()
		cart_buy_requested.emit(entries)
	elif not ware().is_empty() and not locked(ware()):
		buy_requested.emit(str(ware()["id"]), count)


func is_pet_shop() -> bool:
	return str(kind.get("id", "")) == PET_SHOP


func _prune_cart() -> void:
	for id: String in cart.keys():
		var w := ware_by_id(id)
		if w.is_empty() or locked(w) or (str(w.get("art", "")) == "kleidung" and owns(w)):
			cart.erase(id)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.build()
	_view = ShopUiView.build(self)
	_render()


func _render() -> void:
	if _view.is_empty() or kind.is_empty():
		return
	ShopUiView.show(self, _view)
	if Time.get_ticks_msec() / 1000.0 >= _toast_until:
		ShopUiView.hint(_view, "", Color())


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var k := event as InputEventKey
	var key_t := k != null and k.pressed and not k.echo and k.physical_keycode == KEY_T
	var pad := event as InputEventJoypadButton
	var pad_y := pad != null and pad.pressed and pad.button_index == JOY_BUTTON_Y
	var handled := true
	if event.is_action_pressed("ui_up"):
		pick(chosen - 1)
	elif event.is_action_pressed("ui_down"):
		pick(chosen + 1)
	elif event.is_action_pressed("ui_left"):
		step_count(-1)
	elif event.is_action_pressed("ui_right"):
		step_count(1)
	elif event.is_action_pressed("ui_accept"):
		buy()
	elif event.is_action_pressed("ui_cancel"):
		closed.emit()
	elif (key_t or pad_y) and is_pet_shop():
		adoption_requested.emit()
	else:
		handled = event is InputEventKey or event is InputEventJoypadButton
	if handled:
		get_viewport().set_input_as_handled()
