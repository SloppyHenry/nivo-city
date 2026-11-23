class_name MapBudget
extends RefCounted
## Leistungsbudget (B6): Zahlen aus [MapData] gegen Obergrenzen je Kategorie.
## Herleitung der Grenzen: Konzept MASTERPLAN.md (~75 % bei Neontal) und die
## Stadtzahlen aus B4/B5 (≈ 2 900 Gebäude, ≈ 3 000 Laternen, Straßen ~71 km).
## Da generierte Häuser nur die Szene kennt, übergibt der Aufrufer `generated_count`.

## Obergrenzen (bei Neontal samt Generator etwa 75 % Auslastung).
const MAX_BUILDINGS := 4200
const MAX_PLANTS := 3000
const MAX_LAMPS := 3200
const GREEN_PER_PLANT := 100.0
const METERS_PER_LAMP := 30.0
const WARN_PERCENT := 85.0
const ERROR_PERCENT := 100.0


## Messwerte und Prozentanteile; `gesamt` ist der engste Engpass.
static func measure(map: MapData, generated_count: int = -1) -> Dictionary:
	var buildings := 0
	var plants := 0
	var lamps := 0.0
	if map != null:
		buildings = map.buildings_placed.size() + maxi(generated_count, 0)
		plants = map.greenery_objects.size()
		for area: Dictionary in map.greenery_areas:
			var pts: Array = area.get("points", [])
			plants += int(roundi(_area(pts) / GREEN_PER_PLANT))
		lamps = _street_meters(map) / METERS_PER_LAMP
	var values := {
		"gebaeude": 100.0 * float(buildings) / float(MAX_BUILDINGS),
		"pflanzen": 100.0 * float(plants) / float(MAX_PLANTS),
		"lichter": 100.0 * lamps / float(MAX_LAMPS),
	}
	values["gesamt"] = maxf(values["gebaeude"], maxf(values["pflanzen"], values["lichter"]))
	return {
		"gebaeude": buildings,
		"pflanzen": plants,
		"lichter": roundi(lamps),
		"strassen_m": 0.0 if map == null else _street_meters(map),
		"werte": values,
		"text": text_for(values),
	}


static func _street_meters(map: MapData) -> float:
	var idx := MapGeometry.node_index(map)
	var total := 0.0
	for seg: Dictionary in map.segments:
		if str(seg.get("kind", "")) not in ["strasse", "bruecke"]:
			continue
		var line := MapGeometry.polyline(seg, idx)
		for i: int in line.size() - 1:
			total += line[i].distance_to(line[i + 1])
	return total


static func _area(pts: Array) -> float:
	if pts.size() < 3:
		return 0.0
	var sum := 0.0
	for i: int in pts.size():
		var a: Array = pts[i]
		var b: Array = pts[(i + 1) % pts.size()]
		sum += float(a[0]) * float(b[1]) - float(b[0]) * float(a[1])
	return absf(sum) * 0.5


## Deutscher Text, z. B. "Budget 74 % (Gebäude 61 %, Pflanzen 40 %, Lichter 74 %)".
static func text_for(values: Dictionary) -> String:
	return (
		"Budget %d %% (Gebäude %d %%, Pflanzen %d %%, Lichter %d %%)"
		% [
			roundi(float(values.get("gesamt", 0.0))),
			roundi(float(values.get("gebaeude", 0.0))),
			roundi(float(values.get("pflanzen", 0.0))),
			roundi(float(values.get("lichter", 0.0))),
		]
	)
