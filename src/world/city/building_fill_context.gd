class_name BuildingFillContext
extends RefCounted
## Arbeitsstand eines Laufs von [method BuildingFiller.fill]: Eingaben,
## Zufallsquelle, vorberechnete Modell-Listen und die wachsende Ausgabe.
## Typisiert statt Dictionary, damit Tippfehler beim Parsen auffallen.

## Zu füllende Fläche (xz).
var area: PackedVector2Array
## Modell -> Grundriss-Rechteck.
var rects: Dictionary
## Straßenbänder in der Nähe.
var bands: Array[BuildingSnap.Band]
## Belegte Grundrisse; neue Häuser kommen hinzu.
var taken: Array[PackedVector2Array]
## Dieselben Grundrisse mit Rasterindex für schnelle Überlappungstests.
var grid := FootprintGrid.new()
## Ergebnis: Einträge {key, x, z, rot}.
var out: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
## Modell -> Höhenrang 0..1.
var ranks: Dictionary
## Modell -> {"h", "corner", "w"}.
var info: Dictionary
## Modelle für Straßenrand und Blockinneres.
var normal: Array[String]
## Eckgebäude.
var corner: Array[String]
## Kleinste und größte Bandhalbbreite (x, y).
var half: Vector2
