class_name HomeRules
extends RefCounted
## Thin bridge to apartment furnishing rules in Rust (`HomeNative`).

const NATIVE := &"HomeNative"
const DEFAULT_TYPE := "innen/wohnen/einzimmer"

static var _catalog_cache: Dictionary = {}


static func available() -> bool:
	return ClassDB.class_exists(NATIVE)


static func sanitize(raw: Dictionary) -> Dictionary:
	if not available():
		return raw.duplicate(true)
	return _parse(ClassDB.class_call_static(NATIVE, &"sanitize", JSON.stringify(raw)))


## Room sizes (`masse`) the stored [param homes] get on loading; 0 if nothing changes.
static func rebuild_to(homes: Variant) -> int:
	if not homes is Dictionary:
		return 0
	var old: Variant = (homes as Dictionary).get("eintraege")
	if not old is Dictionary:
		return 0
	var fresh: Dictionary = sanitize(homes).get("eintraege", {})
	for key: String in fresh:
		var size := int((fresh[key] as Dictionary).get("masse", 1))
		if size > int(((old as Dictionary)[key] as Dictionary).get("masse", 1)):
			return size
	return 0


## Full furniture, surface and color catalog `{moebel, oberflaechen, farben}`.
static func catalog() -> Dictionary:
	if not _catalog_cache.is_empty():
		return _catalog_cache
	if not available():
		return {"moebel": [], "oberflaechen": [], "farben": ["standard"]}
	_catalog_cache = _parse(ClassDB.class_call_static(NATIVE, &"catalog"))
	return _catalog_cache


## Room model and storage key of the home [param address] of [param owner] (whose `leben`
## view is [param life]; [param wish]: the game's model with size): `{typ, schluessel,
## fehler}`; "" = the home they live in.
static func flat_room(
	life: Dictionary, owner: String, address: String, wish: String = ""
) -> Dictionary:
	if address.is_empty() or not available():
		return {"typ": "", "schluessel": owner, "fehler": ""}
	if not ClassDB.class_has_method(NATIVE, &"flat_room"):
		return {"typ": "", "schluessel": "", "fehler": "Auf diesem Server nicht verfügbar"}
	var raw := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"flat_room", raw, owner, address, wish))


## Storeys of the house [param address] that brings its own rooms (Rust `hausraeume.rs`), from the
## ground floor up: `[{adresse, name, typ, ort: [x, y, z], breite, tiefe, hoehe}]`; [] for all
## other homes.
static func house_storeys(address: String) -> Array:
	if not available() or not ClassDB.class_has_method(NATIVE, &"house_storeys"):
		return []
	var out: Variant = JSON.parse_string(
		str(ClassDB.class_call_static(NATIVE, &"house_storeys", address))
	)
	return out if out is Array else []


## Ensures [param owner] has a starter Spilunke; returns `{wohnungen, stand, lager}`
## (`lager`: the owner's furniture storage) and, after a rebuild, `eingelagert`, `erstattung`;
## `neue_raeume` `{moebel, geld}` the first time after the house got new rooms, else null.
static func ensure(homes: Dictionary, owner: String, typ: String = DEFAULT_TYPE) -> Dictionary:
	if not available():
		return {"wohnungen": homes, "stand": {}}
	var raw := JSON.stringify(homes)
	return _parse(ClassDB.class_call_static(NATIVE, &"ensure", raw, owner, typ))


## Current apartment state of [param owner] (without mutating [param homes]).
static func view(homes: Dictionary, owner: String, typ: String = DEFAULT_TYPE) -> Dictionary:
	if not available():
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"view", JSON.stringify(homes), owner, typ))


## Applies [param action] to [param owner]'s home and storage; returns
## `{wohnungen, stand, kosten, erstattung, lager, fehler}`.
static func apply(
	homes: Dictionary, owner: String, typ: String, action: Dictionary, cash: int
) -> Dictionary:
	if not available():
		return {"fehler": "Auf diesem Server nicht verfügbar"}
	var raw := JSON.stringify(homes)
	var act := JSON.stringify(action)
	return _parse(ClassDB.class_call_static(NATIVE, &"apply", raw, owner, typ, act, cash))


## Tries [param actions] one after another on a copy of [param stand] with [param cash]
## and the furniture storage [param store] (the editor's preview; nothing changes):
## `{fehler, kosten, erstattung}`.
static func check(stand: Dictionary, actions: Array, cash: int, store: Array = []) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"check"):
		return {"fehler": "", "kosten": 0, "erstattung": 0}
	var raw := JSON.stringify(stand)
	var acts := JSON.stringify(actions)
	return _parse(
		ClassDB.class_call_static(NATIVE, &"check", raw, acts, cash, JSON.stringify(store))
	)


## Rooms and walls of the home [param stand] that take a surface of their own:
## `{raeume: [{nr, name, ebene, rects}], waende: [{key, raum, ebene, n, strecken}], etage}`.
static func surface_areas(stand: Dictionary) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"surface_areas"):
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"surface_areas", JSON.stringify(stand)))


## Sheets of kind [param kind] (`wand`, `boden`, `decke`) for the areas of [param stand] with a
## surface of their own, cut from triangles in room coordinates: `{id: [corners, normals]}`.
static func surface_sheets(
	stand: Dictionary, kind: String, corners: PackedVector3Array, normals: PackedVector3Array
) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"surface_sheets"):
		return {}
	var raw := JSON.stringify(stand)
	return ClassDB.class_call_static(NATIVE, &"surface_sheets", raw, kind, corners, normals)


## Furniture in trade on the way [param way] (`geschaeft`, `online`, "" = all):
## `{angebote: [{teil, name, kategorie, untergruppe, stil, montage, preis, erloes, breite,
## tiefe, hoehe, weg, selten}], max_menge, farben}`.
static func offers(way: String = "") -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"offers"):
		return {"angebote": [], "max_menge": 1, "farben": ["standard"]}
	return _parse(ClassDB.class_call_static(NATIVE, &"offers", way))


## Catalog of the phone's shop app with the own storage [param store]:
## `{angebote, max_menge, farben, lager: [{teil, farbe, anzahl, name, …, erloes}]}`.
static func phone_catalog(store: Array) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"phone_catalog"):
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"phone_catalog", JSON.stringify(store)))


## Apartments of [param life] for the furnishing app; [param typ]: room model of the home.
## `{liste: [{adresse, name, typ, stand, einrichtbar}]}`.
static func phone_flats(life: Dictionary, typ: String) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"phone_flats"):
		return {}
	var raw := JSON.stringify(life)
	return _parse(ClassDB.class_call_static(NATIVE, &"phone_flats", raw, typ))


## [param stand] with names, sizes, room and surfaces for the phone app.
static func for_phone(stand: Dictionary) -> Dictionary:
	if not available():
		return stand.duplicate(true)
	return _parse(ClassDB.class_call_static(NATIVE, &"for_phone", JSON.stringify(stand)))


## Uses piece [param uid] in home [param key] for [param player] at play second [param now]:
## `{wohnungen, stand, wirkung, snack, fehler}`.
static func use_piece(
	homes: Dictionary, key: String, uid: String, player: String, now: int
) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"use_piece"):
		return {"fehler": "Auf diesem Server nicht verfügbar"}
	var raw := JSON.stringify(homes)
	return _parse(ClassDB.class_call_static(NATIVE, &"use_piece", raw, key, uid, player, now))


## Presses control [param part] of piece [param uid] in home [param key] (`einrichtung_teile.rs`):
## `{wohnungen, stand, wirkung, fehler}`.
static func use_part(homes: Dictionary, key: String, uid: String, part: String) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"use_part"):
		return {"fehler": "Auf diesem Server nicht verfügbar"}
	var raw := JSON.stringify(homes)
	return _parse(ClassDB.class_call_static(NATIVE, &"use_part", raw, key, uid, part))


## The controls of every piece `{teil: [{id, art, name, an, ort, …}]}` (`moebel_teile.json`).
static func parts_table() -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"parts_table"):
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"parts_table"))


## Chooses the radio station of home [param key]: `{wohnungen, stand, fehler}`.
static func set_station(homes: Dictionary, key: String, station: String) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"set_station"):
		return {"fehler": "Auf diesem Server nicht verfügbar"}
	var raw := JSON.stringify(homes)
	return _parse(ClassDB.class_call_static(NATIVE, &"set_station", raw, key, station))


## [param player] leaves every seat and bed: `{wohnungen, geaendert: [home keys]}`.
static func leave_seats(homes: Dictionary, player: String) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"leave_seats"):
		return {}
	var raw := JSON.stringify(homes)
	return _parse(ClassDB.class_call_static(NATIVE, &"leave_seats", raw, player))


## Whether the night passes: `{springen, sekunden, schlaefer}`.
static func night(homes: Dictionary, online: Array[String], seconds: float) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"night"):
		return {}
	var raw := JSON.stringify(homes)
	return _parse(ClassDB.class_call_static(NATIVE, &"night", raw, JSON.stringify(online), seconds))


## Station the radios of home [param key] play, "" while none is on.
static func station(homes: Dictionary, key: String) -> String:
	if not available() or not ClassDB.class_has_method(NATIVE, &"station"):
		return ""
	return str(ClassDB.class_call_static(NATIVE, &"station", JSON.stringify(homes), key))


## Home value of home [param key] with the goals of [param player] (`einrichtung_wert.rs`):
## `{gesamt, stufe, teile, bereiche, tipps, sterne, bewertungen, ziele, wirkung}`.
## [param pets] is the owner's pet view ([method PetRules.view]); pets at home add points.
static func home_value(
	homes: Dictionary, key: String, player: String, pets: Dictionary = {}
) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"home_value"):
		return {}
	var raw := JSON.stringify(homes)
	var text: Variant = ClassDB.class_call_static(
		NATIVE, &"home_value", raw, key, player, JSON.stringify(pets)
	)
	return _parse(text)


## Free floor spots `[[x, z], ...]` (room coordinates) for up to [param count] pets at home in
## the room of [param stand] (`einrichtung_haustier.rs`).
static func pet_spots(stand: Dictionary, count: int) -> Array:
	if not available() or not ClassDB.class_has_method(NATIVE, &"pet_spots"):
		return []
	var data: Variant = JSON.parse_string(
		str(ClassDB.class_call_static(NATIVE, &"pet_spots", JSON.stringify(stand), count))
	)
	return data if data is Array else []


## Daily offer, collection overview and trophies of [param player] on day [param day]
## (`einrichtung_sammeln.rs`): `{tagesangebot, stile, besessen, gesamt, trophaeen}`.
static func collection(homes: Dictionary, player: String, day: int) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"collection"):
		return {}
	var raw := JSON.stringify(homes)
	return _parse(ClassDB.class_call_static(NATIVE, &"collection", raw, player, day))


## Visit [param action] on [param owner]'s home (`einrichtung_besuch.rs`):
## `{wohnungen, stand, herein, erste, fehler}`.
static func visit(
	homes: Dictionary,
	owner: String,
	action: String,
	visitor: String,
	contact: bool,
	value: String,
	now: int
) -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"visit"):
		return {"fehler": "Auf diesem Server nicht verfügbar"}
	var raw := JSON.stringify(homes)
	return _parse(
		ClassDB.class_call_static(
			NATIVE, &"visit", raw, owner, action, owner, visitor, contact, value, now
		)
	)


## Underside of the ceiling in room model [param typ] (m above the room's origin): there hung
## pieces are fixed (`einrichtung_decke.rs`).
static func ceiling_y(typ: String) -> float:
	if not available() or not ClassDB.class_has_method(NATIVE, &"ceiling_y"):
		return 2.65
	return float(ClassDB.class_call_static(NATIVE, &"ceiling_y", typ))


## `{teil: nutzung}` of every usable piece (`sitzen`, `schlafen`, `lampe`, …).
static func usage_table() -> Dictionary:
	if not available() or not ClassDB.class_has_method(NATIVE, &"usage_table"):
		return {}
	return _parse(ClassDB.class_call_static(NATIVE, &"usage_table"))


static func _parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	return data if data is Dictionary else {}
