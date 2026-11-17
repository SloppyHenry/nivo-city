class_name ViewRanges
extends RefCounted
## Die Sichtweiten-Tabelle aus Abschnitt 4 des Auftrags: eine einzige Quelle
## für alle Entfernungen je Sichtstufe. Rein: keine Nodes, keine Seiteneffekte.

## Sichtenden der Nah-Spalte (alles) je Stufe, Reihenfolge NEAR, MEDIUM, FAR.
const NEAR_END: Array[float] = [220.0, 320.0, 420.0]
## Sichtenden der Mittel-Spalte (nur Großes) je Stufe.
const MID_END: Array[float] = [500.0, 800.0, 1200.0]
## Sichtenden der Fern-Spalte (nur Lichtpunkte) je Stufe.
const GLOW_END: Array[float] = [1000.0, 1600.0, 2600.0]
## Wert für [Camera3D.far] je Stufe.
const CAMERA_FAR: Array[float] = [1000.0, 1600.0, 2600.0]
## Ferne Clipping-Ebene der Kameras je Stufe: reicht bis zu den Bergen der
## großen Karte (nur das grobe Horizont-Gelände ist so weit sichtbar). Der
## Tiefen-Nebel ist an dieser Ebene voll.
const HORIZON_FAR: Array[float] = [3500.0, 6000.0, 9000.0]


## Die Sichtende der [column] zu [stage]; beide werden wie [SettingsOptions.ViewDistance] gezählt.
static func end(stage: int, column: int) -> float:
	var columns: Array = [NEAR_END, MID_END, GLOW_END]
	var row: Array = columns[clampi(column, 0, columns.size() - 1)]
	return row[clampi(stage, 0, row.size() - 1)]


## Der [Camera3D.far]-Wert der Stufe.
static func camera_far(stage: int) -> float:
	return CAMERA_FAR[clampi(stage, 0, CAMERA_FAR.size() - 1)]


## Die ferne Clipping-Ebene der Kameras zu [stage]; sie reicht bis zum Horizont.
static func horizon_far(stage: int) -> float:
	return HORIZON_FAR[clampi(stage, 0, HORIZON_FAR.size() - 1)]
