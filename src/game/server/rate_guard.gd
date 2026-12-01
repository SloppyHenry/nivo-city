class_name RateGuard
extends RefCounted
## Begrenzt die Nachrichten einer Verbindung (Token-Eimer) und zählt Verstöße.

## Erlaubte Nachrichten je Sekunde auf Dauer.
const PER_SECOND := 30.0
## So viele dürfen auf einmal kommen.
const BURST := 40.0
## Nach so vielen Verstößen wird getrennt.
const MAX_STRIKES := 200

var strikes: int = 0
var _tokens: float = BURST


func refill(delta: float) -> void:
	_tokens = minf(_tokens + maxf(delta, 0.0) * PER_SECOND, BURST)


## true, wenn noch eine Nachricht erlaubt ist; sonst zählt ein Verstoß.
func take() -> bool:
	if _tokens < 1.0:
		strikes += 1
		return false
	_tokens -= 1.0
	return true


func is_abusive() -> bool:
	return strikes > MAX_STRIKES
