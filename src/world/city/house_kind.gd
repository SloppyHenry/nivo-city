class_name HouseKind
extends RefCounted
## What a building is: shop, home or special building. Everything comes from Rust
## (`native/rust/src/hausart`); this only wraps the calls.

const NATIVE := &"HouseKindNative"
## Field of a placed building on the map with the changes to its shop.
const FIELD := "laden"
## End of the name of a home version.
const HOME_END := "_wohnen"
const SHOP := "laden"
const HOME := "wohnhaus"
## A shop where guests sit.
const PUB := "lokal"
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


## What the inside of [param key] is like ([member InteriorCatalog.ARTS]); "" for no house.
static func inside(key: String) -> String:
	if not ClassDB.class_has_method(NATIVE, &"inside"):
		return ""
	return str(ClassDB.class_call_static(NATIVE, &"inside", key))


## Whether people live in flats of [param key]; offices, hotels and public houses have none.
static func has_flats(key: String) -> bool:
	if not ClassDB.class_has_method(NATIVE, &"has_flats"):
		return false
	return ClassDB.class_call_static(NATIVE, &"has_flats", key)


## [constant PUB] where guests sit in the shop of [param key], else [constant SHOP]; "" without one.
static func sales_room(key: String) -> String:
	if not is_shop(key):
		return ""
	return PUB if ShopRooms.has_guests(key) else SHOP


## The model a map names for [param key]: the shop of a home version ([HouseStand]), any other
## model itself.
static func stem(key: String) -> String:
	if not ClassDB.class_exists(NATIVE):
		return key
	return str(ClassDB.class_call_static(NATIVE, &"stem", key))


## Whether the shop [param key] also exists as a home, so that its place or the map decides.
static func has_home(key: String) -> bool:
	return ClassDB.class_exists(NATIVE) and ClassDB.class_call_static(NATIVE, &"has_home", key)


## Whether [param key] may stand on or across a pedestrian zone (gate, garland, market row).
static func spans_lane(key: String) -> bool:
	return ClassDB.class_exists(NATIVE) and ClassDB.class_call_static(NATIVE, &"spans_lane", key)


static func is_shop(key: String) -> bool:
	return of(key) == SHOP


## The shop of the house at [param xf] with the changes of the map; empty for other houses.
static func shop(key: String, xf: Transform3D, changes: Dictionary) -> Dictionary:
	if not is_shop(key):
		return {}
	return shop_of_model(InteriorGame.site_id(key, xf), changes)


## House [param b] as the crowd and the shops know it: "group/model", with "=business" where its
## place or the map chose one.
static func named(b: GlbPlacement) -> String:
	var key := "%s/%s" % [b.group, b.model]
	if not is_shop(key):
		return key
	var id := InteriorGame.site_id(key, b.transform)
	var changes := "" if b.shop.is_empty() else JSON.stringify(b.shop)
	return str(ClassDB.class_call_static(NATIVE, &"named", id, changes))


## [method shop] for a model wherever it will stand.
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


## Name of business [param id] in German.
static func business_name(id: String) -> String:
	return str((businesses().get(id, {}) as Dictionary).get("de", id))
