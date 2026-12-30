class_name HomeEditorItems
extends RefCounted
## Tools of the apartment editor rail and the catalog entries of their context bar:
## the furniture catalog from [HomeRules] sorted into Möbel, Deko & Pflanzen, Licht and
## Türen & Fenster, plus wallpapers, floors and ceilings. Favorites live in a small file of their own.

## Rail entries: id, name, icon, group. Digits 1…9 follow this order.
const TOOLS: Array = [
	[&"select", "Auswählen", &"cursor", 0],
	[&"moebel", "Möbel", &"sofa", 1],
	[&"deko", "Deko & Pflanzen", &"tree", 1],
	[&"licht", "Licht", &"bulb", 1],
	[&"wand", "Wände", &"wall", 2],
	[&"oeffnung", "Türen & Fenster", &"door", 2],
	[&"flaeche", "Tapeten, Böden & Decken", &"floor", 2],
	[&"pipette", "Pipette", &"pipette", 3],
	[&"verkaufen", "Verkaufen", &"trash", 3],
]
## Tools that place catalog pieces.
const PIECE_TOOLS: Array[StringName] = [&"moebel", &"deko", &"licht", &"oeffnung"]
const SURFACE_KINDS := {"wand": "Tapeten", "boden": "Böden", "decke": "Decken"}
const FAV := "Favoriten"
## Chip of the pieces lying in the own furniture storage.
const OWNED := "Im Besitz"
const NEON := "Neon Space"
const FAV_FILE := "user://einrichtung_favoriten.json"
const THUMB_DIR := "res://assets/textures/furniture_thumbs/%s.png"
const SUB_LABELS: Dictionary = {
	"sofa": "Sitzmöbel",
	"bett": "Betten",
	"tisch": "Tische",
	"regal": "Regale",
	"kommode": "Schränke",
	"buero": "Büro",
	"pc": "Gaming & PC",
	"lampe": "Lampen",
	"kueche": "Küche",
	"bad": "Bad",
	"pflanze": "Pflanzen",
	"kunst": "Bilder",
	"deko": "Deko",
	"neon_space": "Neon",
	"architektur": "Architektur",
	"schrott": "Spelunke",
	"muelleimer": "Kleinkram",
	"tueren": "Türen",
	"fenster": "Fenster",
}

const ROOM_LABELS: Dictionary = {
	"innen/wohnen/einzimmer": "Einzimmer",
	"innen/wohnen/wg_zimmer": "WG-Zimmer",
	"innen/wohnen/loft": "Loft",
	"innen/wohnen/penthouse": "Penthouse",
}

## Pieces in the own furniture storage by part id (set by [HomeEditorCtx]).
static var stock: Dictionary = {}
static var _favs: Dictionary = {}
static var _favs_loaded := false


## Tool of a catalog piece: moebel, deko, licht or oeffnung.
static func tool_of(m: Dictionary) -> StringName:
	var mid := str(m.get("id", ""))
	var sg := str(m.get("untergruppe", ""))
	if mid.begins_with("tuer_") or mid.begins_with("fenster_"):
		return &"oeffnung"
	if sg == "lampe":
		return &"licht"
	if sg in ["pflanze", "kunst", "deko"] or str(m.get("kategorie", "")) == "deko":
		return &"deko"
	return &"moebel"


## Takes the own furniture storage `[{teil, farbe, anzahl}]` into [member stock].
static func set_storage(storage: Array) -> void:
	stock.clear()
	for p: Dictionary in storage:
		var t := str(p.get("teil", ""))
		stock[t] = int(stock.get(t, 0)) + int(p.get("anzahl", 0))


## Kind chips of a piece: its sub group, "Neon Space", "Favoriten".
static func kinds_of(m: Dictionary) -> Array:
	var mid := str(m.get("id", ""))
	var sg := str(m.get("untergruppe", ""))
	if mid.begins_with("tuer_"):
		sg = "tueren"
	elif mid.begins_with("fenster_"):
		sg = "fenster"
	var out: Array = [str(SUB_LABELS.get(sg, sg.capitalize()))]
	if str(m.get("kategorie", "")) == "neon_space" and sg != "neon_space":
		out.append(NEON)
	if is_fav(mid):
		out.append(FAV)
	if int(stock.get(mid, 0)) > 0:
		out.push_front(OWNED)
	return out


## Context bar entries of [param tool]: {name, key, kinds, price, tex | swatch, fav, stock};
## pieces in the own storage first.
static func items_for(tool: StringName) -> Array:
	var out: Array = []
	var cat := HomeRules.catalog()
	if tool == &"flaeche":
		for raw: Variant in cat.get("oberflaechen", []):
			var s := raw as Dictionary
			var sid := str(s["id"])
			var spec: Array = HomeFurnishing.SURFACES.get(sid, [NeonPalette.STONE, 0.8])
			var kind := str(SURFACE_KINDS.get(str(s.get("art", "")), "Böden"))
			(
				out
				. append(
					{
						"name": str(s["name"]),
						"key": sid,
						"kinds": [kind, FAV] if is_fav(sid) else [kind],
						"price": int(s.get("preis", 0)),
						"swatch": spec[0],
						"fav": is_fav(sid),
					}
				)
			)
		return out
	if not PIECE_TOOLS.has(tool):
		return out
	for raw: Variant in cat.get("moebel", []):
		var m := raw as Dictionary
		if tool_of(m) != tool:
			continue
		var mid := str(m["id"])
		(
			out
			. append(
				{
					"name": str(m["name"]),
					"key": mid,
					"kinds": kinds_of(m),
					"price": int(m.get("preis", 0)),
					"tex_path": THUMB_DIR % mid,
					"fav": is_fav(mid),
					"stock": int(stock.get(mid, 0)),
				}
			)
		)
	var owned := out.filter(func(it: Dictionary) -> bool: return int(it["stock"]) > 0)
	return owned + out.filter(func(it: Dictionary) -> bool: return int(it["stock"]) == 0)


## What a card shows below the name: "×2 im Lager" for stored pieces, else the price.
static func card_text(it: Dictionary) -> String:
	var n := int(it.get("stock", 0))
	if n > 0:
		return "×%d im Lager" % n
	return price_text(str(it["key"]), int(it.get("price", 0)))


## Price as shown on cards: "Frei" or "120 Gelt"; doors and windows per metre of wall.
static func price_text(key: String, price: int) -> String:
	if key.begins_with("tuer_"):
		return UiFormat.money(45) + "/m"
	if key.begins_with("fenster_"):
		return UiFormat.money(40) + "/m"
	return "Frei" if price == 0 else UiFormat.money(price)


static func is_fav(key: String) -> bool:
	_load_favs()
	return _favs.has(key)


## Toggles the favorite mark of [param key] and stores the list at once.
static func toggle_fav(key: String) -> bool:
	_load_favs()
	if _favs.has(key):
		_favs.erase(key)
	else:
		_favs[key] = true
	var f := FileAccess.open(FAV_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_favs.keys()))
	return _favs.has(key)


static func _load_favs() -> void:
	if _favs_loaded:
		return
	_favs_loaded = true
	_favs.clear()
	if not FileAccess.file_exists(FAV_FILE):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FAV_FILE))
	if data is Array:
		for k: Variant in data:
			_favs[str(k)] = true


## Name of a tool id.
static func tool_name(id: StringName) -> String:
	for t: Array in TOOLS:
		if t[0] == id:
			return str(t[1])
	return str(id)


static func room_label(typ: String) -> String:
	if typ.contains("+"):  # a storey of a house with rooms of its own
		var storey := typ.get_slice("+", 1)
		return "Erdgeschoss" if storey == "0" else storey + ". Stock"
	return str(ROOM_LABELS.get(typ, "Wohnung"))
