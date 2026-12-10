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


## {leben, abrechnung, fehler} after [param action] on an NPC order.
static func npc_order(life: Dictionary, action: String, order: String, now: int) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"npc_order", text, action, order, now))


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


static func _parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}
