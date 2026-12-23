class_name UnderwaterLine
extends RefCounted
## Water line through the picture and the eased under-water amount, in plain numbers so tests
## can check them (the shader `underwater_look.gdshader` draws the same line).

## Bend of the line (none: it must meet the drawn surface) and its soft edge, as shares
## of the near plane's half height (shader alike).
const BEND := 0.0
const EDGE := 0.02
## Within this distance of the surface the line lies on the horizon (eye height): so close the
## drawn surface drops out of the picture and would leave a strip between horizon and line.
const SNAP := 0.02
## The look switches on this far above the surface: the near plane cuts the line from here on.
const REACH_ABOVE := 0.35
## Seconds to ease in when diving and out when coming up.
const EASE_IN := 0.18
const EASE_OUT := 0.12


## Height of the line at [param side] (-0.5 left edge … 0.5 right edge) on a near plane of
## half height [param half].
static func height(level: float, side: float, half: float) -> float:
	return level - BEND * half * (1.0 - 4.0 * side * side)


## Level the line is drawn at for an eye at [param cam_y].
static func snap(level: float, cam_y: float) -> float:
	return cam_y if absf(cam_y - level) < SNAP else level


## How much of a near-plane point at [param y] lies under water (0 … 1).
static func cover(y: float, level: float, side: float, half: float) -> float:
	var h := height(level, side, half)
	var e := EDGE * half
	return clampf((h + e - y) / (2.0 * e), 0.0, 1.0)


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
