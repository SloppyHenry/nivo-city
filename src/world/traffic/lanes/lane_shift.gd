class_name LaneShift
extends RefCounted
## Lane changes of the AI cars: a car that is held up ([method LaneDriver.wants_shift]) changes
## to the neighbor lane if [constant BACK] m behind and [constant AHEAD] m ahead are free there.

const BACK := 10.0
const AHEAD := 14.0
## Only check every n-th traffic step (saves time, changes are rare).
const EVERY := 10

## Changes started since program start (endurance run, check).
static var total := 0


## Checks all cars once; returns: number of changes started.
static func run(drivers: Array[LaneDriver]) -> int:
	var busy := occupancy(drivers)
	var started := 0
	for d: LaneDriver in drivers:
		if not d.wants_shift():
			continue
		var side := d.net.pieces[d.piece].side
		var ratio := d.net.pieces[side].length / maxf(d.net.pieces[d.piece].length, 0.01)
		if is_free(busy.get(side, PackedFloat32Array()), d.s * ratio):
			d.shift_to_side()
			_note(busy, side, d.s)
			started += 1
	total += started
	return started


## Piece -> arc lengths of all cars on it (cars changing lanes count on both lanes).
static func occupancy(drivers: Array[LaneDriver]) -> Dictionary:
	var busy := {}
	for d: LaneDriver in drivers:
		_note(busy, d.piece, d.s)
		if d.shift_t < 1.0 and d.shift_from >= 0:
			_note(busy, d.shift_from, d.s)
	return busy


static func is_free(taken: PackedFloat32Array, at: float) -> bool:
	for other: float in taken:
		if other > at - BACK and other < at + AHEAD:
			return false
	return true


static func _note(busy: Dictionary, piece: int, s: float) -> void:
	var list: PackedFloat32Array = busy.get(piece, PackedFloat32Array())
	list.append(s)  # value type: append and write back
	busy[piece] = list
