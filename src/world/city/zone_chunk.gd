class_name ZoneChunk
extends Node3D
## Baugruppe eines Gebiets: seine Props als Kinder.
##
## Der [ZoneStreamer] entscheidet ueber die Sichtbarkeit; der Chunk selbst
## kennt nur seinen Mittelpunkt und seinen Typ.

## Zonentyp des Gebiets (ein Wert aus [enum ZoneMap.Zone]).
var zone: int = ZoneMap.Zone.RURAL
## Fachindex der Zonenkarte (-1 bei frei liegenden Chunks).
var cell_index: int = -1
## Mittelpunkt des Gebiets in der xz-Ebene.
var origin: Vector2 = Vector2.ZERO
## true fuer immer sichtbare Chunks (Hintergrund, Horizont).
var always_visible: bool = false


## Der Chunk ist sichtbar oder unsichtbar.
func set_active(active: bool) -> void:
	visible = active
