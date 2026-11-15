class_name BuildingSpec
extends RefCounted
## Bauplan eines Gebäudes (nur Daten).
##
## Die Geometrie baut die BuildingFactory aus diesem Plan; der Plan selbst ist
## rein und damit frei testbar. Rechtecke liegen in der xz-Ebene
## (position = min_x/min_z, size = Breite × Tiefe), die Höhe y ist die Oberkante
## des Sockels. [method top_rect] und [method top_height] beschreiben die
## oberste Fläche (Sockel oder zurückgesetztes Dachgeschoss).

## Dachformen: flach, Sattdach mit First oder Schraedach (Gambrel).
enum Roof { FLAT, GABLE, GAMBREL }

## Grundfläche inklusive Sockel.
var footprint: Rect2 = Rect2()
## Grundstcksrect des Hauses (Vorstadt); für Hochhäuser leer.
var lot: Rect2 = Rect2()
## Höhe des Hauptkörpers über Boden.
var height: float = 0.0
## Liegt das Gebäude im inneren Kern (nahe am Zentrum).
var near: bool = false
## Farbe des Mauerwerks.
var base_color: Color = Color.BLACK
## Seed für die Fensterverteilung.
var window_seed: float = 0.0
## Anteil beleuchteter Fenster (0..1).
var window_density: float = 0.0
## Alle Fenster sind an (statt tageweise zufällig).
var full_lit: bool = false
## Hat das Gebäude ein zurückgesetztes Dachgeschoss.
var has_setback: bool = false
## Grundfläche des zurückgesetzten Dachgeschosses.
var setback: Rect2 = Rect2()
## Höhe des zurückgesetzten Dachgeschosses über dem Hauptkörper.
var setback_height: float = 0.0
## Sendet das Gebäude eine Antenne mit blinkender Spitze.
var has_antenna: bool = false
## Phasenversatz der Antennen-Blinkfolge.
var antenna_phase: float = 0.0
## Leuchtete Kante am Dachrand.
var neon_edge: bool = false
## Farbe der Neonkante.
var neon_color: Color = Color.BLACK
## Dachbauteile (Lüftung, Technik) als Weltkoordinaten.
var roof_units: Array[AABB] = []
## Wassertanks auf dem Dach.
var tanks: Array[AABB] = []
## Dachform des Hauptkörpers (ein Wert aus [enum Roof]).
var roof_form: int = Roof.FLAT
## First-Richtung des Sattdachs: true legt den First in x-Richtung.
var roof_ridge_x: bool = false
## Höhe des Firstes über der Körperoberkante (nur bei Sattdach).
var roof_depth: float = 0.0
## Fluegel eines L-formigen Gebaeudes (leeres Rect: kein Fluegel).
var wing: Rect2 = Rect2()
## Turmspitze auf dem Dach; die Spitze blinkt wie eine Antenne.
var has_spire := false
## Hoehe der Turmspitze ueber der obersten Flaeche.
var spire_height := 0.0
## Baustelle mit Kran: kein Gebaeude, nur Kran und Bauflach.
var crane := false
## Tankstelle: flaches Dach mit Neonrand, Stuetzen und Tankinseln.
var gas := false


## Fläche, auf der das Dach liegt (Rücksprung, sonst Grundfläche).
func top_rect() -> Rect2:
	if has_setback:
		return setback
	return footprint


## Oberkante des Gebäudes inklusive Rücksprung.
func top_height() -> float:
	if has_setback:
		return height + setback_height
	return height
