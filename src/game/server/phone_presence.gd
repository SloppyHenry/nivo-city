class_name PhonePresence
extends RefCounted
## Who has the phone app open and what their phone looks like, never stored. Every connected
## player learns it with `handy_zeigen`, like the figures (`profil`). The timeout lives in Rust
## (`PhonePresenceNative`); without the library nobody ever has a phone out.

const NATIVE := &"PhonePresenceNative"

## Milliseconds of a steady clock; replaced in tests.
var clock_ms: Callable = Time.get_ticks_msec
var _native: Object = ClassDB.instantiate(NATIVE) if ClassDB.class_exists(NATIVE) else null
## Accounts to look after: account -> the look last told to everyone ({} = nothing told).
var _told: Dictionary[String, Dictionary] = {}


## An app connection says whether it is in the foreground.
func report(account: String, connection: int, open: bool) -> void:
	if _native == null:
		return
	_native.call(&"report", account, connection, open, int(clock_ms.call()))
	if open and not _told.has(account):
		_told[account] = {}


## The account's last app is gone.
func close(account: String) -> void:
	if _native != null:
		_native.call(&"close_all", account)


## Messages for [param online] about everyone whose phone changed since the last call.
func tick(core: ServerCore, online: Array[PlayerRecord]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _native == null:
		return out
	_native.call(&"expire", int(clock_ms.call()))
	for account: String in _told.keys():
		var open: bool = _native.call(&"is_open", account)
		var player := core.record(account)
		var now := look(player) if open and player != null else {}
		if now != _told[account]:
			_told[account] = now
			for other: PlayerRecord in online:
				out.append(LifeMessage.phone_shown(other.id, account, not now.is_empty(), now))
		if not open:
			_told.erase(account)
	return out


## What [param newcomer] has to know about the others (and themselves).
func joined(newcomer: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for account: String in _told:
		if not _told[account].is_empty():
			out.append(LifeMessage.phone_shown(newcomer, account, true, _told[account]))
	return out


## Model, colour and case of the phone in use, as everyone may see it.
static func look(player: PlayerRecord) -> Dictionary:
	var active := str(player.leben.get("aktives_handy", ""))
	for device: Variant in player.leben.get("handys", []):
		if device is Dictionary and str(device.get("id", "")) == active:
			var out := {"modell": str(device["modell"]), "farbe": str(device["farbe"])}
			var case: Variant = device.get("huelle")
			if case is Dictionary:
				out["huelle"] = {"farbe": str(case["farbe"]), "muster": str(case["muster"])}
			return out
	return {}
