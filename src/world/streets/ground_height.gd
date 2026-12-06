class_name GroundHeight
extends RefCounted
## Ground height of the city: 0 everywhere for now, the city stays flat.
##
## A terrain subclass will override [method height_at]; nothing else
## changes. New code reads heights only here, never a fixed 0.


## Ground height at (x, z) in meters; constant 0 for now.
func height_at(_x: float, _z: float) -> float:
	return 0.0
