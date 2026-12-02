class_name MovementThrottle
extends RefCounted
## Drosselt Bewegungsmeldungen auf höchstens zehn je Sekunde. Wartet eine Meldung, ersetzt
## die neuere sie; wechselt dabei der Modus, bleiben beide, damit der Server den Wechsel
## (etwa über den Vogel) sieht.

## Kleinster Abstand zwischen zwei Meldungen in Sekunden.
const INTERVAL := 0.1
## So viele Moduswechsel warten höchstens.
const MAX_WAITING := 4

var _waiting: Array[Dictionary] = []
var _pause: float = 0.0


## Vermerkt die Lage {pos, yaw, mode}.
func offer(pos: Vector2, yaw: float, mode: int) -> void:
	var report := {"pos": pos, "yaw": yaw, "mode": mode}
	if not _waiting.is_empty() and int(_waiting[-1]["mode"]) == mode:
		_waiting[-1] = report
		return
	_waiting.append(report)
	if _waiting.size() > MAX_WAITING:
		_waiting.pop_front()


## Wartende Meldungen verwerfen (die Figur wurde versetzt).
func clear() -> void:
	_waiting.clear()


## Zählt [param delta] Sekunden und liefert die nächste fällige Meldung, sonst {}.
func take(delta: float) -> Dictionary:
	_pause -= delta
	if _pause > 0.0 or _waiting.is_empty():
		return {}
	_pause = INTERVAL
	return _waiting.pop_front()
