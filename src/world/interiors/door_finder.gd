class_name DoorFinder
extends RefCounted
## Sucht Türöffnungen in einer Außenhülle (GI.4). Schneidet die Hülle in rund
## 1,1 m Höhe (Mitte zwischen Voxelgrenzen) zu Strecken in xz und schießt von jeder Seite Strahlen
## nach innen. Wo die Strahlen deutlich tiefer kommen als an der
## Fassade, liegt eine Öffnung von Türbreite. Werkzeug für die Daten, nicht
## für das laufende Spiel (die Türen stehen in `innenraeume.json`).

## Mitte zwischen Voxelgrenzen (0,25 m), sonst trifft der Schnitt nur Kanten.
const HEIGHTS: Array[float] = [1.125]
const STEP := 0.125
## So viel tiefer als die Fassade gilt als offen (m).
const DEPTH_GAIN := 0.6
const MIN_WIDTH := 0.75
const MAX_WIDTH := 4.0
## Seiten: Strahlrichtung nach innen (xz).
const SIDES: Array[Vector2] = [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]


## Öffnungen als [{"x", "z", "breite", "richtung": [dx, dz]}], richtung nach außen.
static func find(mesh: Mesh) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if mesh == null:
		return out
	var box := mesh.get_aabb()
	var cuts: Array[PackedVector2Array] = []
	for h: float in HEIGHTS:
		cuts.append(section(mesh, h))
	for dir: Vector2 in SIDES:
		out.append_array(_side(cuts, box, dir))
	return out


## Schnitt der Dreiecke mit der Ebene y = [h]: Strecken als Punktpaare (xz).
static func section(mesh: Mesh, h: float) -> PackedVector2Array:
	var segs := PackedVector2Array()
	for s: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx = PackedInt32Array(range(verts.size()))
		for t: int in range(0, idx.size() - 2, 3):
			_cut(verts[idx[t]], verts[idx[t + 1]], verts[idx[t + 2]], h, segs)
	return segs


static func _cut(a: Vector3, b: Vector3, c: Vector3, h: float, segs: PackedVector2Array) -> void:
	var pts := PackedVector2Array()
	for e: Array in [[a, b], [b, c], [c, a]]:
		var p: Vector3 = e[0]
		var q: Vector3 = e[1]
		if (p.y - h) * (q.y - h) < 0.0:
			var t := (h - p.y) / (q.y - p.y)
			pts.append(Vector2(lerpf(p.x, q.x, t), lerpf(p.z, q.z, t)))
	if pts.size() == 2:
		segs.append(pts[0])
		segs.append(pts[1])


## Öffnungen einer Seite: Tiefenprofil der Strahlen, Ausreißer nach innen.
static func _side(cuts: Array[PackedVector2Array], box: AABB, dir: Vector2) -> Array[Dictionary]:
	var across := Vector2(-dir.y, dir.x).abs()
	var lo := box.position.x if across.x > 0.5 else box.position.z
	var hi := lo + (box.size.x if across.x > 0.5 else box.size.z)
	var start := _start_line(box, dir)
	var reach := (box.size.z if across.x > 0.5 else box.size.x) + 2.0
	var depths := PackedFloat32Array()
	var us := PackedFloat32Array()
	var u := lo + STEP * 0.5
	while u < hi:
		var origin := start + across * u
		var d := reach
		for cut: PackedVector2Array in cuts:
			d = minf(d, _first_hit(cut, origin, dir, reach))
		depths.append(d)
		us.append(u)
		u += STEP
	return _openings(depths, us, start, across, dir)


## Punkt auf der Startlinie außerhalb der Box (die Querkoordinate wird addiert).
static func _start_line(box: AABB, dir: Vector2) -> Vector2:
	var p := Vector2.ZERO
	if dir.y > 0.5:
		p.y = box.position.z - 1.0
	elif dir.y < -0.5:
		p.y = box.end.z + 1.0
	elif dir.x > 0.5:
		p.x = box.position.x - 1.0
	else:
		p.x = box.end.x + 1.0
	return p


static func _first_hit(segs: PackedVector2Array, o: Vector2, d: Vector2, reach: float) -> float:
	var best := reach
	for i: int in range(0, segs.size() - 1, 2):
		var p := segs[i]
		var e := segs[i + 1] - p
		var den := d.cross(e)
		if absf(den) < 1e-6:
			continue
		var t := (p - o).cross(e) / den
		var s := (p - o).cross(d) / den
		if t > 0.0 and t < best and s >= 0.0 and s <= 1.0:
			best = t
	return best


## Abschnitte ohne Tiefensprung; eine Öffnung liegt tiefer als die Fassade
## (unteres Viertel der Tiefen) und als beide Nachbarn und hat Türbreite.
static func _openings(
	depths: PackedFloat32Array,
	us: PackedFloat32Array,
	start: Vector2,
	across: Vector2,
	dir: Vector2
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sorted := depths.duplicate()
	sorted.sort()
	var facade := sorted[sorted.size() / 4] if not sorted.is_empty() else 0.0
	var runs := _runs(depths)
	for r: int in range(1, runs.size() - 1):
		var a: Vector2i = runs[r]
		var d := _min_depth(depths, a)
		var left := depths[a.x - 1]
		var right := depths[a.y]
		var width := float(a.y - a.x) * STEP
		if width < MIN_WIDTH or width > MAX_WIDTH or d < facade + DEPTH_GAIN:
			continue
		if d < left + DEPTH_GAIN or d < right + DEPTH_GAIN:
			continue
		var mid := (us[a.x] + us[a.y - 1]) * 0.5
		var p := start + across * mid + dir * minf(left, right)
		out.append({"x": p.x, "z": p.y, "breite": width, "richtung": [-dir.x, -dir.y]})
	return out


## Abschnitte [von, bis), getrennt an Tiefensprüngen über DEPTH_GAIN.
static func _runs(depths: PackedFloat32Array) -> Array[Vector2i]:
	var runs: Array[Vector2i] = []
	var i := 0
	while i < depths.size():
		var j := i + 1
		while j < depths.size() and absf(depths[j] - depths[j - 1]) < DEPTH_GAIN:
			j += 1
		runs.append(Vector2i(i, j))
		i = j
	return runs


static func _min_depth(depths: PackedFloat32Array, a: Vector2i) -> float:
	var d := INF
	for k: int in range(a.x, a.y):
		d = minf(d, depths[k])
	return d
