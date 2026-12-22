class_name LifeRules
extends RefCounted
## Thin bridge to the life rules in Rust (`LifeNative`, docs/concepts/PHASE0_SYSTEMS.md).
## Without the library a stored section is passed through untouched and nothing can change it.

const NATIVE := &"LifeNative"


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## Server wall clock in Unix seconds.
static func unix_now() -> int:
	return int(Time.get_unix_time_from_system())


## The validated section; {} gives the life of a new player.
static func sanitize(raw: Dictionary, now: int = unix_now()) -> Dictionary:
	if not available():
		return raw.duplicate(true)
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize", JSON.stringify(raw), now))


## The section as sent to its owner: contacts carry names ([param names]: player id -> name).
static func view(life: Dictionary, names: Dictionary, now: int = unix_now()) -> Dictionary:
	if not available():
		return life.duplicate(true)
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"view", text, JSON.stringify(names), now))


## The four changing calls return {leben, abrechnung, fehler}; {} without the library.
static func settle(life: Dictionary, now: int) -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"settle", JSON.stringify(life), now))


static func start_shift(life: Dictionary, job: String, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"start_shift", text, job, now))


static func end_shift(life: Dictionary, now: int) -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"end_shift", JSON.stringify(life), now))


## [param known]: [param contact] is a player who can be remembered right now.
static func change_contact(
	life: Dictionary, contact: String, add: bool, known: bool, now: int
) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(
		ClassDB.class_call_static(NATIVE, &"change_contact", text, contact, add, known, now)
	)


static func choose_device(life: Dictionary, device: String, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"choose_device", text, device, now))


## [param case] "" takes the case off.
static func set_case(life: Dictionary, device: String, case: String, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"set_case", text, device, case, now))


## The validated phone settings; {} gives the defaults.
static func sanitize_phone(raw: Dictionary) -> Dictionary:
	if not available():
		return raw.duplicate(true)
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize_phone", JSON.stringify(raw)))


## {handy, fehler}; {} without the library.
static func change_phone(phone: Dictionary, change: Dictionary) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(phone)
	return _parse(ClassDB.class_call_static(NATIVE, &"change_phone", text, JSON.stringify(change)))


## {leben, abrechnung, fehler} with the standing changed by [param amount].
static func gain_standing(life: Dictionary, amount: int, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"gain_standing", text, amount, now))


## {leben, abrechnung, fehler} with standing and street cred changed.
static func change_reputation(life: Dictionary, standing: int, cred: int, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(
		ClassDB.class_call_static(NATIVE, &"change_reputation", text, standing, cred, now)
	)


## {leben, abrechnung, fehler} after [param action] on an NPC order.
static func npc_order(life: Dictionary, action: String, order: String, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"npc_order", text, action, order, now))


## {leben, abrechnung, fehler} after [param action] ("wegwerfen" / "verkaufen") on [param item].
static func item_action(
	life: Dictionary, action: String, item: String, count: int, now: int
) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"item_action", text, action, item, count, now))


## {leben, abrechnung, fehler} after [param action] ("starten" / "beenden") of mini-game
## [param game]; [param served] are the served orders.
static func minigame(
	life: Dictionary, action: String, game: String, served: Array, now: int
) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	var answers := JSON.stringify(served)
	return _parse(ClassDB.class_call_static(NATIVE, &"minigame", text, action, game, answers, now))


## The car drove [param meters] and is now at [param at]. Result also has `erstattung`.
static func drive(life: Dictionary, meters: float, at: Vector2, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"drive", text, meters, at.x, at.y, now))


## The player got out; the car stays at [param at].
static func park(life: Dictionary, at: Vector2, now: int) -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"park", JSON.stringify(life), at.x, at.y, now))


## Charging at [param station] {id, x, z}; `kosten` in the result is booked from [param cash].
static func start_charge(life: Dictionary, station: Dictionary, cash: int, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	var id := str(station.get("id", ""))
	var x := float(station.get("x", 0.0))
	var z := float(station.get("z", 0.0))
	return _parse(ClassDB.class_call_static(NATIVE, &"start_charge", text, id, x, z, cash, now))


static func end_charge(life: Dictionary, now: int) -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"end_charge", JSON.stringify(life), now))


## {preis_zehntel_kwh, leistung_wh_s, verbrauch_wh_m, akku_wh, lade_abstand_m}; {} without the
## library.
static func car_rates() -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"car_rates"))


## Gives [life] a primary apartment in one of [homes] if it has none (Rust `wohnen.rs`).
## [taken]: house ids of the other players' apartments; [near]: the map's player start.
static func assign_home(
	life: Dictionary, homes: Array, taken: Array, near: Vector2, now: int = unix_now()
) -> Dictionary:
	if not available():
		return life
	var text: String = ClassDB.class_call_static(
		NATIVE,
		&"assign_home",
		JSON.stringify(life),
		JSON.stringify(homes),
		JSON.stringify(taken),
		near.x,
		near.y,
		now
	)
	var out := _parse(text)
	return out.get("leben", life) if out.get("leben") is Dictionary else life


## Apartment action `kaufen`, `eigenbedarf`, `vermieten` or `verkaufen` on [param address]
## (Rust `eigentum.rs`); `kosten` / `erloes` in the result are booked by the caller.
## [param premium]: percent more on rent and sale for the furnishing (home value).
static func flat_action(
	life: Dictionary, action: String, address: String, cash: int, now: int, premium: int = 0
) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(
		ClassDB.class_call_static(NATIVE, &"flat_action", text, action, address, cash, now, premium)
	)


## {leben, abrechnung, fehler} rested: [param percent] more pay for [param seconds].
static func rest(life: Dictionary, percent: int, seconds: int, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"rest", text, percent, seconds, now))


static func _parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}
