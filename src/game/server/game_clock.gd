class_name GameClock
extends RefCounted
## Spieluhr des Servers. Gezählt werden die Spielsekunden: echte Sekunden ohne Pause.
## Die Uhrzeit folgt daraus nach [method SaveGame.clock_hours] (Beginn 21 Uhr, eine
## Spielstunde je Minute).

const MAX_SECONDS := 1.0e9

var seconds: float = 0.0
var paused: bool = false


## Zählt [param delta] Sekunden weiter, außer in der Pause.
func advance(delta: float) -> void:
	if not paused and delta > 0.0:
		seconds = minf(seconds + delta, MAX_SECONDS)


## Uhrzeit in Stunden (0 bis 24).
func hours() -> float:
	return SaveGame.clock_hours(seconds)


## Laufende Nummer der Spielminute (eine je Spielsekunde); ändert sich mit der Anzeige.
func minute() -> int:
	return int(seconds)


## Abschnitt `uhr` im Zustand und Spielstand.
func to_dict() -> Dictionary:
	return {"sekunden": seconds}


## Stand aus einem geprüften Abschnitt `uhr` übernehmen.
func restore(clock: Dictionary) -> void:
	seconds = clampf(float(clock.get("sekunden", 0.0)), 0.0, MAX_SECONDS)
