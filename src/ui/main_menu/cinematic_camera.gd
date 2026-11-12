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
## Straßenlinie, auf der die Bahn beginnt (Abstand zum Rand).
const PATH_INSET: int = 1

## Die geflogene Bahn.
var path: CinematicPath
## Bereits zurückgelegte Strecke in m.
var travelled: float = 0.0
var _time: float = 0.0


## Kamera einschalten und Sichtfeld aus den Grafik-Optionen übernehmen.
func _ready() -> void:
	current = true
	far = FAR_PLANE
	fov = float(Settings.data.graphics.fov)


## Bahn aus dem Straßennetz der Stadt bauen (nach [signal CityGenerator.city_built]).
func follow_network(network: RoadNetwork) -> void:
	path = CinematicPath.around_streets(network.road_lines_x, network.road_lines_z, PATH_INSET)
	_apply()


## Fährt weiter.
func _process(delta: float) -> void:
	if path == null:
		return
	travelled += SPEED * delta
	_time += delta
	_apply()


## Setzt Position und Blick aus der Bahn.
func _apply() -> void:
	var p: Vector2 = path.sample(travelled)
	var dir: Vector2 = path.direction(travelled)
	var side := Vector2(-dir.y, dir.x) * sin(_time * SWAY_RATE) * SWAY
	var here := Vector3(p.x + side.x, HEIGHT, p.y + side.y)
	var t: Vector2 = path.look_target(travelled, LOOK_AHEAD)
	position = here
	look_at(Vector3(t.x, LOOK_HEIGHT, t.y), Vector3.UP)
