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
## Real time of the last [method tick] (µs), -1 before; and how long messages may have waited since.
var _ticked: int = -1
var _waited: float = 0.0


## Takes over a report. One that arrived while the game stood still is as old as that at most:
## within this time it says nothing against the own clock.
func sync(server: float) -> void:
	var off := server - seconds
	if off < 0.0:
		off = minf(off + _waited, 0.0)
	seconds = server if not known else seconds + (off if absf(off) > SNAP else off * BLEND)
	known = true


## Counts one frame. With the real time [param now] (µs) the frame counts in full: after a hitch
## the engine reports a shorter [param delta]. Without it (single player) [param delta] counts.
func tick(delta: float, now: int = -1) -> void:
	var real := now >= 0 and _ticked >= 0
	var step := (now - _ticked) / 1.0e6 if real else delta
	_ticked = now
	_waited = step if real else 0.0
	advance(step)


func advance(delta: float) -> void:
	if known:
		seconds += maxf(delta, 0.0)
