class_name VisibilityFade
extends RefCounted
## Blendet Meshes fern der Kamera aus: ab end minus fade sinkt die Sichtbarkeit
## auf null; jenseits von end wird gar nicht mehr gezeichnet.

## Bis zu dieser Entfernung ist eine Figur voll sichtbar.
const CITIZEN_END: float = 180.0
## Übergangstrecke, in der die Figur von voll auf unsichtbar blendet.
const CITIZEN_FADE: float = 60.0
## Bis zu dieser Entfernung ist ein Auto voll sichtbar (so weit, wie Straßen erkennbar sind).
const CAR_END: float = 2000.0
## Übergangstrecke für die Autos.
const CAR_FADE: float = 100.0


## Setzt Entfernungs-Blendung auf ein Sichtobjekt; der Anfang bleibt bei 0.
static func apply(instance: GeometryInstance3D, end_m: float, fade_m: float) -> void:
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	instance.visibility_range_end = end_m
	instance.visibility_range_end_margin = fade_m
