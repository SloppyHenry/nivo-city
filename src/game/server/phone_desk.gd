class_name PhoneDesk
extends RefCounted
## The counter behind [PhoneMessage]: app store (booking into the wallet), messages and the
## player directory. Only [CompanionDesk] calls it with app requests.

const ERR_PHONE := "handy"
## Most players in the directory and most names sent along with a mailbox.
const MAX_DIRECTORY := 100
const NO_APPS := "Auf diesem Server nicht verfügbar"


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not PhoneRules.available():
		return _refused(msg, NO_APPS)
	match str(msg["typ"]):
		PhoneMessage.APP_AENDERN:
			return _change_app(core, msg, player)
		PhoneMessage.NACHRICHT_SENDEN:
			return _send(core, msg, player)
		PhoneMessage.POST_GELESEN:
			player.post = PhoneRules.mark_read(player.post, str(msg["mit"]))
			core.dirty = true
			return [mailbox(core, player)]
		PhoneMessage.SPIELER_LISTE:
			return [_directory(core, msg, player)]
	return _refused(msg, "Keine Anfrage")


## What a freshly connected app needs besides the state: store offer and mailbox.
static func welcome(core: ServerCore, player: PlayerRecord) -> Array[Dictionary]:
	if not PhoneRules.available():
		return []
	var offer := {"typ": PhoneMessage.ANGEBOT, "spieler_id": player.id}
	offer["apps"] = PhoneRules.catalog()
	offer["jobs"] = PhoneRules.jobs()
	return [offer, mailbox(core, player)]


static func mailbox(core: ServerCore, player: PlayerRecord) -> Dictionary:
	var out := player.post.duplicate(true)
	var names := {}
	for entry: Variant in out.get("nachrichten", []):
		var with := str((entry as Dictionary).get("mit", ""))
		if not names.has(with):
			names[with] = _name(core, player, with)
	out["namen"] = names
	return {"typ": PhoneMessage.POST_STAND, "spieler_id": player.id, "post": out}


## A note from the employer when a shift has been paid.
static func pay_note(
	core: ServerCore, player: PlayerRecord, job: String, pay: int
) -> Array[Dictionary]:
	var from := "system"
	for entry: Variant in player.leben.get("kontakte", []):
		if str((entry as Dictionary).get("art", "")) == "npc":
			from = str(entry["id"])
	var title := job
	for def: Variant in PhoneRules.jobs():
		if str((def as Dictionary).get("id", "")) == job:
			title = str(def["name"])
	var text := "Dein Lohn ist da: %d Gelt (%s)." % [pay, title]
	return note(core, player, from, text)


## Message [param text] from [param from] (contact or resident id) into the mailbox.
static func note(
	core: ServerCore, player: PlayerRecord, from: String, text: String
) -> Array[Dictionary]:
	var done := PhoneRules.system_mail(player.post, from, text, core.wall_clock.call())
	if done.is_empty():
		return []
	player.post = done["post"]
	core.dirty = true
	return [PhoneMessage.arrived(player.id, done["nachricht"], _name(core, player, from))]


static func _change_app(
	core: ServerCore, msg: Dictionary, player: PlayerRecord
) -> Array[Dictionary]:
	var app := str(msg["app"])
	if app.length() > LifeDesk.MAX_ID:
		return _refused(msg, "App unbrauchbar")
	var result := PhoneRules.change_app(
		player.leben,
		player.handy,
		app,
		int(msg["installieren"]) == 1,
		player.wallet.cash,
		core.wall_clock.call()
	)
	if not str(result["fehler"]).is_empty():
		return _refused(msg, str(result["fehler"]))
	var price := int(result["preis"])
	var reason := "app:%s" % app
	if price > 0 and not player.wallet.book(-price, reason, core.clock.seconds):
		return _refused(msg, "Dafür reicht dein Bargeld nicht")
	player.leben = result["leben"]
	player.handy = result["handy"]
	core.dirty = true
	var phone := LifeMessage.phone_changed(player.id, player.handy)
	phone["anfrage_id"] = int(msg["anfrage_id"])
	var out: Array[Dictionary] = [
		phone, LifeMessage.changed(player.id, LifeDesk.view(core, player))
	]
	if price > 0:
		var money := player.wallet.to_dict()
		out.append(GameMessage.money_changed(player.id, money, -price, reason))
	return out


static func _send(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var to := str(msg["an"])
	var other := core.record(to) if to.length() <= ServerCore.MAX_ID_LENGTH else null
	if other == null or other == player:
		return _refused(msg, "Diesen Spieler gibt es nicht")
	var done := PhoneRules.send_mail(
		player.post, other.post, player.id, other.id, str(msg["text"]), core.wall_clock.call()
	)
	if not str(done["fehler"]).is_empty():
		return _refused(msg, str(done["fehler"]))
	player.post = done["von"]
	other.post = done["an"]
	core.dirty = true
	var mine := PhoneMessage.arrived(player.id, done["nachricht_von"], other.name)
	var theirs := PhoneMessage.arrived(other.id, done["nachricht_an"], player.name)
	return [mine, theirs]


static func _directory(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Dictionary:
	var list: Array = []
	for other: PlayerRecord in core.records():
		if other == player or list.size() >= MAX_DIRECTORY:
			continue
		var entry := {"id": other.id, "name": other.name}
		entry.merge(LifeDesk.shown_to_others(other))
		list.append(entry)
	return {
		"typ": PhoneMessage.SPIELER,
		"spieler_id": player.id,
		"anfrage_id": int(msg["anfrage_id"]),
		"liste": list,
	}


## Name shown for [param id] in the mailbox of [param player], who may know them as a resident.
static func _name(core: ServerCore, player: PlayerRecord, id: String) -> String:
	var other := core.record(id)
	if other != null:
		return other.name
	var npc := LifeRules.view({"kontakte": [{"id": id, "art": "npc", "seit": 0}]}, {})
	for entry: Variant in npc.get("kontakte", []):
		if str(entry["id"]) == id:
			return str(entry["name"])
	for entry: Dictionary in RelationRules.contacts(player.beziehungen):
		if str(entry["id"]) == id:
			return str(entry["name"])
	if id == MarketDesk.SENDER:
		return MarketDesk.SENDER_NAME
	return "NivOS" if id == "system" else id


static func _refused(msg: Dictionary, text: String) -> Array[Dictionary]:
	return [GameMessage.error(ERR_PHONE, text, msg)]
