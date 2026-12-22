class_name BuildingFillContext
extends RefCounted
## Working state of a [method BuildingFiller.fill] run: inputs,
## random source, precomputed model lists and the growing output.
## Typed instead of a dictionary so typos show up when parsing.

## Area to fill (xz).
var area: PackedVector2Array
## Modell -> Grundriss-Rechteck.
var rects: Dictionary
## Nearby street bands.
var bands: Array[BuildingSnap.Band]
## The same bands for the placement rules ([method BuildingSnap.pack]).
var packed: PackedFloat32Array
## Occupied footprints; new houses are added.
var taken: Array[PackedVector2Array]
## The same footprints with a grid index for fast overlap tests.
var grid := FootprintGrid.new()
## Result: entries {key, x, z, rot}.
var out: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
## Model -> height rank 0..1.
var ranks: Dictionary
## Modell -> {"h", "corner", "w"}.
var info: Dictionary
## Models for street edge and block interior.
var normal: Array[String]
## Corner buildings.
var corner: Array[String]
## Smallest and largest band half width (x, y).
var half: Vector2
## Placed models for the neighbour rule (same model never next to itself).
var twins := NeighbourIndex.new()
