class_name BridgePierModel
extends RefCounted
## Modelled bridge piers in [constant DIR]: `fuss`, `schaft` (4 m, stackable), `kopf_<breite>`
## and for wide decks the kit `kopf_stuetze` + `quertraeger_{links,mitte,rechts}`, each with
## an optional `_winter` twin. Exchanging the look means only exchanging the files (same names).
## Origins (glTF): foot on the ground top (base 1 m high), shaft at its bottom, head and kit
## on the deck underside; X runs across the road.

const DIR := "res://resources/models/bruecke/pfeiler/"
## Roadway height above the ground below which no model stands (head + deck + base).
const MIN_HEIGHT := 4.6
## Deck thickness below the roadway (as [constant BridgeMesher.DECK]).
const DECK := BridgeMesher.DECK
const BASE := 1.0
const SHAFT := 4.0
const HEAD := 2.4
## Head models by largest deck width: [width, file].
const HEADS := [[6.0, "kopf_4_5"], [11.0, "kopf_9"], [20.0, "kopf_15"]]
## Length of one kit piece in m.
const PIECE := 2.0


## true if models exist and a pier under roadway height [param height] gets them.
static func covers(height: float) -> bool:
	return height >= MIN_HEIGHT and ResourceLoader.exists(DIR + "fuss.glb")


## Parts of the pier at deck point [param deck] (road direction [param dir], deck width
## [param width]): [[file, Transform3D], ...]; [param ground] (x, z) -> terrain height.
static func parts(deck: Vector3, dir: Vector2, width: float, ground: Callable) -> Array:
	var lat := Vector3(-dir.y, 0.0, dir.x)
	var basis := Basis(lat, Vector3.UP, Vector3(-dir.x, 0.0, -dir.y))
	var under := deck.y - DECK
	var out: Array = []
	var cols: Array[float] = [0.0]
	var head := _head(width)
	if head.is_empty():
		cols = _kit(out, basis, deck, under, width)
	else:
		out.append([head, Transform3D(basis, Vector3(deck.x, under, deck.z))])
	for x: float in cols:
		var c := deck + lat * x
		var g := float(ground.call(c.x, c.z))
		_column(out, basis, Vector3(c.x, under - HEAD, c.z), g)
	return out


## Shafts from the head bottom [param top] down, the foot sunk so the stack ends at the head.
static func _column(out: Array, basis: Basis, top: Vector3, ground_y: float) -> void:
	var n := maxi(0, ceili((top.y - ground_y - BASE) / SHAFT - 1e-3))
	for i: int in n:
		var y := top.y - SHAFT * float(i + 1)
		out.append([DIR + "schaft.glb", Transform3D(basis, Vector3(top.x, y, top.z))])
	var foot := top.y - SHAFT * float(n) - BASE
	out.append([DIR + "fuss.glb", Transform3D(basis, Vector3(top.x, foot, top.z))])


## Head file for [param width]; "" for the wide kit.
static func _head(width: float) -> String:
	for h: Array in HEADS:
		if width <= float(h[0]):
			return DIR + str(h[1]) + ".glb"
	return ""


## Cross beam kit (width − 2 m, even) with its column places (x across) returned.
static func _kit(
	out: Array, basis: Basis, deck: Vector3, under: float, width: float
) -> Array[float]:
	var mid := maxi(0, int(round((width - 2.0 - 2.0 * PIECE) / PIECE)))
	var half := (2.0 * PIECE + PIECE * float(mid)) * 0.5
	var o := Vector3(deck.x, under, deck.z)
	out.append([DIR + "quertraeger_links.glb", Transform3D(basis, o + basis.x * (-half))])
	for i: int in mid:
		var x := -half + PIECE * float(i + 1)
		out.append([DIR + "quertraeger_mitte.glb", Transform3D(basis, o + basis.x * (x))])
	out.append([DIR + "quertraeger_rechts.glb", Transform3D(basis, o + basis.x * (half))])
	var cols: Array[float] = [-(half - 5.0), half - 5.0]
	if half > 13.0:
		cols.insert(1, 0.0)
	for x: float in cols:
		out.append([DIR + "kopf_stuetze.glb", Transform3D(basis, o + basis.x * (x))])
	return cols
