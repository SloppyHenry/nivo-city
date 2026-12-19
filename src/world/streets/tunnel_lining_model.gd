class_name TunnelLiningModel
extends RefCounted
## Modelled tunnel lining in [constant DIR]: wall cladding `wand` (8 m, with handrail and
## emergency walk), light band `leuchtband`, ceiling `decke_rand` (0.6 m over the walk) +
## `decke_mitte` (2 m) + `decke_pass_1` / `decke_pass_05` across the roadway, and a
## `feuerloescher` every [constant EXTINGUISHER_EVERY] pieces. Exchanging the look means only
## exchanging the files. Origin: tube wall on the roadway, the tunnel room in model −X
## (right wall; the left wall gets the same pieces turned by 180°), along model +Y.

const DIR := "res://resources/models/tunnel/innen/"
const PIECE := 8.0
const RIM := 0.6
const EXTINGUISHER_EVERY := 3


## true if the lining models exist.
static func available() -> bool:
	return ResourceLoader.exists(DIR + "wand.glb")


## Parts along tube [param pts] (already without the portal depths), tube half width
## [param half], roadway half width [param road]: [[file, Transform3D], ...].
static func parts(pts: Array[Vector3], half: float, road: float) -> Array:
	var out: Array = []
	var len := StreetKindCut.length(pts)
	if len < 1.0:
		return out
	var n := maxi(1, roundi(len / PIECE))
	var k := len / (PIECE * float(n))
	var across := _ceiling(road)
	for i: int in n:
		var s := PIECE * k * float(i)
		for side: float in [-1.0, 1.0]:
			for f: String in ["wand", "leuchtband", "decke_rand"]:
				out.append([DIR + f + ".glb", _frame(pts, s, PIECE * k, half, side, k)])
			if i % EXTINGUISHER_EVERY == 1:
				var mid := _frame(pts, s + PIECE * k * 0.5, 0.0, half, side, 1.0)
				out.append([DIR + "feuerloescher.glb", mid])
		var right := _frame(pts, s, 0.0, half, 1.0, k)
		for c: Array in across:
			var t := right.translated_local(Vector3(float(c[1]), 0.0, 0.0))
			out.append([DIR + str(c[0]) + ".glb", t])
	return out


## Frame of a piece starting at station [param s] (length [param len]) on wall
## [param side]; the left wall runs backwards from the piece end. [param k] stretches it.
static func _frame(
	pts: Array[Vector3], s: float, len: float, half: float, side: float, k: float
) -> Transform3D:
	var hit := StreetKindCut.at(pts, s + (len if side < 0.0 else 0.0))
	var d: Vector2 = hit[1]
	var along := Vector3(d.x, 0.0, d.y) * side
	var out_dir := Vector3(-d.y, 0.0, d.x) * side
	var at: Vector3 = (hit[0] as Vector3) + out_dir * half
	return Transform3D(Basis(out_dir, Vector3.UP, -along * k), at)


## Ceiling pieces across the roadway of half width [param road] (right wall frame, x of
## the origin): middle and fitting pieces between the rims.
static func _ceiling(road: float) -> Array:
	var width := snappedf(road * 2.0, 0.5)
	var x := -RIM - width
	var out: Array = []
	var mids := floori(width / 2.0 + 1e-3)
	for i: int in mids:
		out.append(["decke_mitte", x])
		x += 2.0
	var rest := width - 2.0 * float(mids)
	if rest > 0.99:
		out.append(["decke_pass_1", x])
		x += 1.0
		rest -= 1.0
	if rest > 0.49:
		out.append(["decke_pass_05", x])
	return out
