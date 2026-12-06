class_name ServerTime
extends RefCounted
## Estimate of the server clock in game seconds: keeps running locally and adjusts to the
## reports (`willkommen`, `zustand`, about one per second).

## From this deviation in s on, it jumps instead of catching up.
const SNAP := 0.5
## Fraction of the deviation corrected per report.
const BLEND := 0.2

var seconds: float = 0.0
## false as long as the server hasn't reported a time yet.
var known: bool = false


func sync(server: float) -> void:
	var off := server - seconds
	seconds = server if not known or absf(off) > SNAP else seconds + off * BLEND
	known = true


func advance(delta: float) -> void:
	if known:
		seconds += maxf(delta, 0.0)
