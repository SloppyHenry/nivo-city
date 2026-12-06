class_name FarRule
extends RefCounted
## When the build camera switches to the far stage (small stuff off, buildings as tile blocks).
## With hysteresis so it doesn't flicker at the boundary. Pure.

## The far stage begins from this camera height (m).
const ENTER_HEIGHT := 450.0
## Below this height (m) it ends again.
const EXIT_HEIGHT := 400.0


## New stage from height [height] and previous stage [was_far].
static func is_far(height: float, was_far: bool) -> bool:
	if was_far:
		return height > EXIT_HEIGHT
	return height >= ENTER_HEIGHT


## From this camera height (m) the build view shows the street tiles.
const STREETS_ENTER := 150.0
## Below it (m) the real streets again.
const STREETS_EXIT := 120.0


## Street tiles on/off with hysteresis.
static func streets_far(height: float, was_far: bool) -> bool:
	if was_far:
		return height > STREETS_EXIT
	return height >= STREETS_ENTER
