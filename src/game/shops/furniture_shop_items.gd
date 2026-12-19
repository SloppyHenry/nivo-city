class_name FurnitureShopItems
extends RefCounted
## Entries of the furniture store menu ([FurnitureShopUi]): the offers of the shop way from
## the Rust trade catalog ([method HomeRules.offers]) as cards with picture, price, kind
## chips and the own stock, and the rows of the properties panel.

const RARE := "Selten"
const ONLY_HERE := "Nur hier"


## Cards `{name, key, kinds, price, tex_path, stock, offer}` of the shop way, own pieces
## first (the card shows
## the price: stock 0); pieces in the own storage get the chip "Im Besitz"
## ([HomeEditorItems.stock] must be set).
static func cards(offers: Array) -> Array:
	var out: Array = []
	for raw: Variant in offers:
		var o := raw as Dictionary
		var teil := str(o["teil"])
		var kinds := HomeEditorItems.kinds_of(
			{"id": teil, "untergruppe": o["untergruppe"], "kategorie": o["kategorie"]}
		)
		if bool(o.get("selten", false)):
			kinds.push_front(RARE)
		if str(o.get("weg", "")) == "geschaeft":
			kinds.append(ONLY_HERE)
		var item := {
			"name": str(o["name"]),
			"key": teil,
			"kinds": kinds,
			"price": int(o["preis"]),
			"tex_path": HomeEditorItems.THUMB_DIR % teil,
			"stock": 0,
			"offer": o,
		}
		out.append(item)
	var owned := out.filter(
		func(it: Dictionary) -> bool: return HomeEditorItems.stock.has(str(it["key"]))
	)
	return (
		owned
		+ out.filter(
			func(it: Dictionary) -> bool: return not HomeEditorItems.stock.has(str(it["key"]))
		)
	)


## Properties rows of [param offer] for buying [param count] pieces with [param cash].
static func rows(offer: Dictionary, count: int, cash: int, stock: int) -> Array:
	var size := (
		"%.2f × %.2f × %.2f m"
		% [float(offer["breite"]), float(offer["tiefe"]), float(offer["hoehe"])]
	)
	var total := int(offer["preis"]) * count
	return [
		["Preis", _cr(int(offer["preis"]))],
		["Maße", size.replace(".", ",")],
		["Im Lager", str(stock)],
		["Menge", str(count)],
		["Summe", _cr(total)],
		["Danach", _cr(cash - total)],
	]


static func _cr(n: int) -> String:
	return "%s CR" % NeonGlassStyle.format_num(n)
