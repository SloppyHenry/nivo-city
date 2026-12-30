class_name StoreUse
extends Node
## Shopping by hand: look at goods ([StoreAim]), F / pad X / left mouse button takes them, R /
## pad B / right mouse button puts them back, the same key at basket stack, till and fitting
## room. What happens is the server's decision ([StoreDesk]); [StoreView] shows it.

signal adoption_requested

## Kinds of shop with a second thing to do at the till.
const PET_SHOP := "tierbedarf"
const DEMO := "elektro"
## Turning the view (rad) or walking (m) this far ends a choice made with the D-pad.
const HOLD_TURN := 0.12
const HOLD_WALK := 0.35
const ALARM_TEXT := "Alarm! Unbezahlte Ware liegt wieder im Regal"

var rooms: StoreRooms
var client: GameClient
var modes: PlayerModeSwitch
var others: RemotePlayers
var sounds: ShopSounds
var tag := StoreTag.new()
var cabin := StoreCabin.new()
var demo := StoreDemo.new()
var prompts: Array[ActionPrompt] = []
var shop: StoreView
var target: Dictionary = {}
var _held := -1
var _held_dir := Vector3.ZERO
var _held_at := Vector3.ZERO
var _sold := StoreSale.new()


func _init() -> void:
	prompts = [
		ActionPrompt.use_key("LadenNehmen", func() -> String: return _text(0)),
		_prompt("LadenZurueck", "R", "B", 1),
		_prompt("LadenExtra", "E", "Y", 2),
	]
	add_to_group(EscapeChain.GROUP)
	add_child(demo)


func _prompt(title: String, key: String, pad: String, which: int) -> ActionPrompt:
	var p := ActionPrompt.use_key(title, func() -> String: return _text(which))
	p.keys = key
	p.pad_key = pad
	p.action = &"ui_text_submit"
	return p


func _physics_process(_delta: float) -> void:
	for v: StoreView in rooms.refresh():
		_ask("ansehen", -1, "", v.shop_id)
	var av := avatar()
	var here := rooms.around(av.global_position) if av != null else null
	if here != shop:
		_enter(here)
	if av != null:
		av.camera.shoulder = shop != null
	target = {}
	if shop != null and not cabin.active() and not MouseCapture.blocked(get_tree()):
		_aim(av)
	_show(av)


func _enter(here: StoreView) -> void:
	if here != null:
		here.price(rooms.kind_of.call(str(here.kind["id"])))
		sounds.play(ShopSounds.BELL)
	cabin.leave()
	demo.stop()
	shop = here
	_held = -1


func _aim(av: AvatarController) -> void:
	var dir := av.camera.view_direction()
	if _held >= 0:
		var moved := av.global_position.distance_to(_held_at) > HOLD_WALK
		if not moved and dir.angle_to(_held_dir) < HOLD_TURN:
			var at := shop.to_global(StoreAim.point_of(shop, _held))
			target = {"art": StoreAim.SHELF, "i": _held, "at": at}
			return
		_held = -1
	var loaded := not shop.load_of(me()).is_empty()
	target = StoreAim.pick(shop, av.global_position, av.camera.global_position, dir, loaded)


## What the texts on the HUD say now.
func _show(av: AvatarController) -> void:
	if shop == null:
		tag.show_tag("", "", "")
		tag.show_basket("")
		return
	tag.show_basket(StoreTexts.basket(shop, me()))
	if cabin.active():
		tag.show_tag(cabin.label(), "", "Links/rechts: anderes Teil")
		tag.put_at(Vector2(0.62, 0.4), false)
		return
	var t := StoreTexts.tag(shop, target, me(), client.state.life)
	tag.show_tag(t[0], t[1], t[2])
	if not target.is_empty():
		var cam := av.camera
		if not cam.is_position_behind(target["at"]):
			var on_screen := cam.unproject_position(target["at"])
			tag.put_at(
				on_screen / cam.get_viewport().get_visible_rect().size,
				target["art"] == StoreAim.SHELF
			)


## Verb of the use key (0), of putting back (1) and of the extra key (2); "" = not possible.
func _text(which: int) -> String:
	if shop == null or MouseCapture.blocked(get_tree()):
		return ""
	if cabin.active():
		return "Fertig" if which == 0 else ""
	if which == 1:
		return StoreTexts.back_verb(shop, target, me())
	if which == 2:
		return "Tier adoptieren" if _is_pet_till() else "Ausprobieren" if _can_try() else ""
	var sale := _sold.offer(shop, target, client.state)
	if not sale.is_empty():
		return "%s aus dem Lager verkaufen" % sale["name"]
	return StoreTexts.verb(shop, target, me(), client.state.life)


func _input(event: InputEvent) -> void:
	if shop == null or MouseCapture.blocked(get_tree()):
		return
	var handled := false
	if cabin.active() and StoreKeys.step(event, true) != Vector2i.ZERO:
		cabin.show_look(cabin.chosen + StoreKeys.step(event, true).x)
		get_viewport().set_input_as_handled()
		return
	match StoreKeys.of(event):
		StoreKeys.Act.TAKE:
			handled = _use()
		StoreKeys.Act.BACK:
			handled = _back()
		StoreKeys.Act.EXTRA:
			handled = _extra()
		StoreKeys.Act.NEXT:
			handled = _hold(StoreAim.next(shop, target, avatar()))
		StoreKeys.Act.STEP:
			handled = _move_on(StoreKeys.step(event))
	if handled:
		get_viewport().set_input_as_handled()


func _use() -> bool:
	if cabin.active():
		_leave_cabin()
		return true
	var sale := _sold.offer(shop, target, client.state)
	if not sale.is_empty():
		_sold.sell(client, sale)
		sounds.play(ShopSounds.TILL)
		tag.say("%s verkauft" % sale["name"])
		return true
	var act := StoreTexts.action(shop, target, me(), client.state.life)
	if act.is_empty():
		return false
	if act == "kabine":
		var at := StoreCabin.stand_at(shop, int(target["i"]))
		cabin.enter(avatar(), at, client.state.avatar, shop, shop.load_of(me()))
	_ask(act, int(target["i"]))
	return true


func _back() -> bool:
	if cabin.active() or StoreTexts.back_verb(shop, target, me()).is_empty():
		return false
	if (shop.customers[me()] as Dictionary)["kasse"] >= 0:
		_ask("einpacken", -1)
	else:
		_ask("zurueck", -1, StoreTexts.back_ware(shop, target, me()))
	return true


func _extra() -> bool:
	if _is_pet_till():
		adoption_requested.emit()
		return true
	if not _can_try():
		return false
	var c := shop.compartment(int(target["i"]))
	demo.toggle(shop, c, shop.wares.get(str(c["ware"]), {}))
	sounds.play(ShopSounds.CLUNK)
	return true


func _move_on(step: Vector2i) -> bool:
	if step.x != 0 and not _sold.offer(shop, target, client.state).is_empty():
		_sold.chosen += step.x
		return true
	var av := avatar()
	if av == null or target.get("art", "") != StoreAim.SHELF:
		return false
	var right := av.camera.global_basis.x
	return _hold(StoreAim.beside(shop, int(target["i"]), step, av.global_position, right))


## Keeps compartment [param i] chosen until the player looks or walks elsewhere.
func _hold(i: int) -> bool:
	var av := avatar()
	if i < 0 or av == null:
		return false
	_held = i
	_held_dir = av.camera.view_direction()
	_held_at = av.global_position
	return true


func _is_pet_till() -> bool:
	return str(shop.kind["id"]) == PET_SHOP and target.get("art", "") == StoreAim.TILL


func _can_try() -> bool:
	return str(shop.kind.get("form", "")) == DEMO and target.get("art", "") == StoreAim.SHELF


func _leave_cabin() -> void:
	cabin.leave()
	var mine: Dictionary = shop.customers.get(me(), {}) if shop != null else {}
	if int(mine.get("kabine", -1)) >= 0:
		_ask("kabine", int(mine["kabine"]))


## Esc / pad B in the fitting room ([EscapeChain]).
func escape_close() -> bool:
	if not cabin.active():
		return false
	_leave_cabin()
	return true


func _ask(action: String, at: int, ware := "", shop_id := "") -> void:
	var id := shop_id if not shop_id.is_empty() else shop.shop_id
	client.request(
		func(request: int, player: String) -> Dictionary:
			return StoreMessage.act(request, player, id, action, at, ware)
	)


## The server's `laden_stand` and `laden_ereignis`.
func take(msg: Dictionary) -> void:
	var type := str(msg.get("typ", ""))
	if not type in StoreMessage.ANSWERS:
		return
	var v := rooms.view(str(msg["laden"]))
	if v == null:
		return
	if type == StoreMessage.LADEN_STAND:
		var before := v.customers.get(me(), {}) as Dictionary
		v.show_state(msg["stand"], figure)
		_sound_of(before, v.customers.get(me(), {}))
		return
	v.show_event(str(msg["wer"]), str(msg["was"]), figure)
	if str(msg["was"]) == StoreMessage.ALARM:
		sounds.alarm()
		if str(msg["wer"]) == me():
			tag.say(ALARM_TEXT)
	else:
		sounds.play(ShopSounds.TILL)
		if str(msg["wer"]) == me():
			tag.say("Bezahlt: %s. Danke!" % UiFormat.money(int(msg["summe"])))


func _sound_of(before: Dictionary, now: Dictionary) -> void:
	var a: Array = before.get("stuecke", [])
	var b: Array = now.get("stuecke", [])
	if a != b or str(before.get("korb", "")) != str(now.get("korb", "")):
		sounds.play(ShopSounds.CLUNK)


func refuse(code: String, text: String) -> void:
	if code != ShopDesk.ERR_SHOP or shop == null:
		return
	tag.say(text)
	if cabin.active() and text.contains("Kabine"):
		_leave_cabin()


func me() -> String:
	return client.state.player_id


func avatar() -> AvatarController:
	var av := modes.avatar if modes != null else null
	return av if is_instance_valid(av) and av.is_inside_tree() and av.visible else null


## The figure of player [param id]; null while it is not there.
func figure(id: String) -> Avatar:
	if id == me():
		return avatar().body if avatar() != null else null
	var f := others.figure(id) if others != null else null
	return f.body if f != null else null
