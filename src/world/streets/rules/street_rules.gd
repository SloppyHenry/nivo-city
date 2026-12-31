class_name StreetRules
extends RefCounted
## Central rule set of the street network (modeled on Cities: Skylines). All
## parameters live here; normalization ([StreetNormalizer]), junction model
## ([StreetNodeShape]) and check ([StreetChecker]) read only this file.
## Reasoning and how to change it: `docs/tech/STREET_RULES.md`.

## Node types (result of [method node_type]).
enum NodeType { END, CUL_DE_SAC, TRANSITION, T, CROSS, Y, MULTI }

## Curb radius of the junction corners per class in m (index = class). For a
## class pair the smaller value applies (the side street defines the corner).
const CORNER_RADIUS: Array[float] = [
	10.0, 10.0, 7.0, 5.0, 4.0, 3.0, 0.0, 0.0, 0.0, 12.0, 8.0, 0.0, 0.0
]
## Smallest corner radius at the curb (rounding stays visible, no degeneration).
const MIN_CORNER_RADIUS := 0.6
## Largest tangent length of a corner rounding in m; sharp corners thus get
## a smaller radius (r = T · tan(α/2)).
const MAX_TANGENT := 8.0
## Sharper angles between two arms of a node are a rule violation (°).
const MIN_ARM_ANGLE_DEG := 20.0
## Angle from which a gap between arms counts as straight (radians).
const STRAIGHT_EPS := 0.02
## Transition length per meter of half width difference (taper).
const TAPER_RATIO := 5.0
## Shortest transition length in m (total, both arms).
const TAPER_MIN := 6.0
## Longest ribbon subdivision in m (long edges are subdivided).
const MAX_RIBBON_SEG: float = 20.0
## A ribbon between two junctions is at least this long (m); shorter
## edges merge into the junction area (junction cluster).
const MIN_RIBBON := 3.0
## Spur edges (end without turnaround) are at least this long (m).
const MIN_STUB := 6.0
## Classes up to here (COLLECTOR) count as main streets.
const HUB_MAJOR_CLASS: int = 2
## From this direction change (degrees) a polyline point becomes a corner node
## (kink as in Cities: Skylines) instead of a rounded curve.
const KNICK_MIN_DEG := 25.0
## Ends closer than this (m) to another edge snap there.
const NEAR_END_SNAP: float = 6.0
## Loose ends closer than this (m) to the edge of another street count as
## "almost connected" (check rule, nothing is moved).
const NEAR_LOOSE := 8.0
## Free strip between the sidewalk edges of two streets that must at least
## remain so houses have room (m).
const MIN_LOT_DEPTH := 12.0
## Grid leftovers at the square edge below this length (m) are dropped.
const DEAD_END_MAX: float = 60.0
## Leftover areas narrower than this width (m) count as shards and are dropped.
const MIN_PIECE_WIDTH: float = 3.0
## Leftover areas below this area (m²) are dropped.
const MIN_PIECE_AREA: float = 40.0
## Largest allowed edge jump at the transition junction area -> ribbon (m).
const MAX_EDGE_STEP: float = 0.05
## Check width for shards: a leftover area must be this wide at its core (m).
const MIN_SHARD_WIDTH: float = 0.6
## Share of the area that must remain after shrinking by MIN_SHARD_WIDTH/2.
const SHARD_KEEP: float = 0.25
## Smallest allowed single area of a sidewalk/paving leftover (m²).
const MIN_SHARD_AREA: float = 0.5
## An outer corner (gap > 180°) is only pointed if the tip lies at most
## this many half widths from the center, otherwise beveled.
const MITER_LIMIT := 3.0
## Arc step of the corner rounding in degrees.
const ARC_STEP_DEG := 12.0
## Width of the curb in m.
const CURB_WIDTH := 0.3
## Wendehammer-Radius in m.
const CUL_RADIUS := 11.0
## Segments of the turnaround disc.
const CUL_SEGMENTS := 32

## Smallest allowed curve radius of the center line per class in m.
const MIN_CURVE_RADIUS: Array[float] = [
	10.0, 10.0, 12.0, 8.0, 8.0, 8.0, 4.0, 4.0, 3.0, 250.0, 30.0, 3.0, 8.0
]
## Factor by which the Bézier arc exceeds the minimum radius (apex ~0.7 R).
const BEZIER_K: float = 1.5
## Measuring tolerance: the curve radius counts as met from this share of the minimum radius
## (the measurement on the polyline is slightly below the arc's radius).
const CURVE_TOLERANCE := 0.85
## Angle step when recomputing curves in degrees.
const CURVE_STEP_DEG := 5.0
## Largest share of the segment length a curve rounding uses.
const ROUND_MAX_SHARE := 0.5
## From this direction change (degrees) a polyline point is rounded.
const ROUND_MIN_DEG := 1.0
## Extra straight behind the junction rounding before a curve starts (m).
const LEAD_BLEND := 3.0
## Length of the blend curve from the straight approach into the curve (m).
const BLEND_LEN := 24.0
## Spacing of the sample points on the blend curve (m).
const BLEND_STEP := 1.5
## Points closer than this distance to edge ends are dropped (m).
const END_CLEAR := 1.5

## Safety distance for zebra/stop line at the ribbon end in m.
const CROSSING_GAP := 1.0
## Classes with traffic lights/zebra at their nodes.
const SIGNAL_CLASSES: Array[int] = [
	StreetGraph.Class.MAIN, StreetGraph.Class.BOULEVARD, StreetGraph.Class.COLLECTOR
]
## Node types where zebra and stop lines may be.
const CROSSING_TYPES: Array[int] = [NodeType.T, NodeType.CROSS, NodeType.Y, NodeType.MULTI]


## Corner radius for the corner between class [a] and [b].
static func corner_radius(a: int, b: int) -> float:
	var ra: float = CORNER_RADIUS[clampi(a, 0, CORNER_RADIUS.size() - 1)]
	var rb: float = CORNER_RADIUS[clampi(b, 0, CORNER_RADIUS.size() - 1)]
	return maxf(MIN_CORNER_RADIUS, minf(ra, rb))


## Smallest curve radius of class [cls].
static func min_curve_radius(cls: int) -> float:
	return MIN_CURVE_RADIUS[clampi(cls, 0, MIN_CURVE_RADIUS.size() - 1)]


## Total transition length for a half width difference [delta].
static func taper_length(delta: float) -> float:
	return maxf(TAPER_MIN, delta * TAPER_RATIO)


## Node type from the arm directions (unit vectors).
## [cul]: turnaround per plan.
static func node_type(dirs: Array[Vector2], cul: bool) -> NodeType:
	var n := dirs.size()
	if n <= 1:
		return NodeType.CUL_DE_SAC if cul else NodeType.END
	if n == 2:
		return NodeType.TRANSITION
	if n > 4:
		return NodeType.MULTI
	var straight := 0
	for i: int in n:
		for j: int in range(i + 1, n):
			if absf(absf(dirs[i].angle_to(dirs[j])) - PI) < deg_to_rad(12.0):
				straight += 1
	if n == 4:
		return NodeType.CROSS if straight >= 2 else NodeType.MULTI
	return NodeType.T if straight >= 1 else NodeType.Y


## Main street for junction rules: MAIN … COLLECTOR and the
## motorway (HIGHWAY is at the end of the enum, but belongs to the large ones).
static func is_major(cls: int) -> bool:
	return cls <= HUB_MAJOR_CLASS or cls == StreetGraph.Class.HIGHWAY


## Curb width of a class: only classes with a sidewalk have a curb.
static func curb_width(cls: int) -> float:
	var c := clampi(cls, 0, StreetGraph.SIDEWALK_WIDTH.size() - 1)
	return CURB_WIDTH if StreetGraph.SIDEWALK_WIDTH[c] > 0.0 else 0.0
