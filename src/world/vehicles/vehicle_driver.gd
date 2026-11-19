class_name VehicleDriver
extends RefCounted
## Fahrlogik eines KI-Autos: reine Logik ohne Nodes.
##
## Ein Auto fährt Segmente zwischen Kreuzungen (Mode.SEGMENT) und durchfährt
## Kreuzungen auf Bézier-Kurven (Mode.TURN). Es hält bei Rot und Gelb, vor
## besetzten Überwegen und hinter einem Auto davor. Die Schnittstelle zum
## Verkehr ist [member TrafficLightController]; der Abstand zum Vordermann
## wird dem Aufrufer über [method gap_to] geliefert. Er zählt in beiden Modi,
## im TURN auch für Geister.

enum Mode { SEGMENT, TURN }

## Wunschtempo je Auto, gewürfelt zwischen diesen Werten (m/s).
const CRUISE_SPEED := Vector2(7.0, 10.0)
## Tempo beim Durchfahren einer Kreuzung (m/s).
const TURN_SPEED: float = 5.0
## Beschleunigung in m/s².
const ACCEL: float = 3.0
## Normale Bremsung und Basis der Bremsformel in m/s².
const DECEL: float = 4.5
## Fahrzeuglänge und halbe Fahrzeuglänge in m.
const CAR_LENGTH: float = 4.0
const CAR_HALF_LENGTH: float = 2.0
## Mindestabstand Stoßstange zu Stoßstange in m.
const MIN_GAP: float = 2.5
## Sichtbereich und Korridorbreite für Vordermann (m).
const LEAD_RANGE: float = 18.0
const LEAD_WIDTH: float = 1.7
## Dauer und Tempo-Schwelle für die Stillstands-Erkennung.
const STUCK_TIME: float = 5.0
const STUCK_SPEED: float = 0.1
## Schwelle für „praktisch still“ und für die Richtungsbestimmung.
const STOP_EPSILON: float = 0.05
## Sicherheitsabstand auf Gelb in m.
const YELLOW_SAFETY: float = 1.0
## Halbes Bézier-Fenster für die Fahrpunkt-Differenz (in t-Einheit).
const HEADING_WINDOW: float = 0.02
## Höchstzahl der Würfe beim Start und Ausweichkreuzung.
const SETUP_TRIES: int = 50
const FALLBACK_NODE: int = 4
const FALLBACK_DIR: int = 0

## Der Fahrgraph.
var graph: RoadGraph
## Der Ampel-Controller.
var traffic: TrafficLightController
## Der Zufallsgenerator dieses Autos.
var rng: RandomNumberGenerator
## Aktueller Fahrtzustand.
var mode: Mode = Mode.SEGMENT
## Kreuzung, auf die das Auto zufährt bzw. in der es gerade ist.
var node: int = 0
## Aktuelle Fahrtrichtung (Index in RoadGraph.DIRS).
var dir: int = 0
## Gewählte Richtung nach der nächsten Kreuzung.
var next_dir: int = 0
## Zurückgelegte Strecke in der aktuellen Etappe (m).
var s: float = 0.0
## Aktuelles Tempo (m/s).
var speed: float = 0.0
## True, solange das Auto verzögert: das Zieltempo liegt unter dem aktuellen.
var braking: bool = false
## Gewürfeltes Wunschtempo (m/s).
var cruise: float = 0.0
## Stillstandszeit in Sekunden.
var stuck: float = 0.0
## True, wenn das Auto im Verkehr stecken bleibt und ihn ignoriert.
var ghost: bool = false
## Kennnummer dieses Autos.
var id: int = 0


## Setzt Graph, Controller und Zufall und startet auf einer zufälligen Straße:
## node und dir haben je eine Kreuzung vor und hinter sich; nach 50 Würfen
## weicht das Auto auf [constant FALLBACK_NODE] und [constant FALLBACK_DIR] aus.
func setup(
	p_graph: RoadGraph, p_traffic: TrafficLightController, p_rng: RandomNumberGenerator, p_id: int
) -> void:
	graph = p_graph
	traffic = p_traffic
	rng = p_rng
	id = p_id
	var count: int = graph.size * graph.size
	var chosen: bool = false
	for _try: int in SETUP_TRIES:
		var n: int = rng.randi() % count
		var d: int = rng.randi_range(0, RoadGraph.DIRS.size() - 1)
		if (
			graph.neighbor(n, RoadGraph.opposite(d)) != RoadGraph.NO_NEIGHBOR
			and graph.neighbor(n, d) != RoadGraph.NO_NEIGHBOR
		):
			node = n
			dir = d
			chosen = true
			break
	if not chosen:
		node = FALLBACK_NODE
		dir = FALLBACK_DIR
	mode = Mode.SEGMENT
	s = rng.randf() * graph.segment_travel(dir)
	cruise = rng.randf_range(CRUISE_SPEED.x, CRUISE_SPEED.y)
	speed = cruise
	_pick_next()


## Wählt die Richtung nach der nächsten Kreuzung aus den erlaubten Ausfahrten.
func _pick_next() -> void:
	var options: Array[int] = graph.choices(node, dir)
	next_dir = options[rng.randi_range(0, options.size() - 1)]


## Fortschritt der Kurve in Mode.TURN, auf 0..1 begrenzt.
func _turn_t() -> float:
	var t: float = s / graph.turn_length(node, dir, next_dir)
	return clampf(t, 0.0, 1.0)


## Position der Fahrzeugmitte in der xz-Ebene: auf der rechten Spur des
## aktuellen Segments bzw. auf der Bézier-Kurve der aktuellen Kreuzung.
func position() -> Vector2:
	if mode == Mode.SEGMENT:
		var along: float = -graph.segment_length + graph.stop_offset + s
		return graph.lane_point(node, dir, along)
	var pts: Array[Vector2] = graph.turn_points(node, dir, next_dir)
	return RoadGraph.bezier(pts[0], pts[1], pts[2], _turn_t())


## Höhe der Fahrbahn unter dem Auto (altes Netz: flach).
func height() -> float:
	return 0.0


## Blickrichtung, normiert: im Segment der Fahrvektor, im TURN die
## Punktdifferenz der Kurve um das aktuelle t herum.
func heading() -> Vector2:
	if mode == Mode.SEGMENT:
		return RoadGraph.dir_vec(dir)
	var pts: Array[Vector2] = graph.turn_points(node, dir, next_dir)
	var t: float = _turn_t()
	var back: float = maxf(0.0, t - HEADING_WINDOW)
	var fwd: float = minf(1.0, t + HEADING_WINDOW)
	var a: Vector2 = RoadGraph.bezier(pts[0], pts[1], pts[2], back)
	var b: Vector2 = RoadGraph.bezier(pts[0], pts[1], pts[2], fwd)
	var delta: Vector2 = b - a
	if delta.length() <= STOP_EPSILON:
		return RoadGraph.dir_vec(dir)
	return delta.normalized()


## Abstand der Fahrzeugmitte zum Haltepunkt der aktuellen Zufahrt, 0 im TURN
## und an der Haltelinie; nie negativ.
func distance_to_stop() -> float:
	if mode != Mode.SEGMENT:
		return 0.0
	return maxf(0.0, graph.segment_travel(dir) - s - CAR_HALF_LENGTH)


## Muss das Auto in dieser Etappe halten? Nur im Segment sinnvoll: Rot verbietet,
## Gelb verbietet, wenn der Bremsweg nicht reicht, Grün erlaubt — und jeder
## besetzte Überweg (ankommend oder in Ausfahrt) verbietet zusätzlich.
func must_stop() -> bool:
	if mode != Mode.SEGMENT:
		return false
	var light: TrafficPhaseModel.Light = traffic.get_vehicle_signal(
		RoadGraph.approach_id(node, dir)
	)
	var braking: float = speed * speed / (2.0 * DECEL)
	if light == TrafficPhaseModel.Light.RED:
		return true
	var in_id: int = RoadGraph.crosswalk_in(node, dir)
	var out_id: int = RoadGraph.crosswalk_out(node, next_dir)
	var blocked: bool = (
		traffic.crosswalks[in_id].is_occupied() or traffic.crosswalks[out_id].is_occupied()
	)
	if light == TrafficPhaseModel.Light.YELLOW:
		return blocked or distance_to_stop() > braking + YELLOW_SAFETY
	return blocked


## Simuliert einen Schritt: Zieltempo aus Kreuzungs-, Ampel- und Überweg-
## Pflicht und aus dem Vordermann (lead_gap = freier Stoßstangen-Abstand,
## INF ohne Vordermann), dann Tempo und Strecke; Stillstand und Etappenwechsel.
## [member braking] meldet dem Licht, ob das Auto dabei verzögert.
func update(delta: float, lead_gap: float) -> void:
	var target: float = TURN_SPEED if mode == Mode.TURN else cruise
	if mode == Mode.SEGMENT and must_stop():
		target = minf(target, sqrt(2.0 * DECEL * distance_to_stop()))
	if lead_gap < INF and (mode == Mode.TURN or not ghost):
		target = minf(target, _brake_target(lead_gap))
	braking = target < speed - STOP_EPSILON
	var accel: float = ACCEL if target > speed else DECEL
	speed = move_toward(speed, target, accel * delta)
	s += speed * delta
	_update_stuck(delta)
	_advance_leg()


## Zieltempo aus dem freien Stoßstangen-Abstand (Bremsformel).
func _brake_target(lead_gap: float) -> float:
	return sqrt(2.0 * DECEL * maxf(0.0, lead_gap - MIN_GAP))


## Zählt den Stillstand und macht steckende Autos zu Geistern. Im Segment
## zählt er nur, wenn das Auto eigentlich fahren dürfte (nicht halten muss);
## im TURN zählt er allein. Ein Geister ignoriert den Vordermann bis zur
## nächsten Kreuzung; dort wird er zurückgesetzt.
func _update_stuck(delta: float) -> void:
	var standing: bool = speed < STUCK_SPEED
	if mode == Mode.SEGMENT and must_stop():
		standing = false
	if standing:
		stuck += delta
		if stuck > STUCK_TIME:
			ghost = true
	else:
		stuck = 0.0


## Nach dem Haltepunkt beginnt die Kreuzung (TURN); nach der Kurve ein neues
## Segment. Der Rest der Kurvenstrecke wird verworfen. Der Haltepunkt wird nur
## erreicht, wenn das Auto dort durfte; bei Haltpflicht bleibt es im Segment.
func _advance_leg() -> void:
	if mode == Mode.SEGMENT:
		if s >= graph.segment_travel(dir) and not must_stop():
			mode = Mode.TURN
			s = 0.0
		return
	if s >= graph.turn_length(node, dir, next_dir):
		s = 0.0
		node = graph.neighbor(node, next_dir)
		dir = next_dir
		mode = Mode.SEGMENT
		ghost = false
		_pick_next()


## Freier Stoßstangen-Abstand zu einem Fahrzeug vor mir: INF, wenn das andere
## nicht vor mir, näher als Sichtbereich oder seitlich außerhalb des Korridors
## liegt; sonst meine Fahrzeuglänge abgezogen.
static func gap_to(my_pos: Vector2, my_heading: Vector2, other_pos: Vector2) -> float:
	var rel: Vector2 = other_pos - my_pos
	var ahead: float = rel.dot(my_heading)
	var side: float = absf(rel.dot(Vector2(-my_heading.y, my_heading.x)))
	if ahead <= 0.0 or ahead > LEAD_RANGE or side > LEAD_WIDTH:
		return INF
	return ahead - CAR_LENGTH
