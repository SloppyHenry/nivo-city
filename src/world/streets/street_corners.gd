class_name StreetCorners
extends RefCounted
## Gehweg-Ecken an Kreuzungen: Gehweg-Ribbons enden dort, wo ihr Band frei von
## den Bändern (Fahrbahn + Gehweg) aller Nachbararme ist ("sw_pull"). Die Lücke
## dazwischen füllen Eckpolygone ("sw_polys") = Gehwegbänder minus Fahrbahnen,
## minus Kreuzungsfläche, minus Gehweg-Ribbons. Entlang der Eck-Kanten zur
## Fahrbahn liegt der Kantstein ("sw_curbs": [p0, p1, Richtung ins Gehweginnere]).

## Breite des Kantsteins in m (wie die Kantstein-Ribbons).
const CURB_WIDTH := 0.3
## Prüfabstand neben einer Kante beim Asphalt-Test in m.
const PROBE := 0.05


## Ergänzt [jd] (Ergebnis von [method StreetJunction.junction_data]) je Knoten
## um "sw_pull" (Kante -> Länge), "sw_polys" und "sw_curbs".
static func add_to(graph: StreetGraph, jd: Dictionary) -> void:
	for n: int in jd:
		var c := Vector2(graph.nodes[n].x, graph.nodes[n].z)
		var arms := StreetJunction.arms_of(graph, n)
		var sw_pull := {}
		for arm: Dictionary in arms:
			var p: float = jd[n]["pull"].get(arm["i"], 0.0)
			var cap := maxf(p, float(arm["len"]) * StreetJunction.MAX_PULL_SHARE)
			for other: Dictionary in arms:
				if other["i"] != arm["i"]:
					var o := StreetJunction.overlap_pull(
						arm["dir"], arm["band"], other["dir"], other["band"]
					)
					p = maxf(p, minf(o, cap))
			sw_pull[arm["i"]] = p
		jd[n]["sw_pull"] = sw_pull
		var asphalt := _asphalt(c, arms, jd[n]["polys"])
		var polys := _corner_polys(c, arms, sw_pull, asphalt)
		jd[n]["sw_polys"] = polys
		jd[n]["sw_curbs"] = _curbs(polys, asphalt)


## Asphalt am Knoten: Halbstreifen aller Arme ab Knotenmitte plus Kreuzungsfläche.
static func _asphalt(c: Vector2, arms: Array, junction_polys: Array) -> Array:
	var out: Array = junction_polys.duplicate()
	for arm: Dictionary in arms:
		out.append(StreetJunction.rect(c, arm["dir"], 0.0, _reach(arm), arm["half"]))
	return out


## Wie weit Fahrbahn/Gehweg eines Arms reichen (Kantenlänge, max. STRIP_LEN):
## kurze Stummel dürfen die Ecken der Nachbararme nicht wegschneiden.
static func _reach(arm: Dictionary) -> float:
	return minf(float(arm["len"]), StreetJunction.STRIP_LEN)


static func _corner_polys(c: Vector2, arms: Array, sw_pull: Dictionary, asphalt: Array) -> Array:
	var cutters: Array = asphalt.duplicate()
	for arm: Dictionary in arms:
		var s0: float = sw_pull[arm["i"]]
		cutters.append(StreetJunction.rect(c, arm["dir"], s0, maxf(s0, _reach(arm)), arm["band"]))
	var parts: Array = []
	for arm: Dictionary in arms:
		var cur: Array = [StreetJunction.rect(c, arm["dir"], 0.0, sw_pull[arm["i"]], arm["band"])]
		for cutter: PackedVector2Array in cutters:
			cur = _subtract(cur, cutter)
		parts.append_array(cur)
	return StreetJunction.union_polys(parts)


## Kanten der Eckpolygone, die an Asphalt grenzen: dort liegt der Kantstein.
static func _curbs(polys: Array, asphalt: Array) -> Array:
	var out: Array = []
	for poly: PackedVector2Array in polys:
		for k: int in poly.size():
			var p0 := poly[k]
			var p1 := poly[(k + 1) % poly.size()]
			if p0.distance_to(p1) < 1e-3:
				continue
			var nrm := (p1 - p0).normalized().orthogonal()
			var mid := (p0 + p1) * 0.5
			if _in_any(mid + nrm * PROBE, asphalt) and not _in_any(mid - nrm * PROBE, asphalt):
				out.append([p0, p1, -nrm])
			elif _in_any(mid - nrm * PROBE, asphalt) and not _in_any(mid + nrm * PROBE, asphalt):
				out.append([p0, p1, nrm])
	return out


static func _in_any(p: Vector2, polys: Array) -> bool:
	for poly: PackedVector2Array in polys:
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
	return false


static func _subtract(parts: Array, cutter: PackedVector2Array) -> Array:
	var out: Array = []
	for part: PackedVector2Array in parts:
		out.append_array(Geometry2D.clip_polygons(part, cutter))
	return out
