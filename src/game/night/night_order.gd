class_name NightOrder
extends Node
## Ordering at the counter of a pub or club without a shop window: whoever stands or sits
## there sees the bar card ([BarCard]); a number key orders, F / pad X takes the marked
## entry again, the pad's D-pad marks (left, right) and orders (up). What is ordered is
## eaten or drunk at once ([NightUse]); the server books it ([ShopDesk]).

## No answer for so long (s): the next order goes out anyway.
const PATIENCE := 2.0

var spot: ShopSpot
var use: NightUse
var card := BarCard.new()
var prompt: ActionPrompt
var _site_id := ""
var _asked := ""
var _asked_at := 0.0


func _init() -> void:
	prompt = ActionPrompt.use_key("KartenHinweis", _verb)


func _physics_process(_delta: float) -> void:
	var site := spot.counter()
	var id := str(site.get("id", ""))
	if id == _site_id:
		return
	_site_id = id
	_asked = ""
	card.fill([] if id.is_empty() else spot.priced(str(site["art"])).get("sortiment", []))


func _verb() -> String:
	if _site_id.is_empty() or use.wants_key() or card.marked().is_empty():
		return ""
	return "%s bestellen" % card.marked()["name"]


func _input(event: InputEvent) -> void:
	var pad := event as InputEventJoypadButton
	if _site_id.is_empty() or pad == null or not pad.pressed:
		return
	match pad.button_index:
		JOY_BUTTON_DPAD_LEFT:
			card.mark(card.chosen - 1)
		JOY_BUTTON_DPAD_RIGHT:
			card.mark(card.chosen + 1)
		JOY_BUTTON_DPAD_UP:
			order(card.chosen)
		_:
			return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _site_id.is_empty():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		var i := key.physical_keycode - KEY_1
		if i >= 0 and i < card.goods.size():
			get_viewport().set_input_as_handled()
			order(i)
			return
	if event.is_action_pressed("interact") and not use.wants_key():
		get_viewport().set_input_as_handled()
		order(card.chosen)


## Orders entry [param i] of the card.
func order(i: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if i < 0 or i >= card.goods.size() or not _asked.is_empty() and now < _asked_at + PATIENCE:
		return
	card.mark(i)
	var ware := str(card.goods[i]["id"])
	var shop := _site_id
	_asked = ware
	_asked_at = now
	spot.client.request(
		func(id: int, me: String) -> Dictionary: return ShopMessage.buy(id, me, shop, ware, 1)
	)


## The server's `nacht_stand`: the own order is served.
func take(msg: Dictionary) -> void:
	if _asked.is_empty() or str(msg.get("typ", "")) != NightMessage.NACHT_STAND:
		return
	if str(msg["trinkt"]) != spot.client.state.player_id:
		return
	_asked = ""
	card.served()
	spot.sounds.play(ShopSounds.TILL)


func refuse(code: String, text: String) -> void:
	if code == ShopDesk.ERR_SHOP and not _asked.is_empty():
		_asked = ""
		card.say(text)
