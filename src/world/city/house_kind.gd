class_name HouseKind
extends RefCounted
## What a building is: shop, home or special building. Everything comes from Rust
## (`native/rust/src/hausart`); this only wraps the calls.

const NATIVE := &"HouseKindNative"
## Field of a placed building on the map with the changes to its shop.
const FIELD := "laden"
const SHOP := "laden"
const HOME := "wohnhaus"
const SPECIAL := "sonderbau"

static var _kinds: Dictionary[String, String] = {}
static var _businesses := {}


## [constant SHOP], [constant HOME], [constant SPECIAL] or "" for models that are no houses.
static func of(key: String) -> String:
	if not _kinds.has(key):
		if not ClassDB.class_exists(NATIVE):
			return ""
		_kinds[key] = str(ClassDB.class_call_static(NATIVE, &"kind", key))
	return _kinds[key]


static func is_shop(key: String) -> bool:
	return of(key) == SHOP


## The shop of the house at [param xf] with the changes of the map; empty for other houses.
static func shop(key: String, xf: Transform3D, changes: Dictionary) -> Dictionary:
	if not is_shop(key):
		return {}
	return shop_of_model(InteriorGame.site_id(key, xf), changes)


## The same for a model wherever it will stand.
static func shop_of_model(key: String, changes: Dictionary) -> Dictionary:
	if not is_shop(key.get_slice("@", 0)):
		return {}
	var text: String = ClassDB.class_call_static(NATIVE, &"house", key, JSON.stringify(changes))
	var house: Variant = JSON.parse_string(text)
	return house.get("laden", {}) if house is Dictionary else {}


## Longest text above the door (x) and on the upright sign (y) in characters.
static func limits() -> Vector2i:
	return ClassDB.class_call_static(NATIVE, &"limits")


## What is wrong with [param changes] for model [param key], in German; empty = fine.
static func check(key: String, changes: Dictionary) -> PackedStringArray:
	return ClassDB.class_call_static(NATIVE, &"check", key, JSON.stringify(changes))


## All kinds of business: id -> de, en, vorne, seitlich.
static func businesses() -> Dictionary:
	if _businesses.is_empty() and ClassDB.class_exists(NATIVE):
		var text: String = ClassDB.class_call_static(NATIVE, &"businesses")
		_businesses = JSON.parse_string(text)
	return _businesses
