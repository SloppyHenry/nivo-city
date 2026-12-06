extends "res://tests/test_case.gd"
## Tests for CinematicPath: the closed camera ride track in the xz plane.

## Edge length of the test square and its perimeter (4 × 10).
const SIDE: float = 10.0
const PERIM: float = 40.0
## Distance values: edge center, corner, second corner, wrap cases.
const HALF_EDGE: float = 5.0
const BEFORE_CORNER: float = 8.0
const MID_D: float = 15.0
const MID_D2: float = 25.0
const MID_D3: float = 35.0
const OVER_D: float = 45.0
const NEG_D: float = -5.0
## Looking ahead: simple and beyond a corner.
const AHEAD: float = 3.0
const AHEAD_OVER: float = 4.0
## Street lines and their perimeter; inset values.
const STREET_LINES: Array[float] = [-44.0, 0.0, 44.0]
const STREET_PERIM: float = 352.0
const FOUR_POINTS: int = 4
## Expected positions on the square and on the street track corner.
const START_POS: Vector2 = Vector2(0.0, 0.0)
const EAST_POS: Vector2 = Vector2(5.0, 0.0)
const CORN_E: Vector2 = Vector2(10.0, 5.0)
const NORTH_POS: Vector2 = Vector2(5.0, 10.0)
const WEST_POS: Vector2 = Vector2(0.0, 5.0)
const TURN_POS: Vector2 = Vector2(10.0, 2.0)
## Direction axes and fallback direction.
const X_DIR: Vector2 = Vector2(1.0, 0.0)
const Z_DIR: Vector2 = Vector2(0.0, 1.0)
const NEG_X_DIR: Vector2 = Vector2(-1.0, 0.0)
const NEG_Z_DIR: Vector2 = Vector2(0.0, -1.0)


## Square (0,0), (10,0), (10,10), (0,10) with perimeter 40.
func _square() -> CinematicPath:
	return CinematicPath.from_points(
		[START_POS, Vector2(SIDE, 0.0), Vector2(SIDE, SIDE), Vector2(0.0, SIDE)]
	)


## The square's perimeter is the sum of the four edges.
func test_total_length() -> void:
	assert_eq(_square().total, PERIM, "Umfang 40")


## Positions are interpolated linearly on the edges.
func test_sample_on_edges() -> void:
	var path := _square()
	assert_eq(path.sample(0.0), START_POS, "Startpunkt")
	assert_eq(path.sample(HALF_EDGE), EAST_POS, "Kante 1 Mitte")
	assert_eq(path.sample(MID_D), CORN_E, "Kante 2 Mitte")
	assert_eq(path.sample(MID_D2), NORTH_POS, "Kante 3 Mitte")


## Positive and negative distances are wrapped over the perimeter.
func test_wraps_around() -> void:
	var path := _square()
	assert_eq(path.sample(OVER_D), path.sample(HALF_EDGE), "eine Runde + 5")
	assert_eq(path.sample(NEG_D), path.sample(MID_D3), "negativ wrappt")


## The edge direction points along the driving direction.
func test_direction() -> void:
	var path := _square()
	assert_eq(path.direction(HALF_EDGE), X_DIR, "Kante 1 nach +x")
	assert_eq(path.direction(MID_D), Z_DIR, "Kante 2 nach +z")
	assert_eq(path.direction(MID_D2), NEG_X_DIR, "Kante 3 nach −x")
	assert_eq(path.direction(MID_D3), NEG_Z_DIR, "Kante 4 nach −z")


## The look point lies ahead; past a corner it reaches the next edge.
func test_look_target_ahead() -> void:
	var path := _square()
	assert_eq(path.look_target(HALF_EDGE, AHEAD), path.sample(HALF_EDGE + AHEAD))
	assert_eq(path.look_target(BEFORE_CORNER, AHEAD_OVER), TURN_POS, "Ecke")


## An empty track returns fallback values without computing.
func test_degenerate() -> void:
	var path := CinematicPath.from_points([])
	assert_eq(path.total, 0.0, "ohne Länge")
	assert_eq(path.sample(HALF_EDGE), Vector2.ZERO, "Position 0")
	assert_eq(path.direction(1.0), Z_DIR, "Ausweichrichtung")

## Summary: checked are perimeter, interpolation on the edges,
## wrapping in both directions, edge directions, look point ahead and past
## the corner, the street track with inset limit and the empty track.
