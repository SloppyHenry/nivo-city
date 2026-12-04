class_name IndustryFence
extends RefCounted
## Zaun um Industriebetriebe (P6): Stabgitter auf der Grundstücksgrenze
## (Blockkante, leicht auf den Gehweg), Pfosten alle [constant POST_STEP] m,
## Neon-Handlauf oben. Je Betrieb ein Werkstor (`industrie/werkstor`) an der
## längsten freien Kante; dort bleibt der Zaun offen. Rein; das Netz baut [IndustryFenceMesh].

const GATE := "industrie/werkstor"
const OUTSET := 0.5
const HEIGHT := 2.4
const POST_STEP := 3.0
const POST := 0.12
## Kleinere Restflächen bekommen keinen Zaun (m²).
const MIN_LOT := 1500.0
## Schritt, in dem entlang einer Kante (von der Mitte aus) ein Torplatz gesucht wird (m).
const GATE_STEP := 4.0


## Ein Werkstor je Betriebsfläche in [lots], frei von [taken]; [gate]: Grundriss
## des Tors. Läuft vor den Gebäuden, damit die Einfahrt frei bleibt.
static func plan_gates(
	lots: Array[PackedVector2Array], taken: Array[PackedVector2Array], gate: Rect2
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var grid := FootprintGrid.new()
	grid.add_all(taken)
	for poly: PackedVector2Array in lots:
		var ring := _outset(poly)
		if ring.size() < 3:
			continue
		var g := _place_gate(ring, grid, gate)
		if g != null:
			out.append(g)
	return out


## Zaunlinien um [lots], offen an den [gates] (Breite aus [gate]).
static func lines(
	lots: Array[PackedVector2Array], gates: Array[GlbPlacement], gate: Rect2
) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for poly: PackedVector2Array in lots:
		var ring := _outset(poly)
		if ring.size() < 3:
			continue
		var parts: Array[PackedVector2Array] = [_closed(ring)]
		for g: GlbPlacement in gates:
			var c := _center(g)
			if Geometry2D.is_point_in_polygon(c, ring):
				var cut: Array[PackedVector2Array] = []
				for part: PackedVector2Array in parts:
					cut.append_array(_cut(part, c, gate.size.x * 0.5))
				parts = cut
		out.append_array(parts)
	return out


static func _outset(poly: PackedVector2Array) -> PackedVector2Array:
	var area := 0.0
	for i: int in poly.size():
		area += poly[i].cross(poly[(i + 1) % poly.size()]) * 0.5
	if absf(area) < MIN_LOT:
		return PackedVector2Array()
	var out := Geometry2D.offset_polygon(poly, OUTSET, Geometry2D.JOIN_MITER)
	return out[0] if out.size() == 1 else PackedVector2Array()


static func _closed(ring: PackedVector2Array) -> PackedVector2Array:
	var line := ring.duplicate()
	line.append(ring[0])
	return line


## Tor an der längsten Kante, deren Stelle frei ist; Front nach außen.
static func _place_gate(ring: PackedVector2Array, taken: FootprintGrid, r: Rect2) -> GlbPlacement:
	var order: Array = range(ring.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _len(ring, a) > _len(ring, b))
	for i: int in order:
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if a.distance_to(b) < r.size.x + 6.0:
			break
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x)
		if Geometry2D.is_point_in_polygon(a.lerp(b, 0.5) + n, ring):
			n = -n
		var room := (a.distance_to(b) - r.size.x) * 0.5 - 2.0
		for k: int in int(room / GATE_STEP) * 2 + 1:
			var s := ((k + 1) / 2) * GATE_STEP * (1.0 if k % 2 == 0 else -1.0)
			var c := a.lerp(b, 0.5) + d * s - n * (r.size.y * 0.5 + OUTSET + 0.1)
			var p := _gate_at(c, n, r)
			if not taken.overlaps(p.footprint):
				return p
	return null


static func _gate_at(c: Vector2, forward: Vector2, r: Rect2) -> GlbPlacement:
	var right := Vector2(-forward.y, forward.x)
	var origin := c - right * r.get_center().x + forward * r.get_center().y
	var p := GlbPlacement.new()
	p.group = GATE.get_slice("/", 0)
	p.model = GATE.get_slice("/", 1)
	p.transform = GlbPlacement.frame(origin, right, forward, 0.0)
	p.footprint = GlbPlacement.polygon_to_world(
		p.transform, BlockBuildingPlanner.rect_to_blender(r)
	)
	p.area_name = "INDUSTRIE"
	return p


static func _center(p: GlbPlacement) -> Vector2:
	var c := Vector2.ZERO
	for v: Vector2 in p.footprint:
		c += v / p.footprint.size()
	return c


static func _len(ring: PackedVector2Array, i: int) -> float:
	return ring[i].distance_to(ring[(i + 1) % ring.size()])


## Schneidet aus der Linie alles näher als [half] an [c] (Lücke fürs Tor).
static func _cut(line: PackedVector2Array, c: Vector2, half: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var cur := PackedVector2Array()
	for i: int in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var steps := maxi(1, ceili(a.distance_to(b) / 1.0))
		for k: int in steps + 1:
			var v := a.lerp(b, float(k) / steps)
			if v.distance_to(c) < half + 1.0:
				if cur.size() >= 2:
					out.append(cur)
				cur = PackedVector2Array()
			elif cur.is_empty() or cur[cur.size() - 1] != v:
				cur.append(v)
	if cur.size() >= 2:
		out.append(cur)
	if out.size() >= 2 and out[0][0] == out[out.size() - 1][out[out.size() - 1].size() - 1]:
		var last: PackedVector2Array = out.pop_back()
		last.append_array(out[0].slice(1))
		out[0] = last
	return out
