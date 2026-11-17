class_name GroundHeight
extends RefCounted
## Bodenhöhe der Stadt (D9): heute überall 0, die Stadt bleibt flach.
##
## Künftig überschreibt eine Terrain-Subklasse [method height_at]; sonst
## ändert sich nichts. Neuer Code liest Höhen nur hier, nie eine feste 0.


## Höhe des Bodens an (x, z) in Metern; heute konstant 0.
func height_at(_x: float, _z: float) -> float:
	return 0.0
