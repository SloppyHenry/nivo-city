class_name MetroClock
extends RefCounted
## The clock the trains are shown by. It runs evenly and follows the server's: its corrections
## are spread over the next seconds. Time the game stood still is made up at once, because the
## picture stood still as well.

## Smooth up to this difference (s), beyond it the clock jumps.
const SNAP := 0.7
## The server's clock ran on by this much more than the game (s): it stood still.
const HITCH := 0.2

var now := 0.0
var _started := false
## The server's clock of the last step.
var _last := INF


## One step of [param delta] s towards [param target], the server's clock now.
func step(delta: float, target: float) -> void:
	var way := target - _last
	_last = target
	now += way if way > delta + HITCH else delta
	var off := target - now
	if not _started or absf(off) > SNAP:
		now = target
		_started = true
	else:
		now += off * minf(delta, 1.0)
