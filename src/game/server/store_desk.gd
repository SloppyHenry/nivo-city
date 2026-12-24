class_name StoreDesk
extends RefCounted
## Server counter of the shops one walks through: taking goods from the shelf, the till, the
## fitting room, the alarm at the door. Rust keeps stock and baskets ([StoreRules]); here the
## player's position, the money and who has to be told. Nothing of a basket is saved.

## The live shops hang on the [ServerCore] as meta data.
const META := &"stores"
## Players this close to a shop (m) learn what changes there.
const SEEN_M := 60.0
const TICK_S := 0.25
const MAX_ID := 64
const PAY := "bezahlen"
const TRY := "anziehen"


static func handles(type: String) -> bool:
	return type in StoreMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var shop := str(msg["laden"])
	var action := str(msg["aktion"])
	var ware := str(msg["ware"])
	if not action in StoreMessage.ACTIONS or maxi(shop.length(), ware.length()) > MAX_ID:
		return _refused(msg, "Das geht hier nicht")
	if not walk_in(core, shop):
		return _refused(msg, "Diesen Laden gibt es nicht")
	var stores := _stores(core)
	if action == "ansehen":
		return [_state(stores, player.id, shop)]
	if not bool(ShopSettings.of(core)["an"]):
		return _refused(msg, ShopSettings.CLOSED_TEXT)
	if not player.has_position:
		return _refused(msg, "Dafür musst du im Laden stehen")
	var who := JSON.stringify(_customer(core, player, shop))
	var raw: Variant = JSON.parse_string(
		str(stores.call(&"act", shop, action, int(msg["ziel"]), ware, who))
	)
	var result: Dictionary = raw if raw is Dictionary else {"fehler": ShopRules.UNAVAILABLE_TEXT}
	if not str(result["fehler"]).is_empty():
		return _refused(msg, str(result["fehler"]))
	if action == PAY:
		return _pay(core, msg, player, result)
	if action == TRY:
		return ShopDesk.take(core, msg, player, result)
	return _news(core, stores)


## Lets time pass in all shops: refills, customers walking out, baskets of the disconnected.
static func tick(core: ServerCore, delta: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not core.has_meta(META):
		return out
	var wait := float(core.get_meta(&"stores_wait", 0.0)) - delta
	core.set_meta(&"stores_wait", wait if wait > 0.0 else TICK_S)
	if wait > 0.0:
		return out
	var stores := _stores(core)
	for shop: String in stores.call(&"shops") as PackedStringArray:
		for id: String in stores.call(&"customers", shop) as PackedStringArray:
			var p := core.record(id)
			if p == null or not p.connected:
				stores.call(&"gone", id)
				continue
			var at := _local(core, shop, p)
			if bool(stores.call(&"moved", shop, id, at.x, at.z)):
				out.append_array(_tell(core, shop, id, StoreMessage.ALARM))
	out.append_array(_news(core, stores))
	return out


## Whether [param shop] is one to walk through (its live state is opened then).
static func walk_in(core: ServerCore, shop: String) -> bool:
	var shops := ShopDesk.shops_of(core)
	var stores := _stores(core)
	if shops == null or stores == null:
		return false
	var site := shops.site(shop)
	var model := shops.model_of(shop)
	return not site.is_empty() and bool(stores.call(&"open", shop, model, str(site["art"])))


static func _pay(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, bill: Dictionary
) -> Array[Dictionary]:
	var shop := str(msg["laden"])
	var total := int(bill["kosten"])
	var out := ShopDesk.take(core, msg, player, bill)
	if str(out[-1]["typ"]) == GameMessage.FEHLER:
		return out
	for d: Dictionary in bill["lieferung"]:
		var action := {
			"art": "kaufen", "teil": d["teil"], "menge": int(d["menge"]), "weg": str(d["weg"])
		}
		var sent := HomeDesk.book(core, msg, player, action, "laden:lieferung")
		if str(sent[0]["typ"]) == GameMessage.FEHLER:
			# Not delivered, not paid: the piece stays in the shop.
			out.append(GameMessage.error(ShopDesk.ERR_SHOP, str(sent[0]["text"]), msg))
			continue
		total += int(d["preis"])
		out.append_array(sent)
	var stores := _stores(core)
	stores.call(&"paid", shop, player.id, float(core.wall_clock.call()))
	out.append_array(_tell(core, shop, player.id, StoreMessage.PAID, total))
	out.append_array(_news(core, stores))
	return out


## All the rules have to know about [param player] (`Wer` in Rust).
static func _customer(core: ServerCore, player: PlayerRecord, shop: String) -> Dictionary:
	var at := _local(core, shop, player)
	var now := int(core.wall_clock.call())
	return {
		"id": player.id,
		"x": at.x,
		"z": at.z,
		"leben": player.leben,
		"avatar": AvatarProfile.config(player.avatar).to_dict(),
		"bar": player.wallet.cash,
		"stunde": core.clock.hours(),
		"prozent": int(ShopSettings.of(core)["preis_prozent"]),
		"zeit": now,
		"jetzt": now,
	}


## Position of [param player] in the frame of the house of [param shop].
static func _local(core: ServerCore, shop: String, player: PlayerRecord) -> Vector3:
	var frame := ShopDesk.shops_of(core).frame_of(shop)
	var at := Vector3(player.position.x, frame.origin.y, player.position.y)
	return frame.affine_inverse() * at


static func _stores(core: ServerCore) -> Object:
	if not core.has_meta(META):
		core.set_meta(META, StoreRules.create())
	return core.get_meta(META)


## The state of every shop that changed, to everybody near it.
static func _news(core: ServerCore, stores: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for shop: String in stores.call(&"tick", float(core.wall_clock.call())) as PackedStringArray:
		for p: PlayerRecord in _near(core, shop):
			out.append(_state(stores, p.id, shop))
	return out


static func _state(stores: Object, player_id: String, shop: String) -> Dictionary:
	var view: Variant = JSON.parse_string(str(stores.call(&"view", shop)))
	return StoreMessage.state(player_id, shop, view if view is Dictionary else {})


static func _tell(
	core: ServerCore, shop: String, who: String, what: String, total := 0
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: PlayerRecord in _near(core, shop):
		out.append(StoreMessage.event(p.id, shop, who, what, total))
	return out


static func _near(core: ServerCore, shop: String) -> Array[PlayerRecord]:
	var site := ShopDesk.shops_of(core).site(shop)
	var here := Vector2(float(site["x"]), float(site["z"]))
	var out: Array[PlayerRecord] = []
	for p: PlayerRecord in core.online():
		if p.has_position and p.position.distance_to(here) <= SEEN_M:
			out.append(p)
	return out


static func _refused(msg: Dictionary, text: String) -> Array[Dictionary]:
	return [GameMessage.error(ShopDesk.ERR_SHOP, text, msg)]
