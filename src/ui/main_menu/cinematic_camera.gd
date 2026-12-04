class_name CinematicCamera
extends Camera3D
## Kamerafahrt im Menü-Hintergrund: schwebt in niedriger Höhe über den Straßen
## entlang einer geschlossenen Bahn ([CinematicPath]) und blickt voraus.

## Fluggeschwindigkeit in m/s.
const SPEED: float = 7.0
## Flughöhe über der Straße in m.
const HEIGHT: float = 6.5
## Höhe des Blickpunkts in m.
const LOOK_HEIGHT: float = 4.0
## Blickpunkt so weit voraus auf der Bahn in m.
const LOOK_AHEAD: float = 22.0
## Seitliches Wiegen: Weite in m und Frequenz in rad/s.
const SWAY: float = 1.2
const SWAY_RATE: float = 0.35
## Ferne Clipping-Ebene.
const FAR_PLANE: float = 500.0
## Mindestabstand zu Gebäudewänden in m und wie schnell das Ausweichen folgt (1/s).
const WALL_GAP: float = 2.5
const DODGE_RATE: float = 3.0

## Gebäudegrundrisse (Welt-xz), aus denen die Kamera herausbleibt; null = keine.
var avoid: FootprintGrid
## Die geflogene Bahn.
var path: CinematicPath
## Bereits zurückgelegte Strecke in m.
var travelled: float = 0.0
var _time: float = 0.0
var _dodge := Vector2.ZERO


## Kamera einschalten und Sichtfeld aus den Grafik-Optionen übernehmen.
func _ready() -> void:
	current = true
	far = FAR_PLANE
	fov = float(Settings.data.graphics.fov)


## Bahn aus geschlossenen Wegpunkten (xz) übernehmen ([method LaneRouter.loop_points]).
func follow_points(points: Array[Vector2]) -> void:
	if points.size() < 3:
		return
	path = CinematicPath.from_points(points)
	_apply()


## Fährt weiter.
func _process(delta: float) -> void:
	if path == null:
		return
	travelled += SPEED * delta
	_time += delta
	_apply(delta)


## Setzt Position und Blick aus der Bahn.
func _apply(delta: float = 1.0) -> void:
	var p: Vector2 = path.sample(travelled)
	var dir: Vector2 = path.direction(travelled)
	p += Vector2(-dir.y, dir.x) * sin(_time * SWAY_RATE) * SWAY
	if avoid != null:
		var need := avoid.push_out(p, WALL_GAP) - p
		_dodge = _dodge.lerp(need, minf(1.0, delta * DODGE_RATE))
		p += _dodge
	var here := Vector3(p.x, HEIGHT, p.y)
	var t: Vector2 = path.look_target(travelled, LOOK_AHEAD)
	position = here
	look_at(Vector3(t.x, LOOK_HEIGHT, t.y), Vector3.UP)
