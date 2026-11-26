class_name RoadRules
extends RefCounted
## Regeln des Straßenbaus: Typen (Klassen des Kartenformats), Mindestlänge, Mindestradius je Typ,
## Prüfung einer Linie, Brücke über den Kanal. Rein.

## Straßentypen im Dock: [Klassenname, Beschriftung].
const TYPES: Array = [
	["GRID", "Gitter 8 m"],
	["COLLECTOR", "Sammler 9 m"],
	["BOULEVARD", "Boulevard 22 m"],
	["MAIN", "Haupt 16 m"],
	["LANE", "Gasse 4,5 m"],
	["HIGHWAY", "Autobahn 24 m"],
	["RAMP", "Auffahrt 8 m"],
	["FOOTPATH", "Fußweg 3 m"],
	["GRAVEL", "Schotterweg 3,5 m"],
	["FOREST", "Waldweg 2 m"],
]
## Kürzeste Straße in m.
const MIN_LENGTH := 8.0
## Brückendeck über dem Boden in m (muss über [constant BridgeMesher.MIN_CLEAR] liegen).
const BRIDGE_HEIGHT := 3.0
## Schrittweite der Punkte auf Rampen in m.
const RAMP_STEP := 4.0


## Klassenindex zum Namen.
static func class_index(cls_name: String) -> int:
	return int(StreetPlanData.CLASS_NAMES.get(cls_name, StreetGraph.Class.GRID))


## Prüfung der Linie [line]: {"ok", "reason", "length", "radius"}.
static func check(line: PackedVector2Array, cls_name: String) -> Dictionary:
	var len := RoadCurve.length(line)
	var radius := RoadCurve.min_radius(line)
	var need := StreetRules.min_curve_radius(class_index(cls_name))
	var reason := ""
	if len < MIN_LENGTH:
		reason = "zu kurz (unter %d m)" % int(MIN_LENGTH)
	elif radius < need:
		reason = "Kurve zu eng (unter %d m Radius)" % int(need)
	return {"ok": reason.is_empty(), "reason": reason, "length": len, "radius": radius}


## Längen-Teile der Linie [line] im Rechteck [rect]: Abstände (ab Start) von Ein- und Austritt,
## je [Eintritt, Austritt]; leer, wenn die Linie das Rechteck nicht quert.
static func spans_in(line: PackedVector2Array, rect: Rect2) -> Array:
	var out: Array = []
	var acc := 0.0
	var enter := -1.0
	var inside := false
	for i: int in line.size() - 1:
		var seg_len := line[i].distance_to(line[i + 1])
		var steps := maxi(8, ceili(seg_len / 2.0))
		for k: int in steps + 1:
			var t := float(k) / float(steps)
			var p := line[i].lerp(line[i + 1], t)
			var now := rect.has_point(p)
			if now and not inside:
				enter = acc + seg_len * t
			elif inside and not now:
				out.append([enter, acc + seg_len * t])
			inside = now
		acc += seg_len
	if inside:
		out.append([enter, acc])
	return out


## Brückenprofil: Linie mit Höhen über dem Kanalband [canal] (x0, z0, x1, z1 der Karte).
## Liefert {"line", "ys", "bridge"}; ohne Querung ist "bridge" false und ys leer.
## Zu kurz für die Rampen: {"error": Text}.
static func with_bridge(line: PackedVector2Array, canal: Array, cls_name: String) -> Dictionary:
	if canal.size() != 4:
		return {"line": line, "ys": PackedFloat32Array(), "bridge": false}
	var rect := Rect2(canal[0], canal[1], canal[2] - canal[0], canal[3] - canal[1]).grow(1.0)
	var spans := spans_in(line, rect)
	if spans.is_empty():
		return {"line": line, "ys": PackedFloat32Array(), "bridge": false}
	var limit: float = StreetGrades.MAX_GRADE[class_index(cls_name)]
	var ramp := BRIDGE_HEIGHT / (limit * 0.9)
	var total := RoadCurve.length(line)
	for s: Array in spans:
		if float(s[0]) < ramp + 2.0 or float(s[1]) > total - ramp - 2.0:
			return {"error": "zu kurz für Brücke (Rampen %d m)" % int(ramp)}
	return _profile(line, spans, ramp)


static func _profile(line: PackedVector2Array, spans: Array, ramp: float) -> Dictionary:
	var total := RoadCurve.length(line)
	var cuts := {}
	var s := 0.0
	while s < total:
		cuts[snappedf(s, 0.01)] = true
		s += RAMP_STEP
	cuts[snappedf(total, 0.01)] = true
	for sp: Array in spans:
		cuts[snappedf(float(sp[0]), 0.01)] = true
		cuts[snappedf(float(sp[1]), 0.01)] = true
	var keys := cuts.keys()
	keys.sort()
	var pts := PackedVector2Array()
	var ys := PackedFloat32Array()
	for k: float in keys:
		pts.append(_point_at(line, k))
		ys.append(_height(k, spans, ramp))
	return {"line": pts, "ys": ys, "bridge": true}


static func _height(s: float, spans: Array, ramp: float) -> float:
	var best := 0.0
	for sp: Array in spans:
		var d := maxf(0.0, maxf(float(sp[0]) - s, s - float(sp[1])))
		best = maxf(best, clampf(1.0 - d / ramp, 0.0, 1.0))
	return best * BRIDGE_HEIGHT


static func _point_at(line: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for i: int in line.size() - 1:
		var l := line[i].distance_to(line[i + 1])
		if acc + l >= s and l > 1e-9:
			return line[i].lerp(line[i + 1], (s - acc) / l)
		acc += l
	return line[line.size() - 1]
