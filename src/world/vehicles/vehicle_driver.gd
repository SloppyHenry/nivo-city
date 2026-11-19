class_name VehicleDriver
extends RefCounted
## Gemeinsame Schnittstelle und Konstanten der KI-Fahrlogik (reine Logik ohne
## Nodes). Die Fahrt selbst steckt im [LaneDriver] (Spurnetz, E4). [Vehicle],
## [VehicleLights], [VehicleTraffic] und der [DriveController] lesen nur
## Position, Höhe, Blick, Tempo und Bremslicht.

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
## Schwelle für „praktisch still“.
const STOP_EPSILON: float = 0.05
## Sicherheitsabstand auf Gelb in m.
const YELLOW_SAFETY: float = 1.0

## Der Ampel-Controller.
var traffic: TrafficLightController
## Der Zufallsgenerator dieses Autos.
var rng: RandomNumberGenerator
## Zurückgelegte Strecke im aktuellen Stück (m).
var s: float = 0.0
## Aktuelles Tempo (m/s).
var speed: float = 0.0
## True, solange das Auto verzögert: das Zieltempo liegt unter dem aktuellen.
var braking: bool = false
## Wunschtempo (m/s).
var cruise: float = 0.0
## Stillstandszeit in Sekunden.
var stuck: float = 0.0
## True, wenn das Auto im Verkehr stecken bleibt und den Vordermann ignoriert.
var ghost: bool = false
## Kennnummer dieses Autos.
var id: int = 0


## Fahrzeugmitte in der xz-Ebene.
func position() -> Vector2:
	return Vector2.ZERO


## Höhe der Fahrbahn unter dem Auto.
func height() -> float:
	return 0.0


## Blickrichtung (xz), normiert.
func heading() -> Vector2:
	return Vector2(0.0, 1.0)


## Ein Schritt mit dem freien Abstand [lead_gap] zum Vordermann (INF = frei).
func update(_delta: float, _lead_gap: float) -> void:
	pass


## Zieltempo aus dem freien Stoßstangen-Abstand (Bremsformel).
func _brake_target(lead_gap: float) -> float:
	return sqrt(2.0 * DECEL * maxf(0.0, lead_gap - MIN_GAP))


## Freier Stoßstangen-Abstand zu einem Fahrzeug vor mir: INF, wenn das andere
## nicht vor mir, weiter als der Sichtbereich oder seitlich außerhalb des
## Korridors liegt; sonst meine Fahrzeuglänge abgezogen.
static func gap_to(my_pos: Vector2, my_heading: Vector2, other_pos: Vector2) -> float:
	var rel: Vector2 = other_pos - my_pos
	var ahead: float = rel.dot(my_heading)
	var side: float = absf(rel.dot(Vector2(-my_heading.y, my_heading.x)))
	if ahead <= 0.0 or ahead > LEAD_RANGE or side > LEAD_WIDTH:
		return INF
	return ahead - CAR_LENGTH
