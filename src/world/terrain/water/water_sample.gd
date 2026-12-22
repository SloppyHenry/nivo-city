class_name WaterSample
extends RefCounted
## Water at one point ([method WaterQuery.at]): level, ground, depth and flow.

## Height of the water surface; NAN on dry land.
var level := NAN
## Ground at the point (river bed, lake floor, or the land itself).
var bed := 0.0
## Water depth above the ground, 0 on land.
var depth := 0.0
## Flow in m/s (x, z); zero in lakes and basins.
var flow := Vector2.ZERO


static func from_packed(v: PackedFloat32Array, at: int = 0) -> WaterSample:
	var s := WaterSample.new()
	if v.size() < at + WaterQuery.STRIDE:
		return s
	s.level = v[at]
	s.bed = v[at + 1]
	s.depth = v[at + 2]
	s.flow = Vector2(v[at + 3], v[at + 4])
	return s


static func dry(ground: float) -> WaterSample:
	var s := WaterSample.new()
	s.bed = ground
	return s


func wet() -> bool:
	return not is_nan(level)


## How deep a point at height [param y] lies below the surface (0 above it or on land).
func immersion(y: float) -> float:
	return maxf(level - y, 0.0) if wet() else 0.0
