class_name LifeDesk
extends RefCounted
## The server's counter for shifts, contacts, phone settings and money: asks [LifeRules], books pay into the
## wallet and answers. Called only by [ServerCore].

const ERR_LIFE := "leben"
const UNAVAILABLE_TEXT := "Auf diesem Server nicht verfügbar"
## Longest job or contact id accepted from a client.
const MAX_ID := 40

const FULL_TEXT := "Lohn nicht auszahlbar: Bargeld und Konto sind voll"


## Handles `schicht_starten`, `schicht_beenden`, `kontakt_aendern`, `geraet_aendern` and
## `handy_aendern`; NPC orders and mini-games go to [JobDesk].
static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var type := str(msg["typ"])
	if JobDesk.handles(type):
		return JobDesk.answer(core, msg, player)
	if type in MobilMessage.REQUESTS:
		return MobilDesk.answer(core, msg, player)
	if HomeDesk.handles(type):
		return HomeDesk.answer(core, msg, player)
	if WeatherDesk.handles(type):
		return WeatherDesk.answer(core, msg, player)
	if TuningDesk.handles(type):
		return TuningDesk.answer(core, msg, player)
	if ShopDesk.handles(type):
		return ShopDesk.answer(core, msg, player)
	if StoreDesk.handles(type):
		return StoreDesk.answer(core, msg, player)
	if MusicDesk.handles(type):
		return MusicDesk.answer(core, msg, player)
	if CinemaDesk.handles(type):
		return CinemaDesk.answer(core, msg, player)
	if PetDesk.handles(type):
		return PetDesk.answer(core, msg, player)
	if ResidentDesk.handles(type):
		return ResidentDesk.answer(core, msg, player)
	if InstrumentDesk.handles(type):
		return InstrumentDesk.answer(core, msg, player)
	if ParkingDesk.handles(type):
		return ParkingDesk.answer(core, msg, player)
	if MetroDesk.handles(type):
		return MetroDesk.answer(core, msg, player)
	if WorksDesk.handles(type):
		return WorksDesk.answer(core, msg, player)
	if RidesDesk.handles(type):
		return RidesDesk.answer(core, msg, player)
	if NightDesk.handles(type):
		return NightDesk.answer(core, msg, player)
	if StageDesk.handles(type):
		return StageDesk.answer(core, msg, player)
	if type == LifeMessage.HANDY_AENDERN:
		return _change_phone(core, msg, player)
	var now: int = core.wall_clock.call()
	var result := {}
	if type == LifeMessage.SCHICHT_STARTEN:
		var job := str(msg["job"])
		if job.length() > MAX_ID:
			return _refused(msg, ERR_LIFE, "Job unbrauchbar")
		result = LifeRules.start_shift(player.leben, job, now)
	elif type == LifeMessage.SCHICHT_BEENDEN:
		result = LifeRules.end_shift(player.leben, now)
	elif type == LifeMessage.KONTAKT_AENDERN:
		var id := str(msg["kontakt"])
		var wish := int(msg["merken"])
		if id.is_empty() or id.length() > MAX_ID or wish < 0 or wish > 1:
			return _refused(msg, ERR_LIFE, "Kontakt unbrauchbar")
		var other := core.record(id)
		var known := other != null and other != player
		result = LifeRules.change_contact(player.leben, id, wish == 1, known, now)
	elif type == LifeMessage.GERAET_AENDERN:
		var action := str(msg["aktion"])
		var device := str(msg["geraet"])
		var case := str(msg["huelle"])
		if not action in ["waehlen", "huelle"] or maxi(device.length(), case.length()) > MAX_ID:
			return _refused(msg, ERR_LIFE, "Gerät unbrauchbar")
		if action == "waehlen":
			result = LifeRules.choose_device(player.leben, device, now)
		else:
			result = LifeRules.set_case(player.leben, device, case, now)
	else:
		return _refused(msg, ServerCore.ERR_MESSAGE, "Keine Anfrage: %s" % type)
	return take_result(core, msg, player, result)


## Answers [param msg] with a result of [LifeRules]: takes it over, books the pay, or refuses.
static func take_result(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, result: Dictionary
) -> Array[Dictionary]:
	if result.is_empty():
		return _refused(msg, ERR_LIFE, UNAVAILABLE_TEXT)
	var out: Array[Dictionary] = []
	var error := str(result.get("fehler", ""))
	if _payable(player, result):
		out = _take(core, player, result)
	else:
		error = FULL_TEXT
	if not error.is_empty():
		out.append(GameMessage.error(ERR_LIFE, error, msg))
	elif not out.is_empty():
		out[0]["anfrage_id"] = int(msg["anfrage_id"])
	return out


## Takes over a result without a request (driving, parking); errors are dropped.
static func take(core: ServerCore, player: PlayerRecord, result: Dictionary) -> Array[Dictionary]:
	if result.is_empty() or not _payable(player, result):
		return []
	var out := _take(core, player, result)
	return out.filter(func(m: Dictionary) -> bool: return m["typ"] != GameMessage.FEHLER)


## Pays a finished shift. Cheap without one, so it may run every game minute.
static func settle(core: ServerCore, player: PlayerRecord) -> Array[Dictionary]:
	var owns: bool = not (player.leben.get("eigentum", []) as Array).is_empty()
	if not player.leben.has("schicht") and not player.leben.has("ladung") and not owns:
		return []
	var result := LifeRules.settle(player.leben, core.wall_clock.call())
	if result.is_empty() or not _payable(player, result):
		return []
	return _take(core, player, result)


## The section of [param player] with the contact names, for its owner.
static func view(core: ServerCore, player: PlayerRecord) -> Dictionary:
	var names := {}
	for entry: Variant in player.leben.get("kontakte", []):
		var other := core.record(str((entry as Dictionary).get("id", "")))
		if other != null:
			var shown := {"name": other.name}
			shown.merge(shown_to_others(other))
			names[other.id] = shown
	var out := LifeRules.view(player.leben, names, core.wall_clock.call())
	ResidentDesk.add_contacts(out, player)
	return ShopDesk.with_view(core, out)


## What the privacy settings of [param player] let others see: {online?, ansehen?}.
static func shown_to_others(player: PlayerRecord) -> Dictionary:
	var privacy: Dictionary = player.handy.get("datenschutz", {})
	var out := {}
	if privacy.get("online_sichtbar", true) == true:
		out["online"] = player.connected
	if privacy.get("ruf_sichtbar", false) == true:
		out["ansehen"] = int(player.leben.get("ruf", {}).get("ansehen", 0))
	return out


## Test booking of the local player (developer builds).
static func test_booking(
	core: ServerCore, msg: Dictionary, player: PlayerRecord
) -> Array[Dictionary]:
	if not core.allow_test_booking or player.id != GameMessage.LOCAL_PLAYER:
		return _refused(msg, ServerCore.ERR_FORBIDDEN, "Testbuchungen sind abgeschaltet")
	var amount := ServerCore.TEST_AMOUNT
	if not player.wallet.book(amount, Wallet.REASON_TEST, core.clock.seconds):
		return _refused(msg, ServerCore.ERR_FORBIDDEN, "Buchung nicht möglich")
	core.dirty = true
	var out := GameMessage.money_changed(
		player.id, player.wallet.to_dict(), amount, Wallet.REASON_TEST
	)
	out["anfrage_id"] = int(msg["anfrage_id"])
	return [out]


## Takes over a result: stores the section, books the pay, builds the messages.
static func _take(core: ServerCore, player: PlayerRecord, result: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var life: Dictionary = result["leben"]
	var settlement: Variant = result.get("abrechnung")
	var refund: Variant = result.get("erstattung")
	var cost := int(result.get("kosten", 0))
	var why := str(result.get("grund", "laden"))
	if life == player.leben and not settlement is Dictionary and not refund is Dictionary:
		return out
	if cost > 0 and not player.wallet.book(-cost, why, core.clock.seconds):
		return [GameMessage.error(ERR_LIFE, "Dafür reicht dein Bargeld nicht")]
	var charged := MobilDesk.charging_at(player.leben)
	player.leben = life
	core.dirty = true
	if MobilDesk.charging_at(life) != charged:
		core.profiles.changed(player, core.online())  # the others see the cable
	out.append(LifeMessage.changed(player.id, view(core, player)))
	if cost > 0:
		out.append(GameMessage.money_changed(player.id, player.wallet.to_dict(), -cost, why))
	for income: String in ["miete", "erloes"]:
		out.append_array(_pay(core, player, income, int(result.get(income, 0))))
	if refund is Dictionary and int(refund["betrag"]) > 0:
		var back := int(refund["betrag"])
		if player.wallet.pay_out(back, "laden_rest", core.clock.seconds):
			out.append(
				GameMessage.money_changed(player.id, player.wallet.to_dict(), back, "laden_rest")
			)
	if settlement is Dictionary:
		var pay := int(settlement["lohn"])
		var reason := "lohn:%s" % settlement["job"]
		if pay > 0 and player.wallet.pay_out(pay, reason, core.clock.seconds):
			var money := player.wallet.to_dict()
			out.append(GameMessage.money_changed(player.id, money, pay, reason))
			out.append_array(PhoneDesk.pay_note(core, player, str(settlement["job"]), pay))
	return out


static func _pay(
	core: ServerCore, player: PlayerRecord, why: String, amount: int
) -> Array[Dictionary]:
	if amount <= 0 or not player.wallet.pay_out(amount, why, core.clock.seconds):
		return [] as Array[Dictionary]
	return [GameMessage.money_changed(player.id, player.wallet.to_dict(), amount, why)]


## false if the result carries pay that fits neither cash nor account. Then nothing is taken
## over: the shift stays and is paid once there is room again.
static func _payable(player: PlayerRecord, result: Dictionary) -> bool:
	var settlement: Variant = result.get("abrechnung")
	return not settlement is Dictionary or player.wallet.has_room(int(settlement["lohn"]))


static func _change_phone(
	core: ServerCore, msg: Dictionary, player: PlayerRecord
) -> Array[Dictionary]:
	var result := LifeRules.change_phone(player.handy, msg["aenderung"])
	if result.is_empty():
		return _refused(msg, ERR_LIFE, UNAVAILABLE_TEXT)
	var error := str(result["fehler"])
	if not error.is_empty():
		return _refused(msg, ERR_LIFE, error)
	player.handy = result["handy"]
	core.dirty = true
	var out := LifeMessage.phone_changed(player.id, player.handy)
	out["anfrage_id"] = int(msg["anfrage_id"])
	return [out]


static func _refused(msg: Dictionary, code: String, text: String) -> Array[Dictionary]:
	return [GameMessage.error(code, text, msg)]
