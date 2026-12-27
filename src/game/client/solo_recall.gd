class_name SoloRecall
extends RefCounted
## Single player: brings the figure back to the server once it is out of reach for good. The
## distance budget ([MovementCheck]) is full after one second; whoever is still refused then would
## be refused forever, and shops and saves would keep using the old spot. Short refusals (a
## hitch) settle on their own. In multiplayer [NetSession] follows every correction.

## Refusals in a row before the figure moves; ten reports are sent per second.
const PATIENCE := 12
## A longer pause (ms) between two refusals means that something was accepted in between.
const GAP_MS := 450

var _follow: Callable
var _count := 0
var _last := -GAP_MS


## [param follow] takes the server's spot ([method GameSession.follow]).
func _init(follow: Callable) -> void:
	_follow = follow


## The server refused a report; the figure belongs to [param spot].
func refused(spot: Dictionary, now := Time.get_ticks_msec()) -> void:
	_count = _count + 1 if now - _last <= GAP_MS else 1
	_last = now
	if _count >= PATIENCE:
		_count = 0
		_follow.call(spot)
