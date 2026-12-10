class_name MarketDesk
extends RefCounted
## The counter of the order market: asks [MarketRules], takes the escrow, books payouts and
## refunds into the wallets and tells everyone involved (note, money, board). Only
## [CompanionDesk] calls it; the market lives in [member ServerCore.market].

const ERR_MARKET := "markt"
const UNAVAILABLE_TEXT := "Auf diesem Server nicht verfügbar"
## Sender id and name of the market's notes.
const SENDER := "markt"
const SENDER_NAME := "Auftragsmarkt"
const ACTIONS := ["annehmen", "zurueckgeben", "melden", "bestaetigen", "ablehnen", "zurueckziehen"]
## Longest raw texts accepted before the rules clean them.
const MAX_RAW_TITLE := 200
const MAX_RAW_TEXT := 1200
const MAX_ORDER_ID := 20


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not MarketRules.available():
		return _refused(msg, UNAVAILABLE_TEXT)
	var out := settle(core)
	match str(msg["typ"]):
		MarketMessage.MARKT_HOLEN:
			out.append(board(core, player.id, msg))
		MarketMessage.AUFTRAG_EINSTELLEN:
			out.append_array(_post(core, msg, player))
		MarketMessage.AUFTRAG_AENDERN:
			out.append_array(_act(core, msg, player))
	return out


## Settles deadlines (expired orders, unconfirmed reports). Cheap on an empty market.
static func settle(core: ServerCore) -> Array[Dictionary]:
	if core.market.get("auftraege", []).is_empty() or not MarketRules.available():
		return []
	var result := MarketRules.settle(core.market, core.wall_clock.call())
	if result.is_empty() or (result["folgen"] as Array).is_empty():
		return []
	core.market = result["markt"]
	core.dirty = true
	core.urgent = true
	return _carry_out(core, result["folgen"])


## The orders [param who] sees, with the names of client and contractor.
static func board(core: ServerCore, who: String, msg: Dictionary = {}) -> Dictionary:
	var orders := MarketRules.view(core.market, who)
	for order: Variant in orders:
		var entry := order as Dictionary
		entry["von_name"] = _name(core, str(entry["von"]))
		if entry.has("nehmer"):
			entry["nehmer_name"] = _name(core, str(entry["nehmer"]))
	var out := MarketMessage.board(who, orders)
	if msg.has("anfrage_id"):
		out["anfrage_id"] = int(msg["anfrage_id"])
	return out


static func _post(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if str(msg["titel"]).length() > MAX_RAW_TITLE or str(msg["text"]).length() > MAX_RAW_TEXT:
		return _refused(msg, "Der Text ist zu lang")
	var now: int = core.wall_clock.call()
	var result := MarketRules.post(core.market, player.id, msg, player.wallet.cash, now)
	if result.is_empty() or not str(result["fehler"]).is_empty():
		return _refused(msg, str(result.get("fehler", UNAVAILABLE_TEXT)))
	var order: Dictionary = result["auftrag"]
	var pay := int(order["lohn"])
	var reason := "treuhand:%s" % order["id"]
	var fee := int(result.get("gebuehr", 0))
	if player.wallet.cash < pay + fee or not player.wallet.book(-pay, reason, core.clock.seconds):
		return _refused(msg, "Für Lohn und Gebühr reicht dein Bargeld nicht")
	var out: Array[Dictionary] = []
	out.append(GameMessage.money_changed(player.id, player.wallet.to_dict(), -pay, reason))
	var fee_reason := "marktgebuehr:%s" % order["id"]
	if fee > 0 and player.wallet.book(-fee, fee_reason, core.clock.seconds):
		out.append(GameMessage.money_changed(player.id, player.wallet.to_dict(), -fee, fee_reason))
	core.market = result["markt"]
	core.dirty = true
	core.urgent = true
	out.append(board(core, player.id, msg))
	return out


static func _act(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var order := str(msg["auftrag"])
	var action := str(msg["aktion"])
	if not action in ACTIONS or order.is_empty() or order.length() > MAX_ORDER_ID:
		return _refused(msg, "Anfrage unbrauchbar")
	var now: int = core.wall_clock.call()
	var result := MarketRules.act(core.market, order, action, player.id, now)
	if result.is_empty() or not str(result["fehler"]).is_empty():
		return _refused(msg, str(result.get("fehler", UNAVAILABLE_TEXT)))
	core.market = result["markt"]
	core.dirty = true
	core.urgent = true
	var out := _carry_out(core, result["folgen"])
	out.append(board(core, player.id, msg))
	return out


## Pays, raises standing and sends notes as the rules say; then a fresh board to each of them.
## A payout that fits neither cash nor account is lost (balances near the upper limit only).
static func _carry_out(core: ServerCore, effects: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var told: Array[String] = []
	for effect: Variant in effects:
		var who := core.record(str((effect as Dictionary)["an"]))
		if who == null:
			continue
		var amount := int(effect["betrag"])
		var reason := str(effect["grund"])
		if amount > 0 and who.wallet.pay_out(amount, reason, core.clock.seconds):
			out.append(GameMessage.money_changed(who.id, who.wallet.to_dict(), amount, reason))
		var standing := int(effect["ansehen"])
		if standing != 0:
			var result := LifeRules.gain_standing(who.leben, standing, core.wall_clock.call())
			if not result.is_empty():
				who.leben = result["leben"]
				out.append(LifeMessage.changed(who.id, LifeDesk.view(core, who)))
		out.append_array(_note(core, who, str(effect["text"])))
		if not who.id in told:
			told.append(who.id)
	core.dirty = true
	core.urgent = true
	for id: String in told:
		out.append(board(core, id))
	return out


static func _note(core: ServerCore, who: PlayerRecord, text: String) -> Array[Dictionary]:
	var done := PhoneRules.system_mail(who.post, SENDER, text, core.wall_clock.call())
	if done.is_empty():
		return []
	who.post = done["post"]
	return [PhoneMessage.arrived(who.id, done["nachricht"], SENDER_NAME)]


static func _name(core: ServerCore, id: String) -> String:
	var other := core.record(id)
	return other.name if other != null else id


static func _refused(msg: Dictionary, text: String) -> Array[Dictionary]:
	return [GameMessage.error(ERR_MARKET, text, msg)]
