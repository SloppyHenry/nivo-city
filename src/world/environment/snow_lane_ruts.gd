class_name SnowLaneRuts
extends RefCounted
## Ruts of the everyday traffic: two per lane of the [LaneNet], deeper on fast main roads. They
## depend on the map alone, so every player sees them in the same place, no matter who was there
## when the cars passed.

## Strength per speed limit (m/s) from the slowest to the fastest lanes, and on turn paths
## (many of them overlap).
const SLOW := Vector2(8.3, 0.45)
const FAST := Vector2(13.9, 0.8)
const LINK := 0.22
const HALF_TRACK := 0.78
const HALF_WIDTH := 0.2

## The network the index was made from.
var source: LaneNet = null
## Square ([SnowTrailMap]) -> pairs (piece, point) of the lane steps that touch it.
var _steps: Dictionary[Vector2i, PackedInt32Array] = {}


## Sorts the lanes of [param net] by squares; null empties it.
func index(net: LaneNet) -> void:
	source = net
	_steps.clear()
	if net == null:
		return
	var reach := Vector2.ONE * (HALF_TRACK + HALF_WIDTH + SnowRut.SOFT_M)
	for p: int in net.pieces.size():
		var points := net.pieces[p].points
		for i: int in points.size() - 1:
			var a := Vector2(points[i].x, points[i].z)
			var b := Vector2(points[i + 1].x, points[i + 1].z)
			var low := SnowTrailMap.tile_of(a.min(b) - reach)
			var high := SnowTrailMap.tile_of(a.max(b) + reach)
			for x: int in range(low.x, high.x + 1):
				for y: int in range(low.y, high.y + 1):
					var list: PackedInt32Array = _steps.get(Vector2i(x, y), PackedInt32Array())
					list.append(p)
					list.append(i)
					_steps[Vector2i(x, y)] = list


## Pieces ([SnowRut]) of all lanes that touch [param tile].
func in_tile(tile: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var steps: PackedInt32Array = _steps.get(tile, PackedInt32Array())
	for k: int in range(0, steps.size(), 2):
		var piece := source.pieces[steps[k]]
		var i := steps[k + 1]
		var press := strength(piece)
		var a := piece.points[i]
		var b := piece.points[i + 1]
		var side_a := _side(piece.points, i)
		var side_b := _side(piece.points, i + 1)
		for s: float in [-HALF_TRACK, HALF_TRACK]:
			var from := Vector2(a.x, a.z) + side_a * s
			var to := Vector2(b.x, b.z) + side_b * s
			out.append_array(SnowRut.make(from, to, side_a, side_b, HALF_WIDTH, press))
	return out


static func strength(piece: LaneNet.Piece) -> float:
	if piece.kind == LaneNet.Kind.LINK:
		return LINK
	return clampf(remap(piece.speed, SLOW.x, FAST.x, SLOW.y, FAST.y), SLOW.y, FAST.y)


## Direction across the lane at point [param i], shared by the steps before and after it.
static func _side(points: PackedVector3Array, i: int) -> Vector2:
	var d := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
	return Vector2(-d.z, d.x).normalized()
