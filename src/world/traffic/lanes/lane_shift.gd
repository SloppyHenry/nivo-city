class_name LaneShift
extends RefCounted
## Spurwechsel der KI-Autos: Wer ausgebremst ist ([method LaneDriver.wants_shift]), wechselt
## auf die Nachbarspur, wenn dort hinten [constant BACK] m und vorn [constant AHEAD] m frei sind.

const BACK := 10.0
const AHEAD := 14.0
## Nur jeden n-ten Verkehrsschritt prüfen (spart Zeit, Wechsel sind selten).
const EVERY := 10

## Begonnene Wechsel seit Programmstart (Dauerlauf, Prüfung).
static var total := 0


## Prüft alle Autos einmal; Rückgabe: Zahl der begonnenen Wechsel.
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


## Stück -> Bogenlängen aller Autos darauf (wechselnde Autos zählen auf beiden Spuren).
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
	list.append(s)  # Werttyp: ergänzen und zurückschreiben
	busy[piece] = list
