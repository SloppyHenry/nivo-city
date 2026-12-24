class_name ShopRules
extends RefCounted
## Thin bridge to the shop rules in Rust (`ShopNative`, native/rust/src/leben/geschaeft.rs):
## catalog, where the shops stand and the purchase check. Without the library there are no
## shops.

const NATIVE := &"ShopNative"
const UNAVAILABLE_TEXT := "Läden sind auf diesem Server nicht verfügbar"
## Kind of the vending machines.
const VENDING := "automat"
## Kind of the furniture store: its goods go into the furniture storage ([HomeDesk]).
const FURNITURE := "moebel"
## Kinds that sell over a counter although their house has a sales room.
const COUNTER_KINDS: PackedStringArray = ["automat", "bar", "club", "friseur", "ramen"]
## Price factor without an admin setting (percent of the catalog price) and its limits.
const NORMAL_PERCENT := 100
const MIN_PERCENT := 10
const MAX_PERCENT := 1000


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


## All shop kinds `{id, name, schild, oeffnet, schliesst, sortiment: [{id, art, name, preis,
## max, ansehen}]}` at [param percent] of the catalog prices; [] without the library.
static func catalog(percent: int = NORMAL_PERCENT) -> Array:
	if not available():
		return []
	var raw: Variant = ClassDB.class_call_static(NATIVE, &"catalog", percent)
	var data: Variant = JSON.parse_string(str(raw))
	return data if data is Array else []


## The sites of a [ShopMap] for the phone at game hour [param hour]: {id, art, name, x, z,
## offen, oeffnet, schliesst} each.
static func phone_places(sites: Array[Dictionary], hour: float) -> Array:
	if not available():
		return []
	var raw: Variant = ClassDB.class_call_static(
		NATIVE, &"phone_places", JSON.stringify(sites), hour
	)
	var data: Variant = JSON.parse_string(str(raw))
	return data if data is Array else []


## The kind [param id] from [method catalog]; {} if unknown.
static func kind(id: String) -> Dictionary:
	for k: Variant in catalog():
		if k is Dictionary and str((k as Dictionary)["id"]) == id:
			return k
	return {}


## Places for buildings [param models] with door data (x, z, out x, out z, width each).
static func place(models: PackedStringArray, data: PackedFloat32Array) -> Array:
	if not available():
		return []
	var out: Variant = JSON.parse_string(
		str(ClassDB.class_call_static(NATIVE, &"place", models, data))
	)
	return out if out is Array else []


## Checks buying [param count] of [param ware] in a shop of kind [param shop_kind].
## [param ctx]: {bar, stunde (game hour), prozent, avatar (full profile), jetzt (Unix s)}.
## {leben, fehler, kosten, avatar (null = unchanged), text}; {} without the library.
static func buy(
	life: Dictionary, shop_kind: String, ware: String, count: int, ctx: Dictionary
) -> Dictionary:
	if not available():
		return {}
	var raw: Variant = JSON.parse_string(
		str(
			ClassDB.class_call_static(
				NATIVE,
				&"buy",
				JSON.stringify(life),
				shop_kind,
				ware,
				count,
				JSON.stringify(
					{"bar": ctx["bar"], "stunde": ctx["stunde"], "prozent": ctx["prozent"]}
				),
				JSON.stringify(ctx["avatar"]),
				int(ctx["jetzt"])
			)
		)
	)
	return raw if raw is Dictionary else {}
