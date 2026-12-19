class_name BridgeRailModel
extends RefCounted
## Modelled bridge edges in [constant DIR]: railing `gelaender` (4 m) with `gelaender_anfang` /
## `gelaender_ende` (2 m each), cornice cap `kappe` (4 m) and lamps `laterne`, each with an
## optional `_winter` twin. Exchanging the look means only exchanging the files (same names).
## Origin: deck edge on the roadway, the part outside (model +X), running along model +Y.
## Pieces are stretched slightly so whole pieces fill a bridge stretch.

const DIR := "res://resources/models/bruecke/gelaender/"
const PIECE := 4.0
const END := 2.0
## Railing drop without a sidewalk (the railing is modelled for a 0.3 m sidewalk).
const NO_WALK := 0.3
## A lamp on every n-th railing piece.
const LAMP_EVERY := 4


## true if the edge models exist.
static func available() -> bool:
	return ResourceLoader.exists(DIR + "gelaender.glb")


## Parts along stretch [param a]..[param b] (stations) of line [param pts], deck half width
## [param half], both edges: [[file, Transform3D], ...].
static func parts(pts: Array[Vector3], a: float, b: float, half: float, walk: bool) -> Array:
	var out: Array = []
	var len := b - a
	if len < 2.0 * END:
		return out
	var drop := 0.0 if walk else NO_WALK
	var n := maxi(1, roundi((len - 2.0 * END) / PIECE))
	var rail: Array = [["gelaender_anfang", 0.0, END]]
	var k := (len - 2.0 * END) / (PIECE * float(n))
	for i: int in n:
		rail.append(["gelaender", END + PIECE * k * float(i), PIECE * k])
	rail.append(["gelaender_ende", len - END, END])
	var m := maxi(1, roundi(len / PIECE))
	for side: float in [-1.0, 1.0]:
		for i: int in rail.size():
			var r: Array = rail[i]
			_put(out, pts, a, r, half, side, -drop)
			if r[0] == "gelaender" and (i - 1) % LAMP_EVERY == 0:
				_put(out, pts, a, ["laterne", float(r[1]) + 0.5, 1.0], half, side, -drop)
		for i: int in m:
			var c := ["kappe", len / float(m) * float(i), len / float(m)]
			_put(out, pts, a, c, half, side, 0.0)
	return out


## Piece [param p] ([name, start along the stretch, length]) on edge [param side].
static func _put(
	out: Array, pts: Array[Vector3], a: float, p: Array, half: float, side: float, dy: float
) -> void:
	var len := float(p[2])
	var native := END if str(p[0]).ends_with("anfang") or str(p[0]).ends_with("ende") else PIECE
	var stretch := len / native if p[0] != "laterne" else 1.0
	var s := a + float(p[1]) + (len if side < 0.0 and p[0] != "laterne" else 0.0)
	var hit := StreetKindCut.at(pts, s)
	var d: Vector2 = hit[1]
	var along := Vector3(d.x, 0.0, d.y) * (1.0 if side > 0.0 else -1.0)
	var out_dir := Vector3(-d.y, 0.0, d.x) * side
	var basis := Basis(out_dir, Vector3.UP, -along * stretch)
	var at: Vector3 = (hit[0] as Vector3) + out_dir * half + Vector3.UP * dy
	var name := str(p[0])
	if side < 0.0 and name.begins_with("gelaender_"):
		name = "gelaender_ende" if name == "gelaender_anfang" else "gelaender_anfang"
	out.append([DIR + name + ".glb", Transform3D(basis, at)])
