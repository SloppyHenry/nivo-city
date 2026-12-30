class_name ShopOrder
extends Node
## Ordering where one cannot walk through the shop: at the counter of a pub, club or noodle
## bar, at a vending machine, at the hairdresser and at the few shops in houses without a
## sales room. Whoever stands there sees the card ([BarCard]); a number key orders, F / pad X
## takes the marked entry, Q / E or the D-pad (left, right) mark another one, up orders. The
## hairdresser shows the marked cut on the own figure. The server books it ([ShopDesk]).

signal adoption_requested

## No answer for so long (s): the next order goes out anyway.
const PATIENCE := 2.0
const HAIR := "friseur"
const VERBS: Dictionary = {
	"automat": "%s ziehen",
	"friseur": "%s schneiden lassen",
	"ramen": "%s bestellen",
	"bar": "%s bestellen",
	"club": "%s bestellen"
}
const DONE_TEXT := "Gekauft: %s"

var spot: ShopSpot
## Seats and dance floor of the pubs; null in a city without any.
var use: NightUse
var card := BarCard.new()
var prompt: ActionPrompt
var _site_id := ""
var _kind := ""
var _asked := ""
var _asked_at := 0.0


func _init() -> void:
	prompt = ActionPrompt.use_key("KartenHinweis", _verb)


func _physics_process(_delta: float) -> void:
	var site := spot.counter()
	var id := str(site.get("id", ""))
	if id == _site_id:
		return
	_show_cut(false)
	_site_id = id
	_kind = str(site.get("art", ""))
	_asked = ""
	card.fill([] if id.is_empty() else spot.priced(_kind).get("sortiment", []))
	_show_cut(true)


func _verb() -> String:
	if _site_id.is_empty() or _seat_first() or card.marked().is_empty():
		return ""
	return str(VERBS.get(_kind, "%s kaufen")) % card.marked()["name"]


func _seat_first() -> bool:
	return use != null and use.wants_key()


func _input(event: InputEvent) -> void:
	if _site_id.is_empty() or MouseCapture.blocked(get_tree()):
		return
	var pad := event as InputEventJoypadButton
	var step := 0
	if event.is_action_pressed("ui_tab_previous"):
		step = -1
	elif event.is_action_pressed("ui_tab_next"):
		step = 1
	elif pad == null or not pad.pressed:
		return
	elif pad.button_index == JOY_BUTTON_DPAD_LEFT:
		step = -1
	elif pad.button_index == JOY_BUTTON_DPAD_RIGHT:
		step = 1
	elif pad.button_index == JOY_BUTTON_DPAD_UP:
		order(card.chosen)
	elif pad.button_index == JOY_BUTTON_Y and _kind == StoreUse.PET_SHOP:
		adoption_requested.emit()
	else:
		return
	if step != 0:
		card.mark(card.chosen + step)
		_show_cut(true)
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _site_id.is_empty():
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		var i := key.physical_keycode - KEY_1
		if i >= 0 and i < card.on_page():
			get_viewport().set_input_as_handled()
			order(card.page_start() + i)
			return
	if event.is_action_pressed("interact") and not _seat_first():
		get_viewport().set_input_as_handled()
		order(card.chosen)


## Orders entry [param i] of the card.
func order(i: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if i < 0 or i >= card.goods.size() or not _asked.is_empty() and now < _asked_at + PATIENCE:
		return
	card.mark(i)
	_show_cut(true)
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
	if str(msg["trinkt"]) == spot.client.state.player_id:
		_served()


## A purchase without a drink comes back as the new state.
func show_state(_state: ClientState) -> void:
	if not _asked.is_empty() and not _kind in NightDesk.COUNTERS:
		card.say(DONE_TEXT % card.marked().get("name", ""))
		_served()


func _served() -> void:
	_asked = ""
	card.served()
	spot.sounds.play(ShopSounds.CLUNK if _kind == ShopRules.VENDING else ShopSounds.TILL)


func refuse(code: String, text: String) -> void:
	if code == ShopDesk.ERR_SHOP and not _asked.is_empty():
		_asked = ""
		card.say(text)


## At the hairdresser the own figure wears the marked cut until the player walks away.
func _show_cut(on: bool) -> void:
	var av := spot.modes.avatar if spot.modes != null else null
	if _kind != HAIR or av == null or av.body == null:
		return
	var own := spot.client.state.avatar
	var ids := PackedStringArray([str(card.marked().get("id", ""))])
	var look := StoreRules.try_on(HAIR, own, ids) if on and not card.marked().is_empty() else {}
	av.body.apply(AvatarProfile.config(look if not look.is_empty() else own))
