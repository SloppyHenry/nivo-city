class_name VisibilityFade
extends RefCounted
## Fades out meshes far from the camera: from end minus fade the visibility drops
## to zero; beyond end nothing is drawn at all.

## A figure is fully visible up to this distance.
const CITIZEN_END: float = 180.0
## Transition distance in which the figure fades from full to invisible.
const CITIZEN_FADE: float = 60.0
## A car is fully visible up to this distance (as far as streets are recognizable).
const CAR_END: float = 2000.0
## Transition distance for the cars.
const CAR_FADE: float = 100.0


## Sets distance fading on a visual object; the start stays at 0.
static func apply(instance: GeometryInstance3D, end_m: float, fade_m: float) -> void:
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	instance.visibility_range_end = end_m
	instance.visibility_range_end_margin = fade_m
