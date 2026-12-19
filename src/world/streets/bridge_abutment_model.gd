class_name BridgeAbutmentModel
extends RefCounted
## Modelled bridge abutments in [constant DIR]: across the deck `links` (1 m) + `mitte` (2 m)
## + fitting pieces `mitte_1` / `mitte_05` + `rechts` (1 m), in height `kopf` (2 m from the
## roadway down) + `wand` (2 m, stackable) + `fuss`, and wing walls `fluegel_{links,rechts}_h<H>`
## along the embankment. Exchanging the look means only exchanging the files (same names).
## Origin of every part: outer edge, roadway height of the deck end; the bridge in model +Y.

const DIR := "res://resources/models/bruecke/widerlager/"
## Roadway height above the ground from which an abutment stands.
const MIN_HEIGHT := 1.5
const HEAD := 2.0
const WALL := 2.0
const WINGS: Array[int] = [2, 4, 6, 8]


## true if models exist and a deck end [param height] above the ground gets one.
static func covers(height: float) -> bool:
	return height >= MIN_HEIGHT and ResourceLoader.exists(DIR + "kopf_links.glb")


## Parts at deck end [param end] (roadway point), the bridge towards [param into] (xz),
## deck width [param width], terrain [param ground_y]: [[file, Transform3D], ...].
static func parts(end: Vector3, into: Vector2, width: float, ground_y: float) -> Array:
	var lat := Vector3(-into.y, 0.0, into.x)
	var basis := Basis(lat, Vector3.UP, Vector3(-into.x, 0.0, -into.y))
	var height := end.y - ground_y
	var walls := maxi(0, ceili((height - HEAD) / WALL - 1e-3))
	var out: Array = []
	var half := snappedf(width, 0.5) * 0.5
	var layers: Array = [["kopf", 0.0]]
	for i: int in walls:
		layers.append(["wand", -HEAD - WALL * float(i)])
	layers.append(["fuss", -HEAD - WALL * float(walls)])
	for l: Array in layers:
		for piece: Array in _row(half):
			var at := end + lat * float(piece[1]) + Vector3.UP * float(l[1])
			out.append([DIR + "%s_%s.glb" % [l[0], piece[0]], Transform3D(basis, at)])
	var h := _wing(height)
	out.append([DIR + "fluegel_links_h%d.glb" % h, Transform3D(basis, end - lat * half)])
	out.append([DIR + "fluegel_rechts_h%d.glb" % h, Transform3D(basis, end + lat * half)])
	return out


## Pieces across a deck of half width [param half]: [[name, x of origin], ...].
static func _row(half: float) -> Array:
	var inner := half * 2.0 - 2.0
	var mids := maxi(0, floori(inner / 2.0 + 1e-3))
	var rest := inner - 2.0 * float(mids)
	var out: Array = [["links", -half]]
	var x := -half + 1.0
	for i: int in mids:
		out.append(["mitte", x])
		x += 2.0
	if rest > 0.99:
		out.append(["mitte_1", x])
		x += 1.0
		rest -= 1.0
	if rest > 0.49:
		out.append(["mitte_05", x])
	out.append(["rechts", half])
	return out


## Wing height class for roadway height [param height] above the ground.
static func _wing(height: float) -> int:
	for h: int in WINGS:
		if float(h) >= height - 0.25:
			return h
	return WINGS[WINGS.size() - 1]
