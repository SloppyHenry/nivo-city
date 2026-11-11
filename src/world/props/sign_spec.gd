class_name SignSpec
extends RefCounted
## Bauplan eines Neonschilds (nur Daten).
##
## Der Plan beschreibt ein Schild an einer Straßenfassade oder auf dem Dach:
## Mittelpunkt, Blickrichtung der Schrift, Größe in Schildachse und Farbe.
## Die Geometrie baut die SignFactory aus diesem Plan; der Plan selbst ist
## rein und damit frei testbar.

enum Kind { VERTICAL, SHOP, BILLBOARD }

## Art des Schilds (hochgestellte Schrift, Ladenschild, Werbefläche).
var kind: Kind = Kind.VERTICAL
## Text des Schilds.
var text: String = ""
## Mittelpunkt des Schildkörpers in Weltkoordinaten.
var center: Vector3 = Vector3.ZERO
## Blickrichtung der Schrift, waagerecht (Einheitsvektor).
var normal: Vector3 = Vector3.FORWARD
## Größe des Schildkörpers: x = Breite entlang der Fassade, y = Höhe,
## z = Tiefe entlang [member normal].
var size: Vector3 = Vector3.ZERO
## Länge der Fassade (für das Leuchtband der Läden).
var facade_width: float = 0.0
## Farbe des Neons.
var color: Color = Color.BLACK
## Flackert das Schild (Phasensignal der Factory).
var flicker: bool = false
## Phasenversatz der Flackerfolge.
var flicker_phase: float = 0.0
