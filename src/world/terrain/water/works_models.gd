class_name WorksModels
extends RefCounted
## Modelled parts of the water structures in [constant DIR]: line pieces `mauer_8`, `kai_8`,
## `staumauer_8` (8 m, stretched a little so whole pieces fill a line), the dam road
## `staumauer_strasse_8`, the overflow `ueberlauf` (6 m, in the middle of a dam), bollards
## `poller` and quay stairs `treppe_kai`. Exchanging the look means exchanging the files.
## Line pieces: origin in the middle of the crest edge on the water side, model +X landwards,
## length along model Z. Each part is [file, Transform3D, free end (hide the kink flap)].

const DIR := "res://resources/models/wasserbau/"
## Native length of the overflow in m.
const OVERFLOW := 6.0
## Waterfall anchors of the overflow (root extra `wasserfall_json`), used if the import has none:
## sill below the crest, half width of the chute, top and foot of the fall (model x).
const FALL := {"schwelle_z": -1.5, "rinne_y": [-2.0, 2.0], "oben_x": 7.2, "unten_x": 17.175}
## Height of the overflow from crest to foot in m.
const DAM_H := 30.0
## Parts sit this much above the crest height so they win against the terrain filled up to it.
const LIFT := 0.04


## File of part [param name] if it exists, else "".
static func path(name: String) -> String:
	var p := DIR + name + ".glb"
	return p if ResourceLoader.exists(p) else ""


## Pieces of a shore wall, quay or basin [param w] with bollards and one stair per quay;
## empty if the piece model is missing.
static func wall(w: Dictionary) -> Array:
	var kind := "mauer" if str(w["art"]) == "mauer" else "kai"
	var piece := path(kind + "_8")
	if piece.is_empty():
		return []
	var out: Array = []
	var pts: PackedVector2Array = w["punkte"]
	var closed := str(w["art"]) == "becken"
	var open: PackedByteArray = w.get("offen", PackedByteArray())
	var y := float(w["krone"]) - TerrainMesh.SINK
	var segs := pts.size() if closed else pts.size() - 1
	var shut := func(i: int) -> bool:
		if not closed and (i < 0 or i >= segs):
			return false
		var j := posmod(i, segs)
		return not (j < open.size() and open[j])
	var longest := -1
	for i: int in segs:
		if not shut.call(i):
			continue
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var land := -WorksMesh.water_dir(w, a, b)
		var ends := Vector2i(int(not shut.call(i - 1)), int(not shut.call(i + 1)))
		_line(out, piece, a, b, land, y, ends)
		if kind == "kai":
			_bollards(out, a, b, land, y)
			if longest < 0 or a.distance_to(b) > _seg_len(pts, longest):
				longest = i
	if longest >= 0 and not path("treppe_kai").is_empty():
		var a := pts[longest]
		var b := pts[(longest + 1) % pts.size()]
		var land := -WorksMesh.water_dir(w, a, b)
		out.append([path("treppe_kai"), _frame((a + b) * 0.5, y, land, 1.0), false])
	return out


## Foot of the stairs of quay or basin [param w] (middle of its longest closed side, like
## [method wall] places them), or null for walls and quays without a closed side.
static func stairs_at(w: Dictionary) -> Variant:
	if str(w.get("art", "")) not in ["kai", "becken"]:
		return null
	var pts: PackedVector2Array = w["punkte"]
	var closed := str(w["art"]) == "becken"
	var open: PackedByteArray = w.get("offen", PackedByteArray())
	var segs := pts.size() if closed else pts.size() - 1
	var best := -1
	for i: int in segs:
		if i < open.size() and open[i]:
			continue
		if best < 0 or _seg_len(pts, i) > _seg_len(pts, best):
			best = i
	if best < 0:
		return null
	return (pts[best] + pts[(best + 1) % pts.size()]) * 0.5


## Dam [param w]: pieces with an overflow in the middle and the road on every piece if wanted.
## [param down] points from the lake to the air side. Empty if the dam model is missing.
static func dam(w: Dictionary, f: HeightField, down: Vector2) -> Array:
	var piece := path("staumauer_8")
	if piece.is_empty():
		return []
	var out: Array = []
	var pts: PackedVector2Array = w["punkte"]
	var y := float(w["krone"]) - TerrainMesh.SINK
	var a := pts[0] - down * WorksMesh.DAM_TOP * 0.5
	var b := pts[1] - down * WorksMesh.DAM_TOP * 0.5
	var spill := path("ueberlauf")
	var len := a.distance_to(b)
	if spill.is_empty() or len < OVERFLOW + 2.0 * WorksMesh.PIECE:
		_line(out, piece, a, b, down, y, Vector2i.ONE, f)
	else:
		var d := (b - a) / len
		var m1 := a + d * (len - OVERFLOW) * 0.5
		var m2 := m1 + d * OVERFLOW
		_line(out, piece, a, m1, down, y, Vector2i(1, 0), f)
		out.append([spill, _frame((m1 + m2) * 0.5, y, down, 1.0), false])
		_line(out, piece, m2, b, down, y, Vector2i(0, 1), f)
	if bool(w.get("strasse", false)) and not path("staumauer_strasse_8").is_empty():
		var road: Array = []
		for p: Array in out:
			if p[0] == piece:
				road.append([path("staumauer_strasse_8"), p[1], false])
		out.append_array(road)
	return out


## Lip and foot (world xz) and lip height of the overflow fall of dam [param w], following the
## overflow's anchors down to the ground of [param f]: [lip, foot, half width, lip y, foot y].
static func fall(w: Dictionary, f: HeightField, down: Vector2, anchors: Dictionary) -> Array:
	var pts: PackedVector2Array = w["punkte"]
	var edge := (pts[0] + pts[1]) * 0.5 - down * WorksMesh.DAM_TOP * 0.5
	var top := float(w["krone"]) + float(anchors.get("schwelle_z", -1.5))
	var x0 := float(anchors.get("oben_x", 7.2))
	var x1 := float(anchors.get("unten_x", 17.175))
	var chute: Array = anchors.get("rinne_y", [-2.0, 2.0])
	var drop := DAM_H + float(anchors.get("schwelle_z", -1.5))
	var t := 1.0
	for i: int in 3:
		var g := f.height_at(edge.x + down.x * lerpf(x0, x1, t), edge.y + down.y * lerpf(x0, x1, t))
		t = clampf((top - g) / drop, 0.05, 1.0)
	var foot := edge + down * lerpf(x0, x1, t)
	var half := (float(chute[1]) - float(chute[0])) * 0.5
	return [edge + down * (x0 - 0.5), foot, half, top, top - drop * t]


## Whole pieces from [param a] to [param b], stretched to fit; [param ends] marks free ends.
## With a field [param f], pieces whose ground lies above the crest are left out.
static func _line(
	out: Array,
	file: String,
	a: Vector2,
	b: Vector2,
	land: Vector2,
	y: float,
	ends: Vector2i,
	f: HeightField = null
) -> void:
	var n := maxi(1, roundi(a.distance_to(b) / WorksMesh.PIECE))
	var stretch := a.distance_to(b) / (n * WorksMesh.PIECE)
	for k: int in n:
		var p := a.lerp(b, (k + 0.5) / n)
		if f != null and f.height_at(p.x, p.y) - TerrainMesh.SINK > y + 1.0:
			continue
		var free := (k == 0 and ends.x == 1) or (k == n - 1 and ends.y == 1)
		out.append([file, _frame(p, y, land, stretch), free])


## Bollards every [constant WorksMesh.BOLLARD_GAP] m, 0.8 m behind the quay edge.
static func _bollards(out: Array, a: Vector2, b: Vector2, land: Vector2, y: float) -> void:
	var file := path("poller")
	var n := floori(a.distance_to(b) / WorksMesh.BOLLARD_GAP)
	if file.is_empty():
		return
	for k: int in n:
		var c := a.lerp(b, (k + 0.5) / n) + land * 0.8
		out.append([file, _frame(c, y, land, 1.0), false])


## Frame at [param p] (height [param y]) with model +X along [param land], Z stretched.
static func _frame(p: Vector2, y: float, land: Vector2, stretch: float) -> Transform3D:
	var x := Vector3(land.x, 0.0, land.y).normalized()
	var z := x.cross(Vector3.UP)
	return Transform3D(Basis(x, Vector3.UP, z * stretch), Vector3(p.x, y + LIFT, p.y))


static func _seg_len(pts: PackedVector2Array, i: int) -> float:
	return pts[i].distance_to(pts[(i + 1) % pts.size()])
