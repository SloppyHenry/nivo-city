class_name StreetCurves
extends RefCounted
## Kurvenregeln für Polylinien (xz, y wird mitgeführt): gerade Zuläufe an
## Kreuzungen und Rundung aller Knickpunkte mit dem Klassen-Mindestradius
## ([StreetRules.min_curve_radius]) als quadratische Bézier-Bögen.

## Länge (m), über die die Zulaufrichtung gemessen wird (ein gezeichneter
## Strich pendelt auf der ersten Teilstrecke oft um Zentimeter).
const AIM_LEN := 4.0
## Weicht die Sehne bis zum Zulaufende höchstens so weit (Grad) von dieser
## Richtung ab, folgt der Zulauf der Sehne und bleibt auf einer flachen Kurve.
const CHORD_MAX_DEG := 12.0


## Ersetzt die ersten/letzten [lead_a]/[lead_b] m der Polylinie durch einen
## geraden Zulauf entlang der Endtangente und blendet ihn über
## [constant StreetRules.BLEND_LEN] mit einer kubischen Kurve in den Verlauf
## ein (tangentenstetig). Zu kurze Kanten bleiben unverändert.
static func straighten(pts: Array[Vector3], lead_a: float, lead_b: float) -> Array[Vector3]:
	var len := StreetMesher.path_length(pts)
	var room := len - lead_a - lead_b
	if pts.size() < 3 or room < 2.0 * StreetRules.END_CLEAR + 2.0:
		return pts
	var blend := minf(StreetRules.BLEND_LEN, room * 0.4)
	var head := _head(pts, lead_a, blend)
	var rev: Array[Vector3] = pts.duplicate()
	rev.reverse()
	var tail := _head(rev, lead_b, blend)
	var out: Array[Vector3] = head["points"].duplicate()
	var lo: float = head["end_arc"] + StreetRules.END_CLEAR
	var hi: float = len - float(tail["end_arc"]) - StreetRules.END_CLEAR
	var acc := 0.0
	for j: int in range(1, pts.size() - 1):
		acc += _flat(pts[j - 1], pts[j])
		if acc > lo and acc < hi:
			out.append(pts[j])
	var back: Array[Vector3] = tail["points"].duplicate()
	back.reverse()
	out.append_array(back)
	return out


## Anfang der Polylinie: Knoten, Zulaufpunkt im Abstand [lead] und Blendkurve
## bis zum Verlaufspunkt bei [lead] + [blend]. Ohne Zulauf nur der Knoten.
static func _head(pts: Array[Vector3], lead: float, blend: float) -> Dictionary:
	if lead <= 0.0:
		return {"points": [pts[0]] as Array[Vector3], "end_arc": 0.0}
	var d := _lead_dir(pts, lead)
	var y: float = StreetMesher.point_at(pts, lead)[0].y
	var p0 := Vector3(pts[0].x + d.x * lead, y, pts[0].z + d.y * lead)
	var out: Array[Vector3] = [pts[0], p0]
	if blend < 4.0:
		return {"points": out, "end_arc": lead}
	var target: Array = StreetMesher.point_at(pts, lead + blend)
	var p3: Vector3 = target[0]
	var t3: Vector2 = target[1]
	var k := Vector2(p3.x - p0.x, p3.z - p0.z).length() / 3.0
	var c1 := Vector3(p0.x + d.x * k, p0.y, p0.z + d.y * k)
	var c2 := Vector3(p3.x - t3.x * k, p3.y, p3.z - t3.y * k)
	# Dicht abtasten (alle BLEND_STEP m): die Blendkurve ersetzt die Punkte des
	# gezeichneten Bogens, sonst wird aus einer Kurve ein grober Polygonzug.
	var n := maxi(3, ceili(k * 3.0 / StreetRules.BLEND_STEP))
	for s: int in range(1, n + 1):
		var u := float(s) / n
		var w := 1.0 - u
		out.append(
			p0 * (w * w * w) + c1 * (3.0 * w * w * u) + c2 * (3.0 * w * u * u) + p3 * (u * u * u)
		)
	return {"points": out, "end_arc": lead + blend}


## Richtung des geraden Zulaufs. Lange erste Teilstrecke (generierte Straße):
## ihre Richtung. Dicht gezeichnete Linie: Sehne bis [lead], wenn sie nah an
## der Richtung über die ersten AIM_LEN m liegt, sonst diese Richtung.
static func _lead_dir(pts: Array[Vector3], lead: float) -> Vector2:
	if _flat(pts[0], pts[1]) >= AIM_LEN:
		return _dir(pts[0], pts[1])
	var aim := _dir(pts[0], StreetMesher.point_at(pts, minf(lead, AIM_LEN))[0])
	var chord := _dir(pts[0], StreetMesher.point_at(pts, lead)[0])
	if absf(rad_to_deg(aim.angle_to(chord))) <= CHORD_MAX_DEG:
		return chord
	return aim


## Rundet alle Knickpunkte. Je Knick verbraucht der Bogen höchstens
## [ROUND_MAX_SHARE] der angrenzenden Segmente; die Zuläufe ([protect_a] /
## [protect_b] m am Anfang/Ende) bleiben gerade.
static func round_corners(
	pts: Array[Vector3], cls: int, protect_a: float, protect_b: float
) -> Array[Vector3]:
	if pts.size() < 3:
		return pts
	pts = simplify(pts, 0.03)
	if pts.size() < 3:
		return pts
	var r_min := StreetRules.min_curve_radius(cls)
	var out: Array[Vector3] = [pts[0]]
	var last := pts.size() - 1
	for j: int in range(1, last):
		var d0 := _dir(pts[j - 1], pts[j])
		var d1 := _dir(pts[j], pts[j + 1])
		var turn := absf(d0.angle_to(d1))
		if turn < deg_to_rad(StreetRules.ROUND_MIN_DEG):
			out.append(pts[j])
			continue
		var l0 := _flat(pts[j - 1], pts[j])
		var l1 := _flat(pts[j], pts[j + 1])
		var av0 := l0 * StreetRules.ROUND_MAX_SHARE
		if j == 1 and protect_a > 0.0:
			av0 = maxf(0.0, l0 - protect_a)
		var av1 := l1 * StreetRules.ROUND_MAX_SHARE
		if j == last - 1 and protect_b > 0.0:
			av1 = maxf(0.0, l1 - protect_b)
		var t := minf(minf(av0, av1), r_min * StreetRules.BEZIER_K * tan(turn * 0.5))
		var ya := lerpf(pts[j].y, pts[j - 1].y, minf(1.0, t / maxf(l0, 1e-6)))
		var yc := lerpf(pts[j].y, pts[j + 1].y, minf(1.0, t / maxf(l1, 1e-6)))
		_bezier(out, pts[j], Vector4(d0.x, d0.y, d1.x, d1.y), Vector3(t, ya, yc), turn)
	out.append(pts[last])
	return out


## Douglas-Peucker: entfernt Punkte, die weniger als [eps] m (3D) von der
## Verbindung ihrer Nachbarn abweichen; Geraden werden so zu langen Segmenten.
static func simplify(pts: Array[Vector3], eps: float) -> Array[Vector3]:
	if pts.size() < 3:
		return pts
	var keep := PackedByteArray()
	keep.resize(pts.size())
	keep[0] = 1
	keep[pts.size() - 1] = 1
	_dp(pts, 0, pts.size() - 1, eps, keep)
	var out: Array[Vector3] = []
	for j: int in pts.size():
		if keep[j] == 1:
			out.append(pts[j])
	return out


static func _dp(pts: Array[Vector3], i: int, j: int, eps: float, keep: PackedByteArray) -> void:
	var worst := 0.0
	var at := -1
	for k: int in range(i + 1, j):
		var d := _seg_dist(pts[k], pts[i], pts[j])
		if d > worst:
			worst = d
			at = k
	if at >= 0 and worst > eps:
		keep[at] = 1
		_dp(pts, i, at, eps, keep)
		_dp(pts, at, j, eps, keep)


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := (
		0.0
		if ab.length_squared() < 1e-12
		else clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	)
	return p.distance_to(a + ab * t)


## Quadratischer Bogen um den Knick [p]: von p - d0·t über Kontrollpunkt p nach p + d1·t.
static func _bezier(out: Array[Vector3], p: Vector3, d: Vector4, tyy: Vector3, turn: float) -> void:
	var t := tyy.x
	if t < 0.05:
		out.append(p)
		return
	# Höhe der Bogenenden entlang der Nachbarsegmente: keine Höhentreppe im Bogen
	var a := Vector3(p.x - d.x * t, tyy.y, p.z - d.y * t)
	var c := Vector3(p.x + d.z * t, tyy.z, p.z + d.w * t)
	var mid := Vector3(p.x, (tyy.y + tyy.z) * 0.5, p.z)
	var n := maxi(2, ceili(turn / deg_to_rad(StreetRules.CURVE_STEP_DEG)))
	for k: int in n + 1:
		var u := float(k) / n
		out.append(a * ((1.0 - u) * (1.0 - u)) + mid * (2.0 * u * (1.0 - u)) + c * (u * u))


static func _dir(a: Vector3, b: Vector3) -> Vector2:
	var d := Vector2(b.x - a.x, b.z - a.z)
	return d.normalized() if d.length_squared() > 1e-12 else Vector2(1, 0)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()
