class_name LampLayout
extends RefCounted
## Laternenstandorte als indexgleiche Arrays – rein, testbar. Gefüllt von
## [GraphLampLayout] (neue Stadt, E4); [StreetLamps] baut daraus Masten,
## Köpfe, Bodenflecken und das Lichtbudget.

## Laternenart (A1.2): Standard, Doppellaterne, alte Laterne.
enum Kind { STANDARD, DOUBLE, OLD }

## Fußpunkte der Masten.
var positions: Array[Vector3] = []
## true = warme Laterne, false = kühle; wechselt in Erzeugungsreihenfolge.
var warm: Array[bool] = []
## Farbe je Laterne: [constant NeonPalette.LAMP_WARM] oder
## [constant NeonPalette.LAMP_COOL], indexgleich mit [member positions].
var colors: Array[Color] = []
## Art je Laterne (GLB-Mast), indexgleich mit [member positions].
var kinds: Array[Kind] = []
## Richtung je Laterne, in die der Ausleger zeigt (zur Fahrbahnmitte).
var facings: Array[Vector3] = []


## Laterne anhängen; die Farbe wechselt abwechselnd warm/kühl.
func add(point: Vector3, facing: Vector3, kind: Kind) -> void:
	var is_warm: bool = positions.size() % 2 == 0
	positions.append(point)
	warm.append(is_warm)
	colors.append(NeonPalette.LAMP_WARM if is_warm else NeonPalette.LAMP_COOL)
	kinds.append(kind)
	facings.append(facing)


## Anzahl aller Laternen.
func count() -> int:
	return positions.size()
