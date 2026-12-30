class_name ShopDesk
extends RefCounted
## Server counter for the shops and vending machines: the player must stand at the shop
## ([ShopMap]), Rust checks the purchase ([ShopRules]), the price is booked from the cash,
## items and owned goods go into `leben`, clothes and haircuts into the profile.

const ERR_SHOP := "laden"
## The player may stand this far from the counter spot (m); the client offers it at 2.5 m,
## the rest covers positions that arrive late.
const REACH_M := 8.0
## Longest shop or ware id accepted from a client.
const MAX_ID := 64
const MAX_COUNT := 99
## The [ShopMap] hangs on the [ServerCore] as meta data ([method share]).
const META := &"shop_map"


static func handles(type: String) -> bool:
	return type in ShopMessage.REQUESTS


## Gives [param core] the shops of its city.
static func share(core: ServerCore, map: ShopMap) -> void:
	core.set_meta(META, map)


## The shops of [param core]; null without a city.
static func shops_of(core: ServerCore) -> ShopMap:
	return core.get_meta(META, null) as ShopMap


## [param life] (the owner's view of `leben`) with `laeden`: {an, preis_prozent}, so game
## and phone show the prices the server charges.
static func with_view(core: ServerCore, life: Dictionary) -> Dictionary:
	if not life.is_empty():
		life["laeden"] = ShopSettings.of(core)
	return life


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var shops := shops_of(core)
	if shops == null or not ShopRules.available():
		return _refused(msg, ShopRules.UNAVAILABLE_TEXT)
	var settings := ShopSettings.of(core)
	if str(msg["typ"]) == ShopMessage.LAEDEN_HOLEN:
		return [ShopMessage.listing(msg, listing(core, shops))]
	if not bool(settings["an"]):
		return _refused(msg, ShopSettings.CLOSED_TEXT)
	var shop_id := str(msg["laden"])
	var ware := str(msg["ware"])
	var count := int(msg["menge"])
	if maxi(shop_id.length(), ware.length()) > MAX_ID or count < 1 or count > MAX_COUNT:
		return _refused(msg, "Kauf unbrauchbar")
	var site := shops.site(shop_id)
	if site.is_empty():
		return _refused(msg, "Diesen Laden gibt es nicht")
	var counter := Vector2(float(site["x"]), float(site["z"]))
	if not player.has_position or player.position.distance_to(counter) > REACH_M:
		return _refused(msg, "Dafür musst du im Laden stehen")
	if not str(site["art"]) in ShopRules.COUNTER_KINDS and StoreDesk.walk_in(core, shop_id):
		return _refused(msg, "Nimm die Ware selbst und geh damit zur Kasse")
	if str(site["art"]) == ShopRules.FURNITURE:
		return _furniture(core, msg, player, site)
	var ctx := {
		"bar": player.wallet.cash,
		"stunde": core.clock.hours(),
		"prozent": int(settings["preis_prozent"]),
		"avatar": AvatarProfile.config(player.avatar).to_dict(),
		"jetzt": int(core.wall_clock.call()),
	}
	var result := ShopRules.buy(player.leben, str(site["art"]), ware, count, ctx)
	if result.is_empty():
		return _refused(msg, ShopRules.UNAVAILABLE_TEXT)
	if not str(result["fehler"]).is_empty():
		return _refused(msg, str(result["fehler"]))
	return take(core, msg, player, result)


## Books the price and stores what was bought.
static func take(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, result: Dictionary
) -> Array[Dictionary]:
	var look := {}
	if result["avatar"] is Dictionary:
		look = AvatarCheck.clean(result["avatar"])
		if look.is_empty():
			return _refused(msg, "Das passt nicht zu deiner Figur")
	var cost := int(result["kosten"])
	var why := "laden:%s" % str(msg["laden"]).get_slice("@", 0)
	if cost > 0 and not player.wallet.book(-cost, why, core.clock.seconds):
		return _refused(msg, "Dafür reicht dein Bargeld nicht")
	var out: Array[Dictionary] = []
	if cost > 0:
		var paid := GameMessage.money_changed(player.id, player.wallet.to_dict(), -cost, why)
		paid["anfrage_id"] = int(msg["anfrage_id"])
		out.append(paid)
	player.leben = result["leben"]
	core.dirty = true
	out.append(LifeMessage.changed(player.id, LifeDesk.view(core, player)))
	if not look.is_empty() and look != player.avatar:
		player.avatar = look
		core.profiles.changed(player, core.online())
	out.append(GameMessage.state(player.id, core.state_of(player.id)))
	if str(msg["laden"]).get_slice("@", 0) in NightDesk.COUNTERS:
		out.append_array(NightDesk.drinks(core, player, str(msg["ware"])))
	return out


## The furniture store: delivered into the player's furniture storage at catalog price
## ([HomeDesk.book], action `kaufen` on the way `geschaeft`).
static func _furniture(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, site: Dictionary
) -> Array[Dictionary]:
	var places := ShopRules.phone_places([site], core.clock.hours())
	if places.is_empty() or not bool((places[0] as Dictionary).get("offen", false)):
		return _refused(msg, "Das Möbelhaus hat gerade geschlossen")
	var action := {
		"art": "kaufen", "teil": str(msg["ware"]), "menge": int(msg["menge"]), "weg": "geschaeft"
	}
	var out := HomeDesk.book(core, msg, player, action, "laden:" + ShopRules.FURNITURE)
	for i: int in out.size():
		if str(out[i]["typ"]) == GameMessage.FEHLER:
			out[i] = GameMessage.error(ERR_SHOP, str(out[i]["text"]), msg)
	return out


## {an, preis_prozent, orte (with `offen` now), arten (goods at the server's prices)}.
static func listing(core: ServerCore, shops: ShopMap) -> Dictionary:
	var out := ShopSettings.of(core)
	out["orte"] = ShopRules.phone_places(shops.sites, core.clock.hours())
	out["arten"] = ShopRules.catalog(int(out["preis_prozent"]))
	return out


static func _refused(msg: Dictionary, text: String) -> Array[Dictionary]:
	return [GameMessage.error(ERR_SHOP, text, msg)]
