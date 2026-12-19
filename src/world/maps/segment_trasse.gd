class_name SegmentTrasse
extends RefCounted
## Stored horizontal alignment of a map segment (`trasse` in `karte.json`):
## [code]{"h": heading, "el": [[turn, len, k0, k1], …]}[/code] from node `a` (see
## [Alignment]). A segment with a valid alignment is built from it; without one (all older
## maps, freehand streets) the polyline counts as drawn. The inner `points` are written as
## samples of the alignment so that the line matches it everywhere.
## A map with this key needs the feature [constant FEATURE] (older games refuse it).

const KEY := "trasse"
## Name in the feature list of the map format (`braucht`).
const FEATURE := "trasse"
## Largest distance between the alignment end and node `b` in m.
const END_TOL := 0.5
## Spacing of the sampled points in m.
const STEP := 2.0
const MAX_ELEMENTS := 5000


## Validation errors of value [param t] (German, empty = fine; null = key missing).
static func errors(t: Variant) -> Array[String]:
	var err: Array[String] = []
	if t == null:
		return err
	if not t is Dictionary:
		err.append("trasse: {h, el} erwartet")
		return err
	var d: Dictionary = t
	var els: Variant = d.get("el")
	if not (d.get("h") is float or d.get("h") is int) or not els is Array:
		err.append("trasse: {h, el} erwartet")
		return err
	if (els as Array).size() > MAX_ELEMENTS:
		err.append("trasse: höchstens %d Elemente" % MAX_ELEMENTS)
		return err
	for e: Variant in els as Array:
		if not e is Array or (e as Array).size() != 4 or not _numbers(e as Array):
			err.append("trasse: [Knick, Länge, k0, k1] erwartet")
			break
		if float(e[1]) < 0.0:
			err.append("trasse: Länge darf nicht negativ sein")
			break
	return err


## Elements as flat array (4 floats each) of a valid value, else empty.
static func elements(t: Variant) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	if not errors(t).is_empty() or t == null:
		return out
	for e: Array in (t as Dictionary)["el"]:
		for k: int in 4:
			out.append(float(e[k]))
	return out


## Points (xz) of segment [param s] from node position [param a] to [param b] if it has a
## usable alignment that ends at [param b]; empty otherwise.
static func line_of(s: Dictionary, a: Vector2, b: Vector2) -> PackedVector2Array:
	var els := elements(s.get(KEY))
	if els.is_empty():
		return PackedVector2Array()
	var h := float((s[KEY] as Dictionary)["h"])
	var pts := Alignment.sample(a, h, els, STEP)
	if pts.size() < 2 or pts[pts.size() - 1].distance_to(b) > END_TOL:
		return PackedVector2Array()
	pts[pts.size() - 1] = b
	return pts


## Value for the map from start heading [param h] and [param els] (4 floats each).
static func value(h: float, els: PackedFloat64Array) -> Dictionary:
	var out: Array = []
	for i: int in range(0, els.size() - 3, 4):
		out.append([els[i], els[i + 1], els[i + 2], els[i + 3]])
	return {"h": h, "el": out}


## Does map dictionary [param d] use alignments (feature [constant FEATURE])?
static func used(d: Dictionary) -> bool:
	var segs: Variant = d.get("segmente", [])
	for s: Variant in segs if segs is Array else []:
		if s is Dictionary and (s as Dictionary).has(KEY):
			return true
	return false


static func _numbers(a: Array) -> bool:
	for v: Variant in a:
		if not (v is float or v is int) or not is_finite(float(v)):
			return false
	return true
