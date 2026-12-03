class_name StreetRules
extends RefCounted
## Zentrales Regelwerk des Straßennetzes (Vorbild Cities: Skylines). Alle
## Parameter stehen hier; Normalisierung ([StreetNormalizer]), Kreuzungsmodell
## ([StreetNodeShape]) und Prüfung ([StreetChecker]) lesen nur diese Datei.
## Begründung und Änderungsanleitung: `docs/technik/STRASSENREGELN.md`.

## Knotentypen (Ergebnis von [method node_type]).
enum NodeType { END, CUL_DE_SAC, TRANSITION, T, CROSS, Y, MULTI }

## Bordstein-Radius der Kreuzungsecken je Klasse in m (Index = Klasse). Am
## Klassenpaar gilt der kleinere Wert (Nebenstraße bestimmt die Ecke).
const CORNER_RADIUS: Array[float] = [10.0, 10.0, 7.0, 5.0, 4.0, 3.0, 0.0, 0.0, 0.0, 12.0, 8.0, 0.0]
## Kleinster Eckradius am Bordstein (Rundung bleibt sichtbar, kein Entarten).
const MIN_CORNER_RADIUS := 0.6
## Größte Tangentenlänge einer Eckrundung in m; spitze Ecken bekommen dadurch
## einen kleineren Radius (r = T · tan(α/2)).
const MAX_TANGENT := 8.0
## Spitzere Winkel zwischen zwei Armen eines Knotens sind ein Regelverstoß (°).
const MIN_ARM_ANGLE_DEG := 20.0
## Winkel, ab dem eine Lücke zwischen Armen als gerade gilt (Bogenmaß).
const STRAIGHT_EPS := 0.02
## Länge des Übergangs je Meter Breitenunterschied der Halbbreite (Taper).
const TAPER_RATIO := 5.0
## Kürzeste Übergangslänge in m (gesamt, beide Arme).
const TAPER_MIN := 6.0
## Längste Ribbon-Teilung in m (lange Kanten werden unterteilt).
const MAX_RIBBON_SEG: float = 20.0
## Ein Ribbon zwischen zwei Kreuzungen ist mindestens so lang (m); kürzere
## Kanten gehen in die Kreuzungsfläche über (Kreuzungsverbund).
const MIN_RIBBON := 3.0
## Stichkanten (Ende ohne Wendehammer) sind mindestens so lang (m).
const MIN_STUB := 6.0
## Klassen bis hier (COLLECTOR) gelten als Hauptstraße.
const HUB_MAJOR_CLASS: int = 2
## Ab diesem Richtungswechsel (Grad) wird ein Polylinienpunkt ein Eckknoten
## (Knick wie in Cities: Skylines) statt einer gerundeten Kurve.
const KNICK_MIN_DEG := 25.0
## Enden näher als so viel (m) an einer fremden Kante rasten dort ein.
const NEAR_END_SNAP: float = 6.0
## Lose Enden näher als so viel (m) am Rand einer fremden Straße gelten als
## „fast angeschlossen" (Prüfregel, es wird nichts verschoben).
const NEAR_LOOSE := 8.0
## Freier Streifen zwischen den Gehwegkanten zweier Straßen, der mindestens
## bleiben muss, damit Häuser Platz haben (m).
const MIN_LOT_DEPTH := 12.0
## Gitterreste am Platzrand unter dieser Länge (m) entfallen.
const DEAD_END_MAX: float = 60.0
## Flächenreste schmaler als diese Breite (m) gelten als Scherbe und entfallen.
const MIN_PIECE_WIDTH: float = 3.0
## Flächenreste unter dieser Fläche (m²) entfallen.
const MIN_PIECE_AREA: float = 40.0
## Größter erlaubter Randsprung am Übergang Kreuzungsfläche -> Ribbon (m).
const MAX_EDGE_STEP: float = 0.05
## Prüfbreite für Scherben: so breit muss ein Flächenrest im Kern sein (m).
const MIN_SHARD_WIDTH: float = 0.6
## Anteil der Fläche, der nach dem Schrumpfen um MIN_SHARD_WIDTH/2 bleiben muss.
const SHARD_KEEP: float = 0.25
## Kleinste zulässige Einzelfläche eines Gehweg-/Pflasterrests (m²).
const MIN_SHARD_AREA: float = 0.5
## Außenecke (Lücke > 180°) wird nur gespitzt, wenn die Spitze höchstens
## so viele Halbbreiten vom Mittelpunkt entfernt liegt, sonst abgeschrägt.
const MITER_LIMIT := 3.0
## Bogenschritt der Eckrundung in Grad.
const ARC_STEP_DEG := 12.0
## Breite des Kantsteins in m.
const CURB_WIDTH := 0.3
## Wendehammer-Radius in m.
const CUL_RADIUS := 11.0
## Segmente der Wendehammer-Scheibe.
const CUL_SEGMENTS := 32

## Kleinster zulässiger Kurvenradius der Mittellinie je Klasse in m.
const MIN_CURVE_RADIUS: Array[float] = [
	10.0, 10.0, 12.0, 8.0, 8.0, 8.0, 4.0, 4.0, 3.0, 250.0, 30.0, 3.0
]
## Faktor, mit dem der Bézier-Bogen den Mindestradius übertrifft (Scheitel ~0,7 R).
const BEZIER_K: float = 1.5
## Messtoleranz: Kurvenradius gilt ab diesem Anteil des Mindestradius als erfüllt
## (die Messung am Polygonzug liegt knapp unter dem Radius des Bogens).
const CURVE_TOLERANCE := 0.85
## Winkelschritt beim Neuberechnen von Kurven in Grad.
const CURVE_STEP_DEG := 5.0
## Anteil der Segmentlänge, den eine Kurvenrundung höchstens verbraucht.
const ROUND_MAX_SHARE := 0.5
## Ab dieser Richtungsänderung (Grad) wird ein Polylinienpunkt gerundet.
const ROUND_MIN_DEG := 1.0
## Geraden-Zugabe hinter der Kreuzungsabrundung, bevor eine Kurve beginnt (m).
const LEAD_BLEND := 3.0
## Länge der Einblendkurve vom geraden Zulauf in den Kurvenverlauf (m).
const BLEND_LEN := 24.0
## Abstand der Stützpunkte auf der Einblendkurve (m).
const BLEND_STEP := 1.5
## Punkte näher als dieser Abstand an Kantenenden entfallen (m).
const END_CLEAR := 1.5

## Sicherheitsabstand für Zebra/Haltelinie am Ribbon-Ende in m.
const CROSSING_GAP := 1.0
## Klassen mit Ampel/Zebra an ihren Knoten (S3.2-Regel).
const SIGNAL_CLASSES: Array[int] = [
	StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD, StreetGraph.Class.COLLECTOR
]
## Knotentypen, an denen Zebra und Haltelinien liegen dürfen.
const CROSSING_TYPES: Array[int] = [NodeType.T, NodeType.CROSS, NodeType.Y, NodeType.MULTI]


## Eckradius für die Ecke zwischen Klasse [a] und [b].
static func corner_radius(a: int, b: int) -> float:
	var ra: float = CORNER_RADIUS[clampi(a, 0, CORNER_RADIUS.size() - 1)]
	var rb: float = CORNER_RADIUS[clampi(b, 0, CORNER_RADIUS.size() - 1)]
	return maxf(MIN_CORNER_RADIUS, minf(ra, rb))


## Kleinster Kurvenradius der Klasse [cls].
static func min_curve_radius(cls: int) -> float:
	return MIN_CURVE_RADIUS[clampi(cls, 0, MIN_CURVE_RADIUS.size() - 1)]


## Gesamtlänge des Übergangs bei einem Halbbreitenunterschied [delta].
static func taper_length(delta: float) -> float:
	return maxf(TAPER_MIN, delta * TAPER_RATIO)


## Knotentyp aus den Armrichtungen (Einheitsvektoren).
## [cul]: Wendehammer laut Plan.
static func node_type(dirs: Array[Vector2], cul: bool) -> NodeType:
	var n := dirs.size()
	if n <= 1:
		return NodeType.CUL_DE_SAC if cul else NodeType.END
	if n == 2:
		return NodeType.TRANSITION
	if n > 4:
		return NodeType.MULTI
	var straight := 0
	for i: int in n:
		for j: int in range(i + 1, n):
			if absf(absf(dirs[i].angle_to(dirs[j])) - PI) < deg_to_rad(12.0):
				straight += 1
	if n == 4:
		return NodeType.CROSS if straight >= 2 else NodeType.MULTI
	return NodeType.T if straight >= 1 else NodeType.Y


## Hauptstraße für Kreuzungsregeln: MAIN … COLLECTOR und die
## Autobahn (HIGHWAY steht im Enum hinten, gehört aber zu den großen).
static func is_major(cls: int) -> bool:
	return cls <= HUB_MAJOR_CLASS or cls == StreetGraph.Class.HIGHWAY
