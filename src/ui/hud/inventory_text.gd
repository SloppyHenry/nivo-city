class_name InventoryText
extends RefCounted
## The lines of [InventoryPanel] as text: things, estates, vehicles, money.


static func items(list: Array, cursor: int = 0) -> Array:
	var out := []
	for i: int in list.size():
		var entry := list[i] as Dictionary
		var mark := "▸ " if i == cursor else "  "
		var title := str(entry.get("name", entry.get("id", "?")))
		var price := int(entry.get("preis", 0))
		var suffix := " · %s" % UiFormat.money(price) if price > 0 else ""
		out.append("%s%2d × %s%s" % [mark, int(entry.get("anzahl", 0)), title, suffix])
	return out


static func estates(list: Array) -> Array:
	var out := []
	if not list.is_empty():
		out.append("%d Immobilie(n)" % list.size())
	for item: Variant in list:
		var entry := item as Dictionary
		var spot := "x %d · z %d" % [int(entry.get("x", 0)), int(entry.get("z", 0))]
		out.append("%s  (%s)" % [label(entry.get("typ", "?")), spot])
	return out


static func vehicles(list: Array) -> Array:
	var out := []
	for item: Variant in list:
		var entry := item as Dictionary
		var car := WorkshopCars.name_of(StringName(str(entry.get("modell", "?"))))
		var line := "%s · %s" % [label(entry.get("typ", "?")), car]
		if int(entry.get("akku_max", 0)) > 0:
			line += " · Akku %d %%" % int(entry.get("akku", 0))
		out.append(line)
	return out


static func money(life: Dictionary, cash: int, bank: int) -> Array:
	var ruf: Dictionary = life.get("ruf", {})
	return [
		"Bargeld %s" % UiFormat.money(cash),
		"Konto   %s" % UiFormat.money(bank),
		UiFormat.reputation(int(ruf.get("ansehen", 0)), int(ruf.get("strassenruf", 0))),
	]


static func label(raw: Variant) -> String:
	return str(raw).replace("_", " ").capitalize()
