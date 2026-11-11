class_name TrafficTiming
extends Resource
## Ampelzeiten einer Kreuzung (alle Angaben in Sekunden).
##
## Die Zeiten gelten je Achse; ein voller Zyklus besteht aus zwei Hälften
## (NS-Periode und EW-Periode), siehe [member cycle_length].

## Anzahl der Zyklushälften (NS- und EW-Periode).
const HALVES: float = 2.0

## Dauer der Grünphase in Sekunden.
@export var green: float = 12.0
## Dauer der Gelbphase in Sekunden.
@export var yellow: float = 2.5
## All-rot-Raumzeit vor der nächsten Grünphase (Sekunden).
@export var all_red: float = 2.0
## Letzte Sekunden der Fußgänger-Grünphase blinken.
@export var pedestrian_flash: float = 4.0
## Blinkfrequenz des Fußgängersignals in Hz.
@export var flash_rate: float = 3.0


## Gesamtdauer eines Zyklus: 2 · (Grün + Gelb + All-rot).
func cycle_length() -> float:
	return HALVES * (green + yellow + all_red)
