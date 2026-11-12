extends "res://tests/test_case.gd"
## Tests für CinematicPath: die geschlossene Kamerafahrt-Bahn in der xz-Ebene.

## Kantenlänge des Testquadrats und sein Umfang (4 × 10).
const SIDE: float = 10.0
const PERIM: float = 40.0
## Streckenwerte: Kantenmitte, Ecke, zweite Ecke, Wrap-Fälle.
const HALF_EDGE: float = 5.0
const BEFORE_CORNER: float = 8.0
const MID_D: float = 15.0
const MID_D2: float = 25.0
const MID_D3: float = 35.0
const OVER_D: float = 45.0
const NEG_D: float = -5.0
## Blick voraus: einfach und über eine Ecke hinaus.
const AHEAD: float = 3.0
const AHEAD_OVER: float = 4.0
## Straßenlinien und deren Umfang; inset-Werte.
const STREET_LINES: Array[float] = [-44.0, 0.0, 44.0]
const STREET_LINES_BIG: Array[float] = [-88.0, -44.0, 0.0, 44.0, 88.0]
const STREET_PERIM: float = 352.0
const INSET_1: int = 1
const FOUR_POINTS: int = 4
## Erwartete Positionen auf dem Qurat und auf der Straßenbahn-Ecke.
const START_POS: Vector2 = Vector2(0.0, 0.0)
const EAST_POS: Vector2 = Vector2(5.0, 0.0)
const CORN_E: Vector2 = Vector2(10.0, 5.0)
const NORTH_POS: Vector2 = Vector2(5.0, 10.0)
const WEST_POS: Vector2 = Vector2(0.0, 5.0)
const TURN_POS: Vector2 = Vector2(10.0, 2.0)
## Richtungsachsen und Ausweichrichtung.
const X_DIR: Vector2 = Vector2(1.0, 0.0)
const Z_DIR: Vector2 = Vector2(0.0, 1.0)
const NEG_X_DIR: Vector2 = Vector2(-1.0, 0.0)
const NEG_Z_DIR: Vector2 = Vector2(0.0, -1.0)


## Quadrat (0,0), (10,0), (10,10), (0,10) mit Umfang 40.
func _square() -> CinematicPath:
	return CinematicPath.from_points(
		[START_POS, Vector2(SIDE, 0.0), Vector2(SIDE, SIDE), Vector2(0.0, SIDE)]
	)


## Der Umfang des Qurats ist die Summe der vier Kanten.
func test_total_length() -> void:
	assert_eq(_square().total, PERIM, "Umfang 40")


## Positionen werden linear auf den Kanten interpoliert.
func test_sample_on_edges() -> void:
	var path := _square()
	assert_eq(path.sample(0.0), START_POS, "Startpunkt")
	assert_eq(path.sample(HALF_EDGE), EAST_POS, "Kante 1 Mitte")
	assert_eq(path.sample(MID_D), CORN_E, "Kante 2 Mitte")
	assert_eq(path.sample(MID_D2), NORTH_POS, "Kante 3 Mitte")


## Positive und negative Strecken werden über den Umfang gewrappt.
func test_wraps_around() -> void:
	var path := _square()
	assert_eq(path.sample(OVER_D), path.sample(HALF_EDGE), "eine Runde + 5")
	assert_eq(path.sample(NEG_D), path.sample(MID_D3), "negativ wrappt")


## Die Kantenrichtung zeigt entlang der Fahrtrichtung.
func test_direction() -> void:
	var path := _square()
	assert_eq(path.direction(HALF_EDGE), X_DIR, "Kante 1 nach +x")
	assert_eq(path.direction(MID_D), Z_DIR, "Kante 2 nach +z")
	assert_eq(path.direction(MID_D2), NEG_X_DIR, "Kante 3 nach −x")
	assert_eq(path.direction(MID_D3), NEG_Z_DIR, "Kante 4 nach −z")


## Der Blickpunkt liegt voraus; über eine Ecke erreicht er die nächste Kante.
func test_look_target_ahead() -> void:
	var path := _square()
	assert_eq(path.look_target(HALF_EDGE, AHEAD), path.sample(HALF_EDGE + AHEAD))
	assert_eq(path.look_target(BEFORE_CORNER, AHEAD_OVER), TURN_POS, "Ecke")


## Die Straßenbahn hat vier Ecken und den erwarteten Umfang; ein zu großes
## inset wird begrenzt und liefert dieselbe Bahn.
func test_around_streets() -> void:
	var small := CinematicPath.around_streets(STREET_LINES, STREET_LINES, 0)
	assert_eq(small.points.size(), FOUR_POINTS, "vier Ecken")
	assert_eq(small.total, STREET_PERIM, "4 × 88")
	var clamped := CinematicPath.around_streets(STREET_LINES, STREET_LINES, INSET_1)
	assert_eq(clamped.total, STREET_PERIM, "inset auf 0 begrenzt")
	var big := CinematicPath.around_streets(STREET_LINES_BIG, STREET_LINES_BIG, INSET_1)
	assert_eq(big.total, STREET_PERIM, "Ecken bei ±44")


## Eine leere Bahn liefert Ausweichwerte ohne Rechnerei.
func test_degenerate() -> void:
	var path := CinematicPath.from_points([])
	assert_eq(path.total, 0.0, "ohne Länge")
	assert_eq(path.sample(HALF_EDGE), Vector2.ZERO, "Position 0")
	assert_eq(path.direction(1.0), Z_DIR, "Ausweichrichtung")


## Zusammenfassung: geprüft sind Umfang, Interpolation auf den Kanten,
## Wrap nach beiden Seiten, Kantenrichtungen, Blickpunkt voraus und über
## die Ecke, die Straßenbahn mit inset-Begrenzung sowie die leere Bahn.
