class_name PhoneRules
extends RefCounted
## Thin bridge to the app store and message rules in Rust (`PhoneAppsNative`). Without the
## library stored messages pass through and nothing can be changed.

const NATIVE := &"PhoneAppsNative"


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


static func catalog() -> Array:
	return _list(&"catalog")


static func jobs() -> Array:
	return _list(&"jobs")


static func _list(method: StringName) -> Array:
	if not available():
		return []
	var data: Variant = JSON.parse_string(ClassDB.class_call_static(NATIVE, method))
	return data if data is Array else []


## {leben, handy, preis, fehler}
static func change_app(
	life: Dictionary, phone: Dictionary, app: String, install: bool, money: int, now: int
) -> Dictionary:
	if not available():
		return {}
	return _parse(
		ClassDB.class_call_static(
			NATIVE,
			&"change_app",
			JSON.stringify(life),
			JSON.stringify(phone),
			app,
			install,
			money,
			now
		)
	)


static func sanitize_mail(raw: Dictionary) -> Dictionary:
	if not available():
		return raw.duplicate(true)
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize_mail", JSON.stringify(raw)))


## {von, an, nachricht_von, nachricht_an, fehler}
static func send_mail(
	mine: Dictionary, theirs: Dictionary, from: String, to: String, text: String, now: int
) -> Dictionary:
	if not available():
		return {}
	return _parse(
		ClassDB.class_call_static(
			NATIVE, &"send_mail", JSON.stringify(mine), JSON.stringify(theirs), from, to, text, now
		)
	)


## {post, nachricht}
static func system_mail(mine: Dictionary, from: String, text: String, now: int) -> Dictionary:
	if not available():
		return {}
	var raw := JSON.stringify(mine)
	return _parse(ClassDB.class_call_static(NATIVE, &"system_mail", raw, from, text, now))


static func mark_read(mine: Dictionary, with: String) -> Dictionary:
	if not available():
		return mine
	return _parse(ClassDB.class_call_static(NATIVE, &"mark_read", JSON.stringify(mine), with))


static func _parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}
