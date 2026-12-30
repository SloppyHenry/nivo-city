class_name WorkshopLayers
extends RefCounted
## The vinyl layers of a build plan as fields of the workshop: `lage_1` to `lage_3` hold a motif,
## `farbe_<layer>_<1..3>` its colours. In the plan they are one list, `lagen` (`tuning_vinyl.rs`).

const MOST := 3


static func handles(field: String) -> bool:
	return field.begins_with("lage_") or field.begins_with("farbe_")


## The layers and colours to show: all used ones and an empty layer after them.
static func fields(plan: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for layer: int in range(1, MOST + 1):
		out.append("lage_%d" % layer)
		var id := str(value(plan, out[-1]))
		if id.is_empty() and layer > (plan.get("lagen", []) as Array).size():
			break
		for c: int in VinylList.colours(id):
			out.append("farbe_%d_%d" % [layer, c + 1])
	return out


static func value(plan: Dictionary, field: String) -> Variant:
	var parts := field.split("_")
	var l := _layer(plan, int(parts[1]) - 1)
	if parts.size() == 2:
		return str(l.get("motiv", ""))
	var colours: Array = l.get("farben", [])
	var at := int(parts[2]) - 1
	return str(colours[at]) if at < colours.size() else ""


## Another motif starts in its own colours. An emptied layer keeps its place below others until
## the car is bought: there it goes (`umgezogen` in `tuning_vinyl.rs`).
static func with(plan: Dictionary, field: String, to: Variant) -> Dictionary:
	var out := plan.duplicate(true)
	var parts := field.split("_")
	var at := int(parts[1]) - 1
	var layers: Array = out.get("lagen", [])
	out["lagen"] = layers
	if parts.size() == 2:
		if value(plan, field) != to:
			if at >= layers.size():
				layers.append({})
			layers[at] = {"motiv": str(to), "farben": []}
		while not layers.is_empty() and str(layers[-1].get("motiv", "")).is_empty():
			layers.pop_back()
		return out
	if at < layers.size():
		var colours: Array = layers[at].get("farben", [])
		colours.resize(maxi(colours.size(), int(parts[2])))
		colours[int(parts[2]) - 1] = str(to)
		colours = colours.map(func(c: Variant) -> String: return "" if c == null else str(c))
		while not colours.is_empty() and str(colours[-1]).is_empty():
			colours.pop_back()
		layers[at]["farben"] = colours
	return out


static func _layer(plan: Dictionary, at: int) -> Dictionary:
	var layers: Array = plan.get("lagen", [])
	return layers[at] if at < layers.size() else {}
