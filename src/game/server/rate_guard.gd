class_name RateGuard
extends RefCounted
## Limits a connection's messages (token bucket) and counts violations.

## Allowed messages per second in the long run.
const PER_SECOND := 30.0
## This many may arrive at once.
const BURST := 40.0
## Disconnect after this many violations.
const MAX_STRIKES := 200

var strikes: int = 0
var _tokens: float = BURST


func refill(delta: float) -> void:
	_tokens = minf(_tokens + maxf(delta, 0.0) * PER_SECOND, BURST)


## true if another message is allowed; otherwise a violation is counted.
func take() -> bool:
	if _tokens < 1.0:
		strikes += 1
		return false
	_tokens -= 1.0
	return true


func is_abusive() -> bool:
	return strikes > MAX_STRIKES
