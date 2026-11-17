class_name StreetGraph
extends RefCounted
## Planarer Straßengraph (S1.3): Knoten = Kreuzungen und Enden, Kanten =
## Polylinien mit Klasse. Reine Daten, keine Nodes.
##
## Dieses Paket (S1.2) liefert nur das Klassen-Enum und die Tabellen aus
## `docs/STRASSENNETZ_VORLAGE.md`; der Graph-Aufbau folgt in S1.3.

## Straßenklassen, Index = Enum-Wert.
enum Class { MAIN, BOULEVARD, COLLECTOR, GRID, RESIDENTIAL, LANE, FOOTPATH }

## Fahrbahnbreite gesamt je Klasse (aus der Tabelle der Vorlage).
const ROAD_WIDTH: Array[float] = [16.0, 22.0, 9.0, 8.0, 6.0, 4.5, 3.0]
## Gehwegbreite je Seite je Klasse.
const SIDEWALK_WIDTH: Array[float] = [8.0, 5.0, 3.0, 3.0, 1.5, 0.0, 0.0]
## Maximale Steigung je Klasse (D9): MAIN/BOULEVARD 6 %, COLLECTOR/GRID 8 %,
## RESIDENTIAL/LANE 10 %, FOOTPATH 12 %.
const MAX_GRADE: Array[float] = [0.06, 0.06, 0.08, 0.08, 0.10, 0.10, 0.12]

## Klassen, die Autos befahren (D8: RESIDENTIAL/LANE erst ab E10).
const CAR_CLASSES: Array[int] = [Class.MAIN, Class.BOULEVARD, Class.COLLECTOR, Class.GRID]


## Fahrbahnhälfte der Klasse ( halbe Breite ).
static func road_half(cls: int) -> float:
	return ROAD_WIDTH[clampi(cls, 0, ROAD_WIDTH.size() - 1)] * 0.5


## Straße plus Gehweg je Seite: halbe beanspruchte Breite ab Mittellinie.
static func band_half(cls: int) -> float:
	var c := clampi(cls, 0, ROAD_WIDTH.size() - 1)
	return ROAD_WIDTH[c] * 0.5 + SIDEWALK_WIDTH[c]
