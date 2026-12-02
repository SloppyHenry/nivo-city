class_name ServerTime
extends RefCounted
## Schätzung der Server-Uhr in Spielsekunden: läuft lokal weiter und gleicht sich den
## Meldungen an (`willkommen`, `zustand`, etwa eine je Sekunde).

## Ab dieser Abweichung in s wird gesprungen statt nachgezogen.
const SNAP := 0.5
## Anteil der Abweichung, der je Meldung ausgeglichen wird.
const BLEND := 0.2

var seconds: float = 0.0
## false, solange der Server noch keine Zeit gemeldet hat.
var known: bool = false


func sync(server: float) -> void:
	var off := server - seconds
	seconds = server if not known or absf(off) > SNAP else seconds + off * BLEND
	known = true


func advance(delta: float) -> void:
	if known:
		seconds += maxf(delta, 0.0)
