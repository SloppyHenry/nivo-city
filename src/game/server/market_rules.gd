class_name MarketRules
extends RefCounted
## Thin bridge to the order market rules in Rust (`MarketNative`,
## docs/concepts/PHASE3_MARKT.md). Without the library a stored market passes through untouched
## and nothing can change it.

const NATIVE := &"MarketNative"


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


static func sanitize(raw: Dictionary) -> Dictionary:
	if not available():
		return raw.duplicate(true)
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize", JSON.stringify(raw)))


## {markt, auftrag, gebuehr, fehler}; take escrow and fee before keeping `markt`.
static func post(
	market: Dictionary, from: String, order: Dictionary, cash: int, now: int
) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(market)
	return _parse(
		ClassDB.class_call_static(
			NATIVE,
			&"post",
			text,
			from,
			str(order["titel"]),
			str(order["text"]),
			str(order["art"]),
			int(order["lohn"]),
			int(order["tage"]),
			cash,
			now
		)
	)


## {markt, folgen, fehler}
static func act(
	market: Dictionary, order: String, action: String, who: String, now: int
) -> Dictionary:
	if not available():
		return {}
	var text := JSON.stringify(market)
	return _parse(ClassDB.class_call_static(NATIVE, &"act", text, order, action, who, now))


## {markt, folgen}
static func settle(market: Dictionary, now: int) -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"settle", JSON.stringify(market), now))


## The orders [param who] sees.
static func view(market: Dictionary, who: String) -> Array:
	if not available():
		return []
	var data: Variant = JSON.parse_string(
		ClassDB.class_call_static(NATIVE, &"view", JSON.stringify(market), who)
	)
	return data if data is Array else []


static func _parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}
