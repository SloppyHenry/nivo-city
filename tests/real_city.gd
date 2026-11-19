class_name TestRealCity
extends RefCounted
## Gemeinsamer Zwischenspeicher für Tests mit der echten Stadt: `plan_all`
## dauert lange und läuft so nur einmal je Testlauf.

static var _placements: Array[GlbPlacement] = []


static func placements() -> Array[GlbPlacement]:
	if _placements.is_empty():
		_placements = CityBuildings.plan_all(CityBuildings.PLAN)
	return _placements
