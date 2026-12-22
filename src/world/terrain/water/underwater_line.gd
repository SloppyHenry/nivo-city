class_name UnderwaterLine
extends RefCounted
## Water line through the picture and the eased under-water amount, in plain numbers so tests
## can check them (the shader `underwater_look.gdshader` draws the same line).

## Bend of the line across the picture (m at the picture's edge), as in the shader.
const BEND := 0.035
## Soft edge of the line (m on the near plane).
const EDGE := 0.004
## The look switches on this far above the surface: the near plane cuts the line from here on.
const REACH_ABOVE := 0.35
## Seconds to ease in when diving and out when coming up.
const EASE_IN := 0.18
const EASE_OUT := 0.12


## Height of the line at [param side] (-0.5 left edge … 0.5 right edge).
static func height(level: float, side: float) -> float:
	return level - BEND * (1.0 - 4.0 * side * side)


## How much of a near-plane point at [param y] lies under water (0 … 1).
static func cover(y: float, level: float, side: float) -> float:
	var h := height(level, side)
	return clampf((h + EDGE - y) / (2.0 * EDGE), 0.0, 1.0)


## Whether the look must be drawn for a camera at [param cam_y] (lowest near-plane corner
## [param low_y]).
static func needed(cam_y: float, low_y: float, level: float) -> bool:
	if is_nan(level):
		return false
	return minf(cam_y, low_y) < level + REACH_ABOVE


## Moves [param now] toward [param target] (0 or 1) within the ease times.
static func ease(now: float, target: float, delta: float) -> float:
	var span := EASE_IN if target > now else EASE_OUT
	return move_toward(now, target, delta / span)
