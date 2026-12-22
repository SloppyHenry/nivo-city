class_name SnowTrackLog
extends RefCounted
## Remembers what the players' cars pushed away, per square of the map ([SnowTrailMap]), so the
## ruts are still there when the camera comes back. [member age] counts the snow fallen since
## the start (1 = enough to close a rut); older pieces come back shallower.

## Pieces kept per square and squares kept; the oldest go first.
const PIECES := 600
const SQUARES := 400

var age := 0.0
## Square -> [pieces ([SnowRut]), age when each was made].
var _kept: Dictionary[Vector2i, Array] = {}


func clear() -> void:
	_kept.clear()


## Keeps [param piece] in every square it touches.
func add(piece: PackedFloat32Array) -> void:
	var at := SnowRut.middle(piece)
	var r := Vector2.ONE * SnowRut.radius(piece)
	var low := SnowTrailMap.tile_of(at - r)
	var high := SnowTrailMap.tile_of(at + r)
	for x: int in range(low.x, high.x + 1):
		for y: int in range(low.y, high.y + 1):
			_keep(Vector2i(x, y), piece)


func _keep(tile: Vector2i, piece: PackedFloat32Array) -> void:
	if not _kept.has(tile):
		if _kept.size() >= SQUARES:
			_kept.erase(_kept.keys()[0])
		_kept[tile] = [PackedFloat32Array(), PackedFloat32Array()]
	var entry := _kept[tile]
	var pieces: PackedFloat32Array = entry[0]
	var ages: PackedFloat32Array = entry[1]
	pieces.append_array(piece)
	ages.append(age)
	if ages.size() > PIECES:
		pieces = pieces.slice(SnowRut.FLOATS * PIECES / 4)
		ages = ages.slice(PIECES / 4)
	entry[0] = pieces
	entry[1] = ages


## Pieces kept for [param tile], each weakened by the share of snow that fell on it since.
func in_tile(tile: Vector2i) -> PackedFloat32Array:
	if not _kept.has(tile):
		return PackedFloat32Array()
	var pieces: PackedFloat32Array = (_kept[tile][0] as PackedFloat32Array).duplicate()
	var ages: PackedFloat32Array = _kept[tile][1]
	for i: int in ages.size():
		var k := i * SnowRut.FLOATS + SnowRut.FLOATS - 1
		pieces[k] *= clampf(1.0 - (age - ages[i]), 0.0, 1.0)
	return pieces
