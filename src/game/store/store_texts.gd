class_name StoreTexts
extends RefCounted
## What the shop says about the thing one looks at: verb of the use key, the action that goes
## to the server, price tag, basket line. Pure functions of the [StoreView].

const KIND_CLOTHES := "kleidung"
const EMPTY_TEXT := "Ausverkauft, wird gleich aufgefüllt"


## The ware of the compartment [param target] means; {} for anything else.
static func ware_of(shop: StoreView, target: Dictionary) -> Dictionary:
	if target.get("art", "") != StoreAim.SHELF:
		return {}
	var id := str(shop.compartment(int(target["i"]))["ware"])
	return shop.wares.get(id, {})


static func owns(life: Dictionary, ware: Dictionary) -> bool:
	return (life.get("sammlung", []) as Array).has(ware.get("id", ""))


## The action for the use key; "" if there is nothing to do.
static func action(shop: StoreView, target: Dictionary, me: String, life: Dictionary) -> String:
	var mine: Dictionary = shop.customers.get(me, {})
	var carried: Array = mine.get("stuecke", [])
	match str(target.get("art", "")):
		StoreAim.SHELF:
			var ware := ware_of(shop, target)
			if str(ware.get("art", "")) == KIND_CLOTHES and owns(life, ware):
				return "anziehen"
			return "nehmen" if shop.goods.left(int(target["i"])) > 0 else ""
		StoreAim.BASKETS:
			if str(mine.get("korb", "")).is_empty() or carried.is_empty():
				return "korb"
		StoreAim.CABIN:
			for w: Dictionary in shop.load_of(me):
				if str(w.get("art", "")) == KIND_CLOTHES:
					return "kabine"
		StoreAim.TILL:
			if carried.is_empty():
				return ""
			if int(mine["kasse"]) != int(target["i"]):
				return "auflegen"
			var open := carried.filter(func(p: Array) -> bool: return not bool(p[1]))
			return "bezahlen" if open.is_empty() else "scannen"
	return ""


static func verb(shop: StoreView, target: Dictionary, me: String, life: Dictionary) -> String:
	var act := action(shop, target, me, life)
	match act:
		"nehmen":
			var c := shop.compartment(int(target["i"]))
			if str(c["art"]) == StoreGoods.SHOW:
				return "Zum Liefern vormerken"
			return "Geben lassen" if bool(c["bedient"]) else "Nehmen"
		"anziehen":
			return "Anziehen oder ablegen"
		"korb":
			var cart := str(shop.kind.get("koerbe", "")) == StoreCarry.CART
			var taken := not (
				str((shop.customers.get(me, {}) as Dictionary).get("korb", "")).is_empty()
			)
			var name := "Wagen" if cart else "Korb"
			return "%s zurückstellen" % name if taken else "%s nehmen" % name
		"kabine":
			return "Anprobieren"
		"auflegen":
			var art := str(shop.plan["kassen"][target["i"]]["art"])
			return "Ware aufs Band legen" if art == "band" else "Ware zur Kasse legen"
		"scannen":
			return "Nächste Ware scannen"
		"bezahlen":
			return "%s bezahlen" % UiFormat.money(shop.total_of(me))
	return ""


## The ware the put-back key returns: the one looked at if it is carried, else the last one.
static func back_ware(shop: StoreView, target: Dictionary, me: String) -> String:
	var carried := shop.load_of(me)
	var looked := str(ware_of(shop, target).get("id", ""))
	for w: Dictionary in carried:
		if str(w["id"]) == looked:
			return looked
	return str(carried[-1]["id"]) if not carried.is_empty() else ""


static func back_verb(shop: StoreView, target: Dictionary, me: String) -> String:
	var id := back_ware(shop, target, me)
	if id.is_empty():
		return ""
	if (shop.customers[me] as Dictionary)["kasse"] >= 0:
		return "Wieder einpacken"
	return "%s zurücklegen" % (shop.wares[id] as Dictionary)["name"]


## Title, price and details of the tag at [param target]; empty strings without one.
static func tag(
	shop: StoreView, target: Dictionary, me: String, life: Dictionary
) -> PackedStringArray:
	var ware := ware_of(shop, target)
	if ware.is_empty():
		return _place_tag(shop, target, me)
	var i := int(target["i"])
	var info := PackedStringArray()
	var left := shop.goods.left(i)
	if str(shop.compartment(i)["art"]) != StoreGoods.SHOW:
		info.append("noch %d" % left if left > 0 else EMPTY_TEXT)
	else:
		info.append("wird geliefert")
	var have := shop.load_of(me).filter(
		func(w: Dictionary) -> bool: return w.get("id", "") == ware["id"]
	)
	if not have.is_empty():
		info.append("dabei: %d" % have.size())
	var standing := int((life.get("ruf", {}) as Dictionary).get("ansehen", 0))
	if int(ware.get("ansehen", 0)) > standing:
		info.append("ab Ansehen %d" % int(ware["ansehen"]))
	var price := UiFormat.money(int(ware.get("preis", 0)))
	if str(ware.get("art", "")) == KIND_CLOTHES and owns(life, ware):
		price = "gehört dir"
	return [str(ware["name"]), price, " · ".join(info)]


static func _place_tag(shop: StoreView, target: Dictionary, me: String) -> PackedStringArray:
	match str(target.get("art", "")):
		StoreAim.TILL:
			var till: Dictionary = shop.plan["kassen"][target["i"]]
			var title := "Selbstbedienungskasse" if str(till["art"]) == "sb" else "Kasse"
			var sum := shop.total_of(me)
			var price := UiFormat.money(sum) if sum > 0 else ""
			return [title, price, "" if sum > 0 else "Erst Ware aussuchen"]
		StoreAim.CABIN:
			return ["Umkleide", "", "Kleidung mitnehmen und anprobieren"]
	return ["", "", ""]


## The line above the hotbar: how much one carries and what it costs; "" with empty hands.
static func basket(shop: StoreView, me: String) -> String:
	var mine: Dictionary = shop.customers.get(me, {})
	if mine.is_empty():
		return ""
	var count := (mine["stuecke"] as Array).size()
	var where: String = {"korb": "Im Korb", "wagen": "Im Wagen"}.get(
		str(mine["korb"]), "In der Hand"
	)
	if count == 0:
		return "" if str(mine["korb"]).is_empty() else "%s: noch leer" % where
	var pieces := "1 Teil" if count == 1 else "%d Teile" % count
	return "%s: %s · %s" % [where, pieces, UiFormat.money(shop.total_of(me))]
