class_name KitLamps
extends RefCounted
## Real light for the park lanterns among the city's planted parts ([member CityBuildings.kit]):
## they join the street lamps' [LightBudget], so they cost no lights of their own.

const LAMPS: Array[String] = ["props/parklaterne", "props/parklaterne_neon"]
## Height of the lantern's bulb (m), `lichthoehe_m` of the model.
const HEIGHT := 3.05


static func points(kit: Array[GlbPlacement]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p: GlbPlacement in kit:
		if LAMPS.has(p.group + "/" + p.model):
			out.append(p.transform.origin)
	return out


static func light(budget: LightBudget, kit: Array[GlbPlacement]) -> void:
	var at := points(kit)
	if budget == null or at.is_empty():
		return
	var colors: Array[Color] = []
	colors.resize(at.size())
	colors.fill(NeonPalette.LAMP_WARM)
	budget.add_sources(at, colors, HEIGHT)
