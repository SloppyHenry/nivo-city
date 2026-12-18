class_name ShopUi
extends Control
## The buying menu of a shop or vending machine: cash, the goods with prices, the amount and
## "Kaufen". Mouse, keyboard (↑↓ ware, ←→ amount, Enter buy, Esc close) and gamepad
## (D-pad, A buy, B close). Buying goes up as [signal buy_requested]; the shop at the pet
## supplies also offers [signal adoption_requested] (Y / T), an empty dock for adopting pets.

signal buy_requested(ware: String, count: int)
signal closed
signal adoption_requested

## Kind of shop that shows the adoption dock.
const PET_SHOP := "tierbedarf"
const TOAST_SECONDS := 2.2

var kind: Dictionary = {}
var cash: int = 0
var life: Dictionary = {}
var chosen: int = 0
var count: int = 1
var _view: Dictionary = {}
var _toast_until: float = 0.0


## Opens for the shop kind [param shop_kind] ([ShopRules.catalog]).
func open(shop_kind: Dictionary, money: int, p_life: Dictionary) -> void:
	kind = shop_kind
	cash = money
	life = p_life
	chosen = 0
	count = 1
	_render()


## New cash and life section after a purchase or a refusal.
func refresh(money: int, p_life: Dictionary) -> void:
	cash = money
	life = p_life
	count = mini(count, maxi(1, int(ware().get("max", 1))))
	_render()


## Shows [param text] in the hint line for a moment ([param good]: green, else orange).
func toast(text: String, good: bool) -> void:
	_toast_until = Time.get_ticks_msec() / 1000.0 + TOAST_SECONDS
	ShopUiView.hint(_view, text, NeonPalette.NEON_GREEN if good else NeonPalette.NEON_ORANGE)
	get_tree().create_timer(TOAST_SECONDS).timeout.connect(_render)


func goods() -> Array:
	return kind.get("sortiment", [])


func ware() -> Dictionary:
	var list := goods()
	return list[chosen] if chosen < list.size() else {}


## Whether the player owns [param w] (clothes and records).
func owns(w: Dictionary) -> bool:
	return (life.get("sammlung", []) as Array).has(w.get("id", ""))


## Price for the current amount; owned clothes are put on for free.
func price_of(w: Dictionary, n: int) -> int:
	if str(w.get("art", "")) == "kleidung" and owns(w):
		return 0
	return int(w.get("preis", 0)) * n


func pick(i: int) -> void:
	chosen = clampi(i, 0, maxi(0, goods().size() - 1))
	count = 1
	_render()


func step_count(d: int) -> void:
	count = clampi(count + d, 1, maxi(1, int(ware().get("max", 1))))
	_render()


func buy() -> void:
	if not ware().is_empty():
		buy_requested.emit(str(ware()["id"]), count)


func is_pet_shop() -> bool:
	return str(kind.get("id", "")) == PET_SHOP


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
		ShopUiView.hint(_view, ShopUiView.HELP_PET if is_pet_shop() else ShopUiView.HELP, Color())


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
