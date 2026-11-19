class_name TerrainHeight
extends GroundHeight
## Berechnetes Berggelände (Kronhöhe, Stadt 2): Plateau, Hang mit Graten und
## Mulden, flacher Talboden an der Vela. Gleiche Formel wie
## `tools/dev/kronhoehe_plan.py`; Werte aus `meta.terrain` des Plans.

## Höhe des Plateaus über NN in Metern.
var top: float = 640.0
## Höhe des Talbodens über NN in Metern.
var valley: float = 210.0
## Radius des ebenen Plateaus (ohne Grat) in Metern.
var r_plateau: float = 380.0
## Radius, an dem der Hang (ohne Grat) das Tal erreicht.
var r_valley: float = 2100.0
## Rundung an Plateaukante und Hangfuß (Anteil der Hanglänge).
var edge: float = 0.2
## Ab hier (x) geht der Hang in den Talboden über, bei [member valley_x1] ganz.
var valley_x0: float = 500.0
## Ende des Übergangs zum Talboden (x).
var valley_x1: float = 1850.0
## Grate: je [Winkel in Grad, Stärke, Breite in Grad]; 0° = Ost, 90° = Süd.
var spurs: Array = []


## Gelände aus `meta.terrain` des Plans unter [path]; ohne Eintrag flach (0 m).
static func for_plan(path: String) -> GroundHeight:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary:
		return GroundHeight.new()
	var t: Dictionary = (raw as Dictionary).get("meta", {}).get("terrain", {})
	if t.is_empty():
		return GroundHeight.new()
	var g := TerrainHeight.new()
	g.top = float(t.get("top", g.top))
	g.valley = float(t.get("valley", g.valley))
	g.r_plateau = float(t.get("r_plateau", g.r_plateau))
	g.r_valley = float(t.get("r_valley", g.r_valley))
	g.edge = float(t.get("edge", g.edge))
	g.valley_x0 = float(t.get("valley_x0", g.valley_x0))
	g.valley_x1 = float(t.get("valley_x1", g.valley_x1))
	g.spurs = t.get("spurs_deg_amp_width", [])
	return g


## Höhe über NN an (x, z) in Metern.
func height_at(x: float, z: float) -> float:
	var a := rad_to_deg(atan2(z, x))
	var re := Vector2(x, z).length() / (1.0 + _spur(a))
	var hh := (top - valley) * _profile((re - r_plateau) / (r_valley - r_plateau))
	var t := clampf((x - valley_x0) / (valley_x1 - valley_x0), 0.0, 1.0)
	return valley + hh * (1.0 - t * t * (3.0 - 2.0 * t))


## Summe der Grate am Winkel [a] (Grad).
func _spur(a: float) -> float:
	var s := 0.0
	for sp: Array in spurs:
		var d := wrapf(a - float(sp[0]) + 180.0, 0.0, 360.0) - 180.0
		s += float(sp[1]) * exp(-pow(d / float(sp[2]), 2.0))
	return s


## 1 oben, 0 im Tal; linear mit gerundeten Enden (Breite [member edge]).
func _profile(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	var k := 1.0 / (1.0 - edge)
	if t < edge:
		return 1.0 - k * t * t / (2.0 * edge)
	if t > 1.0 - edge:
		return k * (1.0 - t) * (1.0 - t) / (2.0 * edge)
	return 1.0 - k * (t - edge / 2.0)
